"use client";

import { useState } from "react";
import { toast } from "sonner";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { ConfirmDialog } from "@/components/shared/confirm-dialog";
import { ServiceError } from "@/services/shared/service-error";
import { getCoachingService } from "@/services/coaching";
import type { ProgramStatus } from "@/features/coaching/types";
import { fmtDate } from "@/features/coaching/components/shared";

export type ProgramLifecycleAction = "start" | "end";

/** Today as an ISO date in the browser's calendar (what the program dates are compared with). */
export function todayIso(now = new Date()): string {
  return `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, "0")}-${String(now.getDate()).padStart(2, "0")}`;
}

/**
 * Which button a program card shows: Start until it has begun, End while it runs, nothing once it has ended.
 * (An ACTIVE program whose start date is still ahead has not begun, so it also offers Start.)
 */
export function programLifecycleAction(p: { status: ProgramStatus; startDate: string | null }, today: string = todayIso()): ProgramLifecycleAction | null {
  if (p.status === "COMPLETED" || p.status === "ARCHIVED") return null;
  if (p.status === "ACTIVE") return p.startDate && p.startDate > today ? "start" : "end";
  return "start";
}

interface Target {
  id: string;
  name: string;
  startDate: string | null;
}

/**
 * The Start / End flow shared by the programs list and a program's page. `request` opens the right dialog;
 * `dialogs` must be rendered once by the caller. `onDone` runs after a successful change so the caller can reload.
 */
export function useProgramLifecycle(onDone: () => void) {
  const [start, setStart] = useState<Target | null>(null);
  const [end, setEnd] = useState<Target | null>(null);
  const [busy, setBusy] = useState(false);

  /** `ok` is the success message; null means say nothing (keeping a future start date doesn't start the program). */
  async function run(fn: () => Promise<void>, ok: string | null) {
    setBusy(true);
    try {
      await fn();
      if (ok) toast.success(ok);
      setStart(null);
      setEnd(null);
      onDone();
    } catch (e) {
      toast.error(e instanceof ServiceError ? e.message : "Could not update the program.");
    } finally {
      setBusy(false);
    }
  }

  function request(action: ProgramLifecycleAction, target: Target) {
    const today = todayIso();
    if (action === "end") {
      setEnd(target);
      return;
    }
    // Starting on the start date (or with none set) needs no question; any other day asks whether to start from today.
    if (!target.startDate || target.startDate === today) {
      void run(() => getCoachingService().startProgram(target.id, false), `${target.name} has started.`);
      return;
    }
    setStart(target);
  }

  const dialogs = (
    <>
      <Dialog open={start != null} onOpenChange={(v) => !v && !busy && setStart(null)}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>Start {start?.name}</DialogTitle>
            <DialogDescription>
              This program&apos;s start date is {start ? fmtDate(start.startDate) : ""}, but today is {fmtDate(todayIso())}. Do you want to take today as the start date?
              The end date and the sessions will be worked out again from today, keeping the same number of sessions.
            </DialogDescription>
          </DialogHeader>
          <DialogFooter className="gap-2 sm:gap-2">
            <Button variant="outline" disabled={busy} onClick={() => start && void run(() => getCoachingService().startProgram(start.id, false), null)}>
              Keep {start ? fmtDate(start.startDate) : "the date"}
            </Button>
            <Button disabled={busy} onClick={() => start && void run(() => getCoachingService().startProgram(start.id, true), `${start.name} started today.`)}>
              {busy ? "Starting…" : "Start today"}
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>

      <ConfirmDialog
        open={end != null}
        destructive
        busy={busy}
        title="End Program"
        description={
          <>
            End <span className="font-semibold text-foreground">{end?.name}</span> today? Its upcoming sessions will be cancelled and no new ones will be created.
          </>
        }
        confirmLabel="Yes, End Program"
        busyLabel="Ending…"
        onConfirm={() => end && void run(() => getCoachingService().endProgram(end.id), `${end.name} has ended.`)}
        onCancel={() => setEnd(null)}
      />
    </>
  );

  return { request, dialogs, busy };
}
