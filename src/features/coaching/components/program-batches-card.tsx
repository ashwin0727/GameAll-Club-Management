"use client";

import { useEffect, useState } from "react";
import { Pencil, Plus, Trash2 } from "lucide-react";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { ConfirmDialog } from "@/components/shared/confirm-dialog";
import { Dialog, DialogContent, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import { TimeField } from "@/features/memberships/components/time-field";
import { usePlayingAreasList } from "@/features/memberships/hooks/use-member-schedule";
import { courtsForSport } from "@/features/memberships/sport-scope";
import { usePermissionContext } from "@/features/auth/context/permission-provider";
import { ServiceError } from "@/services/shared/service-error";
import { getCoachingService } from "@/services/coaching";
import type { CoachOption, ProgramBatch, ProgramDetail } from "@/features/coaching/types";
import { Chip, batchTimingLabel } from "@/features/coaching/components/shared";
import { DAY_LABELS_SHORT, daysPerWeekError, findBatchConflict } from "@/features/coaching/components/use-program-wizard-form";

/**
 * A program's batches: several are allowed (each on its own days and times), and every part of a batch can be changed
 * except which coach runs it. The database refuses a batch that shares a day and time with another batch of the same
 * program, or whose court or coach is already held at that time.
 */
export function ProgramBatchesCard({ program, canManage, onChanged }: { program: ProgramDetail; canManage: boolean; onChanged: () => void }) {
  const [editing, setEditing] = useState<ProgramBatch | "new" | null>(null);
  const [pendingDelete, setPendingDelete] = useState<ProgramBatch | null>(null);
  const [deleting, setDeleting] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function confirmDelete() {
    if (!pendingDelete) return;
    setDeleting(true);
    setError(null);
    try {
      await getCoachingService().deleteProgramBatch(pendingDelete.id);
      setPendingDelete(null);
      onChanged();
    } catch (e) {
      setPendingDelete(null);
      setError(e instanceof ServiceError ? e.message : "Could not remove this batch.");
    } finally {
      setDeleting(false);
    }
  }

  return (
    <Card className="p-4">
      <div className="flex items-center justify-between">
        <h2 className="text-sm font-semibold">Batches</h2>
        {canManage && (
          <Button size="sm" variant="outline" onClick={() => setEditing("new")}>
            <Plus className="h-4 w-4" aria-hidden /> Add batch
          </Button>
        )}
      </div>
      {error && <p role="alert" className="mt-2 text-sm text-destructive">{error}</p>}
      {program.batches.length === 0 ? (
        <p className="mt-2 text-sm text-muted-foreground">No batches set up for this program yet.</p>
      ) : (
        <ul className="mt-3 space-y-2">
          {program.batches.map((b) => (
            <li key={b.id} className="flex items-center justify-between gap-3 rounded-lg border border-border p-3 text-sm">
              <div className="min-w-0">
                <p className="font-medium">{b.name}</p>
                <p className="truncate text-xs text-muted-foreground">
                  {batchTimingLabel(b.daysOfWeek, b.startTime, b.endTime)} · {b.courtName}
                  {b.coachName ? ` · ${b.coachName}` : ""}
                </p>
              </div>
              <div className="flex shrink-0 items-center gap-1.5">
                <Badge variant={b.status === "ACTIVE" ? "success" : "secondary"}>
                  {b.enrolledCount ?? 0} / {Math.max(b.capacity, b.enrolledCount ?? 0)}
                </Badge>
                {canManage && (
                  <>
                    <button type="button" aria-label={`Edit ${b.name}`} onClick={() => setEditing(b)} className="rounded-md p-1.5 text-muted-foreground hover:bg-accent">
                      <Pencil className="h-4 w-4" aria-hidden />
                    </button>
                    <button type="button" aria-label={`Remove ${b.name}`} onClick={() => setPendingDelete(b)} className="rounded-md p-1.5 text-muted-foreground hover:bg-destructive/10 hover:text-destructive">
                      <Trash2 className="h-4 w-4" aria-hidden />
                    </button>
                  </>
                )}
              </div>
            </li>
          ))}
        </ul>
      )}

      {editing && (
        <BatchDialog
          program={program}
          batch={editing === "new" ? null : editing}
          onClose={() => setEditing(null)}
          onSaved={() => {
            setEditing(null);
            onChanged();
          }}
        />
      )}

      <ConfirmDialog
        open={pendingDelete != null}
        destructive
        busy={deleting}
        title="Remove Batch"
        description={
          <>
            Remove <span className="font-semibold text-foreground">{pendingDelete?.name}</span>? Its upcoming sessions are removed too. Sessions that already ran are kept.
          </>
        }
        confirmLabel="Yes, Remove"
        busyLabel="Removing…"
        onConfirm={() => void confirmDelete()}
        onCancel={() => setPendingDelete(null)}
      />
    </Card>
  );
}

function BatchDialog({ program, batch, onClose, onSaved }: { program: ProgramDetail; batch: ProgramBatch | null; onClose: () => void; onSaved: () => void }) {
  const perms = usePermissionContext();
  const facilityId = perms?.facilityId ?? null;
  const areasQuery = usePlayingAreasList(facilityId);
  const courts = courtsForSport((areasQuery.data ?? []).filter((a) => a.status === "ACTIVE"), program.facilitySportId);
  const [coaches, setCoaches] = useState<CoachOption[]>([]);

  const [name, setName] = useState(batch?.name ?? "");
  const [days, setDays] = useState<number[]>(batch?.daysOfWeek ?? []);
  const [startTime, setStartTime] = useState(batch?.startTime.slice(0, 5) ?? "16:00");
  const [endTime, setEndTime] = useState(batch?.endTime.slice(0, 5) ?? "17:00");
  const [courtId, setCourtId] = useState(batch?.courtId ?? "");
  const [coachId, setCoachId] = useState(batch?.coachId ?? "");
  const [capacity, setCapacity] = useState(String(batch?.capacity ?? program.defaultCapacity));
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    if (!facilityId || batch) return; // an existing batch keeps its coach; only a new one picks
    getCoachingService().listCoachOptions(facilityId).then(setCoaches).catch(() => setCoaches([]));
  }, [facilityId, batch]);

  const others = program.batches.filter((b) => b.id !== batch?.id && b.status === "ACTIVE");
  const clash = days.length > 0 && endTime > startTime ? findBatchConflict(others, { name: "", daysOfWeek: days, startTime, endTime, courtId }) : null;
  const capacityNum = Number(capacity);
  // The days must match the program's Sessions Per Week (3 sessions a week = exactly 3 days).
  const daysError = daysPerWeekError(days, program.sessionsPerWeek);
  const valid = name.trim() !== "" && days.length > 0 && Boolean(courtId) && endTime > startTime && capacityNum >= 1 && !clash && !daysError;

  async function save() {
    setBusy(true);
    setError(null);
    try {
      if (batch) {
        await getCoachingService().updateProgramBatch({ batchId: batch.id, name: name.trim(), courtId, daysOfWeek: days, startTime, endTime, capacity: capacityNum });
      } else {
        await getCoachingService().createProgramBatch({ programId: program.id, courtId, coachId: coachId || null, name: name.trim(), daysOfWeek: days, startTime, endTime, capacity: capacityNum });
      }
      onSaved();
    } catch (e) {
      setError(e instanceof ServiceError ? e.message : "Could not save this batch.");
      setBusy(false);
    }
  }

  return (
    <Dialog open onOpenChange={(v) => !v && !busy && onClose()}>
      <DialogContent className="max-h-[90vh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle>{batch ? "Edit Batch" : "Add Batch"}</DialogTitle>
        </DialogHeader>
        <div className="space-y-3">
          <div className="space-y-1.5">
            <Label htmlFor="batch-name">Batch name</Label>
            <Input id="batch-name" value={name} onChange={(e) => setName(e.target.value)} placeholder="e.g. Evening Batch" />
          </div>
          <div className="space-y-1.5">
            <Label>Days</Label>
            <div className="flex flex-wrap gap-2">
              {DAY_LABELS_SHORT.map((d, i) => (
                <Chip key={d} label={d} selected={days.includes(i)} onToggle={() => setDays((cur) => (cur.includes(i) ? cur.filter((x) => x !== i) : [...cur, i].sort()))} />
              ))}
            </div>
          </div>
          <div className="grid grid-cols-2 gap-3">
            <div className="space-y-1.5">
              <Label>Start time</Label>
              <TimeField ariaLabel="Start time" value={startTime} onChange={setStartTime} />
            </div>
            <div className="space-y-1.5">
              <Label>End time</Label>
              <TimeField ariaLabel="End time" value={endTime} onChange={setEndTime} />
            </div>
          </div>
          {endTime <= startTime && <p className="text-xs text-destructive">The end time must be after the start time.</p>}
          <div className="space-y-1.5">
            <Label>Court</Label>
            <Select value={courtId} onValueChange={setCourtId}>
              <SelectTrigger>
                <SelectValue placeholder="Select a court" />
              </SelectTrigger>
              <SelectContent>
                {courts.map((c) => (
                  <SelectItem key={c.id} value={c.id}>
                    {c.name}
                  </SelectItem>
                ))}
              </SelectContent>
            </Select>
          </div>
          <div className="space-y-1.5">
            <Label>Coach</Label>
            {batch ? (
              <Input value={batch.coachName ?? "No coach"} disabled />
            ) : (
              <Select value={coachId} onValueChange={setCoachId}>
                <SelectTrigger>
                  <SelectValue placeholder="Select a coach" />
                </SelectTrigger>
                <SelectContent>
                  {coaches.map((c) => (
                    <SelectItem key={c.id} value={c.id}>
                      {c.name}
                    </SelectItem>
                  ))}
                </SelectContent>
              </Select>
            )}
          </div>
          <div className="space-y-1.5">
            <Label htmlFor="batch-capacity">Capacity</Label>
            <Input id="batch-capacity" type="number" min="1" value={capacity} onChange={(e) => setCapacity(e.target.value)} />
          </div>
          {daysError && <p role="alert" className="text-sm text-destructive">{daysError}</p>}
          {clash && <p role="alert" className="text-sm text-destructive">{clash}</p>}
          {error && <p role="alert" className="text-sm text-destructive">{error}</p>}
        </div>
        <DialogFooter>
          <Button variant="outline" disabled={busy} onClick={onClose}>
            Cancel
          </Button>
          <Button disabled={busy || !valid} onClick={() => void save()}>
            {busy ? "Saving…" : "Save"}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
