"use client";

import { useCallback, useEffect, useState } from "react";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { usePermissionContext } from "@/features/auth/context/permission-provider";
import { getCoachingService } from "@/services/coaching";
import { ServiceError } from "@/services/shared/service-error";
import type { PendingSession } from "@/features/coaching/types";
import { fmtDate, fmtTime } from "@/features/coaching/components/shared";

/**
 * The prompt a coach cannot dismiss: every session of theirs that has started has to be marked Completed or Skipped before they carry on.
 * (The owner, or anyone who may edit coaching sessions, can also mark a session from its page.) Checked when the page opens and every minute.
 * A skipped session was not held, so every student on it gets one more session.
 */
export function CoachSessionPrompt() {
  const perms = usePermissionContext();
  const facilityId = perms?.facilityId ?? null;
  const active = perms?.coachLogin ?? false;
  const [pending, setPending] = useState<PendingSession[]>([]);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  const load = useCallback(async () => {
    if (!facilityId) return;
    try {
      setPending((await getCoachingService().listCoachPendingSessions(facilityId)).filter((s) => s.enrolledCount > 0));
    } catch {
      // the prompt is best-effort: if the list can't be read, nothing is blocked
    }
  }, [facilityId]);

  useEffect(() => {
    if (!active) return;
    void load();
    const timer = setInterval(() => void load(), 60_000);
    const onFocus = () => void load();
    window.addEventListener("focus", onFocus);
    return () => {
      clearInterval(timer);
      window.removeEventListener("focus", onFocus);
    };
  }, [active, load]);

  async function mark(s: PendingSession, outcome: "COMPLETED" | "SKIPPED") {
    setBusyId(s.id);
    setError(null);
    try {
      await getCoachingService().markSession(s.id, outcome);
      await load();
    } catch (e) {
      setError(e instanceof ServiceError ? e.message : "Could not update the session.");
    } finally {
      setBusyId(null);
    }
  }

  if (!active) return null;

  return (
    <Dialog open={pending.length > 0}>
      <DialogContent
        // Mandatory: no close button, and neither Escape nor a click outside closes it.
        className="max-h-[90vh] overflow-y-auto [&>button]:hidden"
        onEscapeKeyDown={(e) => e.preventDefault()}
        onInteractOutside={(e) => e.preventDefault()}
        onPointerDownOutside={(e) => e.preventDefault()}
      >
        <DialogHeader>
          <DialogTitle>Mark your {pending.length === 1 ? "session" : "sessions"}</DialogTitle>
          <DialogDescription>
            Was {pending.length === 1 ? "this session" : "each session"} held? Choose Completed, or Skipped if it did not happen. If a student didn&apos;t come, mark Completed
            here and then mark that student Not Joined on their page.
          </DialogDescription>
        </DialogHeader>
        <ul className="space-y-3">
          {pending.map((s) => (
            <li key={s.id} className="rounded-lg border border-border p-3">
              <p className="font-medium">{s.batchName ?? s.programName}</p>
              <p className="text-xs text-muted-foreground">
                {s.batchName ? `${s.programName} · ` : ""}
                {fmtDate(s.startAt)} · {fmtTime(s.startAt)} – {fmtTime(s.endAt)} · {s.enrolledCount} {s.enrolledCount === 1 ? "student" : "students"}
              </p>
              <div className="mt-3 flex gap-2">
                <Button size="sm" disabled={busyId === s.id} onClick={() => void mark(s, "COMPLETED")}>
                  Completed
                </Button>
                <Button size="sm" variant="outline" disabled={busyId === s.id} onClick={() => void mark(s, "SKIPPED")}>
                  Skipped
                </Button>
              </div>
            </li>
          ))}
        </ul>
        {error && (
          <p role="alert" className="text-sm text-destructive">
            {error}
          </p>
        )}
      </DialogContent>
    </Dialog>
  );
}
