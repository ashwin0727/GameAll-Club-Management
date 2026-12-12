"use client";

import { useEffect, useRef, useState } from "react";
import Link from "next/link";
import { useQuery } from "@tanstack/react-query";
import { ArrowRight, BarChart3, Bell, CalendarDays, ChevronLeft, ChevronRight, Crown, GraduationCap, Layers, RefreshCw, UserPlus, Users, type LucideIcon } from "lucide-react";
import { Dialog, DialogContent, DialogDescription, DialogTitle } from "@/components/ui/dialog";
import { usePermissionContext } from "@/features/auth/context/permission-provider";
import { createClient } from "@/lib/supabase/client";
import { chooseSetupPrompts, parseSetupProgress, type SetupPrompt } from "@/features/setup-progress/setup-progress";
import { PROMPT_CONTENT, type PromptArt, type PromptIcon } from "@/features/setup-progress/prompt-content";
import { cn } from "@/lib/utils";

const ICONS: Record<PromptIcon, LucideIcon> = {
  layers: Layers,
  "user-plus": UserPlus,
  refresh: RefreshCw,
  graduation: GraduationCap,
  users: Users,
  calendar: CalendarDays,
  chart: BarChart3,
  bell: Bell,
};

const today = () => new Date().toISOString().slice(0, 10);
const dismissKey = (facilityId: string) => `gameall.setup-prompt.${facilityId}`;

/**
 * "Closed" lasts for one sign-in on one day: the marker holds when the person signed in and the date, so signing out and in again, or a new
 * day, shows the popup again (for as long as the club still has set-up to do).
 */
const marker = (signedInAt: string) => `${signedInAt}|${today()}`;

function isDismissed(facilityId: string, signedInAt: string): boolean {
  try {
    return window.localStorage.getItem(dismissKey(facilityId)) === marker(signedInAt);
  } catch {
    return false;
  }
}

function saveDismissed(facilityId: string, signedInAt: string) {
  try {
    window.localStorage.setItem(dismissKey(facilityId), marker(signedInAt));
  } catch {
    /* private mode: it just shows again next time */
  }
}

function Tile({ className, children }: { className?: string; children: React.ReactNode }) {
  return (
    <div className={cn("flex items-center justify-center rounded-2xl bg-gradient-to-br from-[#7B4DF0] to-[#4817C2] text-white shadow-lg shadow-[#4817C2]/30", className)}>{children}</div>
  );
}

/** The picture at the top: a tilted purple tile with the subject's icon, drawn with icons so no image has to load. */
function Art({ kind }: { kind: PromptArt }) {
  const single: Record<PromptArt, { icon: LucideIcon; label?: string; tone?: string }> = {
    membership: { icon: Crown, label: "Membership", tone: "text-amber-300" },
    coaching: { icon: GraduationCap, label: "Coaching" },
    "member-card": { icon: UserPlus, label: "Membership" },
    coach: { icon: GraduationCap },
    students: { icon: Users },
  };
  const { icon: Icon, label, tone } = single[kind];
  return (
    <div className="relative mx-auto h-28 w-48" aria-hidden>
      <Tile className="absolute inset-x-6 top-3 h-20 -rotate-3 flex-col gap-1">
        <Icon className={cn("h-9 w-9", tone)} />
        {label && <span className="text-xs font-bold">{label}</span>}
      </Tile>
      <span className="absolute right-3 top-0 h-3 w-3 rounded-full bg-amber-300/80" />
      <span className="absolute bottom-2 left-3 h-2 w-6 -rotate-12 rounded-full bg-[#7B4DF0]/50" />
    </div>
  );
}

function Slide({ prompt, onGo }: { prompt: SetupPrompt; onGo: () => void }) {
  const c = PROMPT_CONTENT[prompt];
  return (
    <div data-testid={`setup-slide-${prompt}`}>
      <Art kind={c.art} />
      <DialogTitle className="mt-4 text-center text-xl font-extrabold leading-snug text-[#1B1340] dark:text-foreground sm:text-2xl">{c.title}</DialogTitle>
      <DialogDescription className="mx-auto mt-2 max-w-md text-center text-sm text-muted-foreground">{c.body}</DialogDescription>
      <div className="mt-5 grid grid-cols-3 gap-2">
        {c.perks.map((p) => {
          const Icon = ICONS[p.icon];
          return (
            <div key={p.label} className="flex flex-col items-center gap-1.5 rounded-xl border border-[#E4DAFB] bg-white px-1 py-3 text-center shadow-sm dark:border-border dark:bg-background">
              <Icon className="h-5 w-5 text-[#4817C2]" aria-hidden />
              <span className="text-[11px] font-medium leading-tight">{p.label}</span>
            </div>
          );
        })}
      </div>
      <Link
        href={c.cta.href}
        onClick={onGo}
        className="mt-6 flex h-12 w-full items-center justify-center gap-2 rounded-full bg-gradient-to-r from-[#6D3BE0] to-[#4817C2] text-sm font-bold text-white shadow-lg shadow-[#4817C2]/30 transition-opacity hover:opacity-90"
      >
        {c.cta.label} <ArrowRight className="h-4 w-4" aria-hidden />
      </Link>
    </div>
  );
}

