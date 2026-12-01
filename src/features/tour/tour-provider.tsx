"use client";

import { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState } from "react";
import { usePathname } from "next/navigation";
import { usePermissionContext } from "@/features/auth/context/permission-provider";
import { TourRunner, type TourCloseReason } from "@/features/tour/tour-runner";
import { WELCOME_TOUR, tourForPath } from "@/features/tour/tour-registry";
import { dismissAllTours, getMyTourState, markTourSeen } from "@/features/tour/tour-service";
import { playableSteps } from "@/features/tour/tour-targets";
import type { TourDef, TourState, TourStep } from "@/features/tour/tour-types";

interface TourApi {
  /** Is there a tour for the page being looked at (so the "Tour" button is worth showing)? */
  available: boolean;
  /** Plays this page's tour again (or the welcome tour when the page has none). Replays are not recorded. */
  replay: () => void;
}

const TourContext = createContext<TourApi>({ available: false, replay: () => {} });
export const useTour = () => useContext(TourContext);

interface Running {
  tour: TourDef;
  steps: TourStep[];
  replay: boolean;
}

/** A dialog already on screen (the setup reminder, the coach's mark-your-session prompt): wait for it rather than stacking on top. */
const dialogOpen = () => document.querySelector('[role="dialog"]:not([data-tour-root]), [role="alertdialog"]') !== null;

/**
 * Decides WHEN a tour plays. A person who is new to the application (their sign-in email has never been seen: the database says so, so
 * it holds on the web and the phone alike) gets the welcome tour on the first page they open, then each page's tour the first time they
 * open that page. Each tour is recorded as seen the moment it is closed or finished, and never plays again. "Skip all tours" turns the
 * rest off. The person's role decides which pages they can open, so a tour is only ever shown for a page they are allowed on.
 */
export function TourProvider({ children }: { children: React.ReactNode }) {
  const perms = usePermissionContext();
  const pathname = usePathname() ?? "";
  const [state, setState] = useState<TourState | null>(null);
  const [running, setRunning] = useState<Running | null>(null);
  const shownThisSession = useRef<Set<string>>(new Set());

  const hasFacility = Boolean(perms);
  const allowedHere = perms ? perms.canAccessPath(pathname) : false;

  // Ask once whether this email is new. A failure means no tour: a tour must never get in the way.
  useEffect(() => {
    if (!hasFacility) return;
    let cancelled = false;
    getMyTourState()
      .then((s) => !cancelled && setState(s))
      .catch(() => !cancelled && setState({ active: false, seen: [] }));
    return () => {
      cancelled = true;
    };
  }, [hasFacility]);

  const pageTour = useMemo(() => tourForPath(pathname), [pathname]);

  const start = useCallback((tour: TourDef, replay: boolean) => {
    const steps = playableSteps(tour.steps);
    if (steps.length === 0) return false;
    setRunning({ tour, steps, replay });
    return true;
  }, []);

  // Pick the next tour for this page, if the person is new and has not seen it.
  useEffect(() => {
    if (!state?.active || running || !allowedHere) return;
    const next = !state.seen.includes(WELCOME_TOUR.key) ? WELCOME_TOUR : pageTour && !state.seen.includes(pageTour.key) ? pageTour : null;
    if (!next || shownThisSession.current.has(`${next.key}@${pathname}`)) return;

    let cancelled = false;
    let timer: number | undefined;
    // Give the page a moment to draw, and wait out any dialog that is open.
    const attempt = (triesLeft: number) => {
      if (cancelled) return;
      if (dialogOpen() && triesLeft > 0) {
        timer = window.setTimeout(() => attempt(triesLeft - 1), 700);
        return;
      }
      shownThisSession.current.add(`${next.key}@${pathname}`);
      if (!start(next, false)) {
        // Nothing of this tour is on screen (e.g. an empty page): treat it as seen so it is not retried on every visit.
        void markTourSeen(next.key);
        setState((s) => (s && !s.seen.includes(next.key) ? { ...s, seen: [...s.seen, next.key] } : s));
      }
    };
    timer = window.setTimeout(() => attempt(20), 900);
    return () => {
      cancelled = true;
      if (timer) window.clearTimeout(timer);
    };
  }, [state, running, allowedHere, pageTour, pathname, start]);

  const onClose = useCallback(
    (reason: TourCloseReason) => {
      const current = running;
      setRunning(null);
      if (!current) return;
      if (reason === "skipAll") {
        void dismissAllTours();
        setState((s) => (s ? { ...s, active: false } : s));
        return;
      }
      if (current.replay) return;
      // Closing the welcome tour early means "not now": the page tour of the page they are on waits for their next visit instead of popping up straight after.
      if (reason === "closed" && current.tour.key === WELCOME_TOUR.key && pageTour) shownThisSession.current.add(`${pageTour.key}@${pathname}`);
      void markTourSeen(current.tour.key);
      setState((s) => (s && !s.seen.includes(current.tour.key) ? { ...s, seen: [...s.seen, current.tour.key] } : s));
    },
    [running, pageTour, pathname],
  );

  const api = useMemo<TourApi>(
    () => ({
      available: hasFacility && allowedHere,
      replay: () => {
        if (running) return;
        start(pageTour ?? WELCOME_TOUR, true);
      },
    }),
    [hasFacility, allowedHere, running, pageTour, start],
  );

  return (
    <TourContext.Provider value={api}>
      {children}
      {running && <TourRunner key={running.tour.key + String(running.replay)} tourKey={running.tour.key} steps={running.steps} onClose={onClose} />}
    </TourContext.Provider>
  );
}
