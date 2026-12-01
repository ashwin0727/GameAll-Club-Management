"use client";

import { useCallback, useEffect, useLayoutEffect, useRef, useState } from "react";
import { createPortal } from "react-dom";
import { AnimatePresence, motion, useReducedMotion } from "framer-motion";
import { X } from "lucide-react";
import { Button } from "@/components/ui/button";
import { placePopover, type Rect } from "@/features/tour/tour-geometry";
import { resolveTarget } from "@/features/tour/tour-targets";
import type { TourStep } from "@/features/tour/tour-types";
import { cn } from "@/lib/utils";

export type TourCloseReason = "done" | "closed" | "skipAll";

const CARD_MAX_WIDTH = 340;
const SPOT_PAD = 6;

/**
 * Plays a list of steps: dims the page, lights up the element a step explains, and shows a small card next to it (never on top of it).
 * The card opens and closes with a short fade-and-scale; the light glides from one element to the next. The page behind cannot be clicked
 * while it is open, Esc closes it, the arrow keys move between steps, and with "reduce motion" on the animations are off.
 */
export function TourRunner({
  tourKey,
  steps,
  onClose,
}: {
  tourKey: string;
  steps: TourStep[];
  onClose: (reason: TourCloseReason) => void;
}) {
  const reduce = useReducedMotion();
  const [open, setOpen] = useState(true);
  const [index, setIndex] = useState(0);
  const [rect, setRect] = useState<Rect | null>(null);
  const [viewport, setViewport] = useState({ w: 1280, h: 800 });
  const [size, setSize] = useState({ w: CARD_MAX_WIDTH, h: 200 });
  const reasonRef = useRef<TourCloseReason>("closed");
  const cardRef = useRef<HTMLDivElement | null>(null);
  const nextRef = useRef<HTMLButtonElement | null>(null);

  const step = steps[index]!;
  const isLast = index === steps.length - 1;
  const cardWidth = Math.min(CARD_MAX_WIDTH, viewport.w - 24);

  const close = useCallback((reason: TourCloseReason) => {
    reasonRef.current = reason;
    setOpen(false);
  }, []);

  // Keep the viewport size current (rotation, resize).
  useEffect(() => {
    const update = () => setViewport({ w: window.innerWidth, h: window.innerHeight });
    update();
    window.addEventListener("resize", update);
    return () => window.removeEventListener("resize", update);
  }, []);

  // Follow the highlighted element: scroll it into view, then keep measuring while the page settles or the person scrolls.
  useEffect(() => {
    const el = resolveTarget(step.target);
    if (!el) {
      setRect(null);
      return;
    }
    const r0 = el.getBoundingClientRect();
    const comfortable = r0.top >= 72 && r0.bottom <= window.innerHeight - 24;
    if (!comfortable && r0.height < window.innerHeight * 0.8) el.scrollIntoView({ block: "center", behavior: reduce ? "auto" : "smooth" });

    let frame = 0;
    let stop = false;
    const measure = () => {
      if (stop) return;
      const r = el.getBoundingClientRect();
      // Never let the light grow past the screen (a very tall section is lit only where it is visible).
      const top = Math.max(r.top, 0);
      const bottom = Math.min(r.bottom, window.innerHeight);
      const left = Math.max(r.left, 0);
      const right = Math.min(r.right, window.innerWidth);
      setRect((prev) => {
        const next = { top, left, width: Math.max(0, right - left), height: Math.max(0, bottom - top) };
        return prev && prev.top === next.top && prev.left === next.left && prev.width === next.width && prev.height === next.height ? prev : next;
      });
    };
    const schedule = () => {
      cancelAnimationFrame(frame);
      frame = requestAnimationFrame(measure);
    };
    measure();
    // The smooth scroll takes a moment: measure each frame for a little while.
    let ticks = 0;
    const settle = window.setInterval(() => {
      schedule();
      if (++ticks > 20) window.clearInterval(settle);
    }, 40);
    window.addEventListener("scroll", schedule, true);
    window.addEventListener("resize", schedule);
    const ro = typeof ResizeObserver !== "undefined" ? new ResizeObserver(schedule) : null;
    ro?.observe(el);
    return () => {
      stop = true;
      cancelAnimationFrame(frame);
      window.clearInterval(settle);
      window.removeEventListener("scroll", schedule, true);
      window.removeEventListener("resize", schedule);
      ro?.disconnect();
    };
  }, [step, reduce]);

  // Measure the card itself so it can be placed without overlapping or leaving the screen.
  useLayoutEffect(() => {
    const el = cardRef.current;
    if (!el) return;
    const h = el.offsetHeight;
    setSize((prev) => (prev.w === cardWidth && prev.h === h ? prev : { w: cardWidth, h }));
  }, [index, cardWidth, step.title, step.body]);

  // Keyboard.
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") {
        e.preventDefault();
        close("closed");
      } else if (e.key === "ArrowRight") {
        e.preventDefault();
        if (isLast) close("done");
        else setIndex((i) => i + 1);
      } else if (e.key === "ArrowLeft") {
        e.preventDefault();
        setIndex((i) => Math.max(0, i - 1));
      }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [close, isLast]);

  useEffect(() => {
    nextRef.current?.focus({ preventScroll: true });
  }, [index]);

  const lit: Rect | null = rect && rect.width > 0 && rect.height > 0 ? { top: rect.top - SPOT_PAD, left: rect.left - SPOT_PAD, width: rect.width + SPOT_PAD * 2, height: rect.height + SPOT_PAD * 2 } : null;
  const placed = placePopover({ target: lit, size, viewport, preferred: step.placement });
  const dur = reduce ? 0 : 0.22;

  if (typeof document === "undefined") return null;
  return createPortal(
    <AnimatePresence onExitComplete={() => onClose(reasonRef.current)}>
      {open && (
        <div key={tourKey} className="fixed inset-0 z-[1000]" role="presentation">
          {/* Blocks the page underneath: a tour must not be clicked through by accident. */}
          <motion.div
            className={cn("absolute inset-0", lit ? "" : "bg-slate-900/55")}
            initial={{ opacity: 0 }}
            animate={{ opacity: 1 }}
            exit={{ opacity: 0 }}
            transition={{ duration: dur }}
            onClick={(e) => e.stopPropagation()}
          />
          {lit && (
            <motion.div
              aria-hidden
              className="pointer-events-none absolute rounded-xl ring-2 ring-primary"
              style={{ boxShadow: "0 0 0 9999px rgba(15, 23, 42, 0.55)" }}
              initial={{ opacity: 0, top: lit.top, left: lit.left, width: lit.width, height: lit.height }}
              animate={{ opacity: 1, top: lit.top, left: lit.left, width: lit.width, height: lit.height }}
              exit={{ opacity: 0 }}
              transition={{ duration: dur, ease: "easeInOut" }}
            />
          )}

          <motion.div
            ref={cardRef}
            role="dialog"
            data-tour-root
            aria-modal="true"
            aria-labelledby="tour-title"
            aria-describedby="tour-body"
            className="absolute rounded-2xl border border-border bg-card p-4 text-card-foreground shadow-2xl"
            style={{ width: cardWidth }}
            initial={{ opacity: 0, scale: 0.94, top: placed.top, left: placed.left }}
            animate={{ opacity: 1, scale: 1, top: placed.top, left: placed.left }}
            exit={{ opacity: 0, scale: 0.94 }}
            transition={{ duration: dur, ease: "easeOut" }}
          >
            {placed.arrow !== null && (
              <span
                aria-hidden
                className={cn(
                  "absolute h-3 w-3 rotate-45 border-border bg-card",
                  placed.placement === "bottom" && "-top-1.5 border-l border-t",
                  placed.placement === "top" && "-bottom-1.5 border-b border-r",
                  placed.placement === "right" && "-left-1.5 border-b border-l",
                  placed.placement === "left" && "-right-1.5 border-r border-t",
                )}
                style={placed.placement === "top" || placed.placement === "bottom" ? { left: placed.arrow - 6 } : { top: placed.arrow - 6 }}
              />
            )}

            <div className="flex items-center justify-between gap-2">
              <span className="text-[11px] font-semibold uppercase tracking-wide text-primary">
                {steps.length > 1 ? `Step ${index + 1} of ${steps.length}` : "Tip"}
              </span>
              <button
                type="button"
                onClick={() => close("closed")}
                aria-label="Close tour"
                className="-mr-1 flex h-7 w-7 items-center justify-center rounded-full text-muted-foreground transition-colors hover:bg-accent hover:text-foreground focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
              >
                <X className="h-4 w-4" aria-hidden />
              </button>
            </div>

            <h2 id="tour-title" className="mt-1.5 text-base font-semibold leading-snug">
              {step.title}
            </h2>
            <p id="tour-body" className="mt-1 text-sm leading-relaxed text-muted-foreground">
              {step.body}
            </p>

            <div className="mt-4 flex items-center justify-between gap-3">
              {steps.length > 1 ? (
                <div className="flex items-center gap-1" aria-hidden>
                  {steps.map((s, i) => (
                    <span key={s.id} className={cn("h-1.5 rounded-full transition-all", i === index ? "w-4 bg-primary" : "w-1.5 bg-border")} />
                  ))}
                </div>
              ) : (
                <span />
              )}
              <div className="flex items-center gap-2">
                {index > 0 && (
                  <Button type="button" variant="outline" size="sm" onClick={() => setIndex((i) => Math.max(0, i - 1))}>
                    Back
                  </Button>
                )}
                <Button ref={nextRef} type="button" size="sm" onClick={() => (isLast ? close("done") : setIndex((i) => i + 1))}>
                  {isLast ? (steps.length > 1 ? "Done" : "Got it") : "Next"}
                </Button>
              </div>
            </div>

            <button
              type="button"
              onClick={() => close("skipAll")}
              className="mt-3 w-full text-center text-xs text-muted-foreground underline-offset-2 hover:text-foreground hover:underline focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
            >
              Skip all tours
            </button>
          </motion.div>
        </div>
      )}
    </AnimatePresence>,
    document.body,
  );
}