/**
 * The big "get started" popup on Home. Every module that still has set-up to do gets its own popup (see chooseSetupPrompts); when there is
 * more than one they are slides (arrows, dots or a swipe), with one when there is one. Each has a close X, "Maybe Later" and a button that
 * goes straight to the page that does it. Closing hides it until the next sign-in or the next day.
 */
export function SetupProgressPopup() {
  const perms = usePermissionContext();
  const facilityId = perms?.facilityId ?? null;
  // A coach's login is not the owner's: nothing here is theirs to set up.
  const enabled = Boolean(facilityId) && !perms?.coachLogin;
  const { data } = useQuery({
    queryKey: ["setup-progress", facilityId],
    queryFn: async () => {
      const supabase = createClient();
      const [{ data, error }, { data: session }] = await Promise.all([
        (supabase as unknown as { rpc: (fn: string, a: Record<string, unknown>) => Promise<{ data: unknown; error: unknown }> }).rpc("get_setup_progress", { p_facility_id: facilityId }),
        supabase.auth.getSession(),
      ]);
      if (error) throw error;
      return { progress: parseSetupProgress(data), signedInAt: session.session?.user?.last_sign_in_at ?? "" };
    },
    enabled,
    retry: false,
    staleTime: 60_000,
  });

  const prompts = data ? chooseSetupPrompts(data.progress) : [];
  const signedInAt = data?.signedInAt ?? "";
  const [open, setOpen] = useState(false);
  const [index, setIndex] = useState(0);
  const promptKey = prompts.join(",");
  useEffect(() => {
    setOpen(Boolean(promptKey && facilityId && !isDismissed(facilityId, signedInAt)));
    setIndex(0);
  }, [promptKey, facilityId, signedInAt]);
  const touchX = useRef<number | null>(null);

  if (prompts.length === 0 || !facilityId) return null;
  const many = prompts.length > 1;
  const current = prompts[Math.min(index, prompts.length - 1)]!;
  const close = () => {
    saveDismissed(facilityId, signedInAt);
    setOpen(false);
  };
  const go = (d: number) => setIndex((i) => (i + d + prompts.length) % prompts.length);

  return (
    <Dialog open={open} onOpenChange={(o) => (o ? setOpen(true) : close())}>
      <DialogContent className="max-w-[calc(100vw-2rem)] gap-0 overflow-hidden rounded-3xl bg-gradient-to-b from-white to-[#F4EFFF] p-0 sm:max-w-xl dark:from-card dark:to-card" data-testid="setup-progress-popup">
        <div
          className="max-h-[90vh] overflow-y-auto px-6 pb-6 pt-5 sm:px-10 sm:pb-8"
          onTouchStart={(e) => (touchX.current = e.touches[0]?.clientX ?? null)}
          onTouchEnd={(e) => {
            const start = touchX.current;
            touchX.current = null;
            const end = e.changedTouches[0]?.clientX;
            if (many && start !== null && end !== undefined && Math.abs(end - start) > 50) go(end < start ? 1 : -1);
          }}
        >
          {/* The real GameAll logo: dark lettering on the light popup, white lettering in dark mode. */}
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src="/brand/gameall-logo-light-mode.svg" alt="GameAll" className="mb-3 h-8 w-auto dark:hidden" />
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src="/brand/gameall-logo-dark-mode.svg" alt="GameAll" className="mb-3 hidden h-8 w-auto dark:block" />

          {/* key = the slide, so each one slides in when it changes */}
          <div key={current} className="animate-in fade-in slide-in-from-right-8 duration-300">
            <Slide prompt={current} onGo={close} />
          </div>

          {many && (
            <div className="mt-4 flex items-center justify-center gap-3">
              <button type="button" aria-label="Previous" onClick={() => go(-1)} className="flex h-8 w-8 items-center justify-center rounded-full border border-[#E4DAFB] bg-white text-[#4817C2] hover:bg-[#F4EFFF] dark:border-border dark:bg-background">
                <ChevronLeft className="h-4 w-4" aria-hidden />
              </button>
              <div className="flex items-center gap-1.5" role="tablist" aria-label="Popups">
                {prompts.map((p, i) => (
                  <button
                    key={p}
                    type="button"
                    role="tab"
                    aria-selected={p === current}
                    aria-label={`Popup ${i + 1} of ${prompts.length}`}
                    onClick={() => setIndex(i)}
                    className={cn("h-2 rounded-full transition-all", p === current ? "w-6 bg-[#4817C2]" : "w-2 bg-[#4817C2]/25")}
                  />
                ))}
              </div>
              <button type="button" aria-label="Next" onClick={() => go(1)} className="flex h-8 w-8 items-center justify-center rounded-full border border-[#E4DAFB] bg-white text-[#4817C2] hover:bg-[#F4EFFF] dark:border-border dark:bg-background">
                <ChevronRight className="h-4 w-4" aria-hidden />
              </button>
            </div>
          )}
          <button type="button" onClick={close} className="mx-auto mt-4 block text-sm font-medium text-muted-foreground hover:text-foreground">
            Maybe Later
          </button>
        </div>
      </DialogContent>
    </Dialog>
  );
}
