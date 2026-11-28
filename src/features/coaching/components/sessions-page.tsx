"use client";

import { useCallback, useEffect, useMemo, useState } from "react";
import Link from "next/link";
import { ArrowLeft, CalendarClock, ChevronRight, MapPin, Plus, UserRound } from "lucide-react";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { ServiceError } from "@/services/shared/service-error";
import { getCoachingService } from "@/services/coaching";
import { useSportIds } from "@/features/facility/hooks/use-sport-filter";
import { usePermissionContext } from "@/features/auth/context/permission-provider";
import type { SessionBatch, SessionRow, SessionStatus } from "@/features/coaching/types";
import {
  EmptyState,
  ErrorState,
  PageHeader,
  Pagination,
  SESSION_STATUS_LABEL,
  TableSkeleton,
  batchTimingLabel,
  fmtDate,
  fmtDateTime,
  sessionStatusBadge,
} from "@/features/coaching/components/shared";

const PAGE_SIZE = 20;
const ALL = "ALL";

/** What is open: nothing (the batch list), one batch, or the individual Coach Scheduler sessions. */
type Open = { kind: "batch"; batch: SessionBatch } | { kind: "individual" } | null;

/**
 * Coaching sessions, grouped by batch: each batch is shown by its name and timings, and opening it lists that batch's
 * sessions. A batch whose program has not started yet is not shown (the database leaves it out).
 */
export function SessionsPage() {
  const perms = usePermissionContext();
  const facilityId = perms?.facilityId ?? null;
  const canCreate = perms?.can("COACHING_CREATE_SESSION") ?? false;
  const { sportIds, ready: sportsReady, key: sportKey } = useSportIds(facilityId);

  const [open, setOpen] = useState<Open>(null);
  const [batches, setBatches] = useState<SessionBatch[] | null>(null);
  const [individualCount, setIndividualCount] = useState(0);
  const [programId, setProgramId] = useState(ALL);
  const [error, setError] = useState<string | null>(null);

  const loadBatches = useCallback(async () => {
    if (!facilityId || !sportsReady) return;
    setError(null);
    const [list, individual] = await Promise.all([
      getCoachingService().listSessionBatches(facilityId, sportIds),
      getCoachingService()
        .listBatchSessions({ facilityId, batchId: null, sportIds, limit: 1 })
        .then((p) => p.totalCount)
        .catch(() => 0),
    ]);
    setBatches(list);
    setIndividualCount(individual);
  }, [facilityId, sportsReady, sportIds]);

  useEffect(() => {
    let cancelled = false;
    setBatches(null);
    loadBatches().catch((e) => {
      if (cancelled) return;
      setError(e instanceof ServiceError ? e.message : "Unable to load sessions.");
      setBatches([]);
    });
    return () => {
      cancelled = true;
    };
    // sportKey: reload when the top-bar sport selection changes.
  }, [loadBatches, sportKey]);

  const programs = useMemo(() => {
    const seen = new Map<string, string>();
    for (const b of batches ?? []) seen.set(b.programId, b.programName);
    return [...seen.entries()].map(([id, name]) => ({ id, name }));
  }, [batches]);
  const visible = (batches ?? []).filter((b) => programId === ALL || b.programId === programId);

  const header = (
    <PageHeader
      title="Coach Scheduler"
      subtitle={open ? undefined : "Open a batch to see its sessions."}
      action={
        canCreate && (
          <Button asChild size="sm">
            <Link href="/coaching/sessions/new">
              <Plus className="h-4 w-4" aria-hidden /> Schedule Session
            </Link>
          </Button>
        )
      }
    />
  );

  if (open && facilityId) {
    return (
      <div className="space-y-4">
        {header}
        <BatchSessions facilityId={facilityId} open={open} sportIds={sportIds} onBack={() => setOpen(null)} />
      </div>
    );
  }

  return (
    <div className="space-y-4">
      {header}

      {programs.length > 1 && (
        <Card className="p-4">
          <div className="space-y-1.5">
            <span className="block text-xs text-muted-foreground">Program</span>
            <Select value={programId} onValueChange={setProgramId}>
              <SelectTrigger className="w-[14rem]">
                <SelectValue />
              </SelectTrigger>
              <SelectContent>
                <SelectItem value={ALL}>All Programs</SelectItem>
                {programs.map((p) => (
                  <SelectItem key={p.id} value={p.id}>
                    {p.name}
                  </SelectItem>
                ))}
              </SelectContent>
            </Select>
          </div>
        </Card>
      )}

      {error ? (
        <Card className="p-0">
          <ErrorState message={error} onRetry={() => void loadBatches()} />
        </Card>
      ) : batches === null ? (
        <Card className="p-0">
          <TableSkeleton />
        </Card>
      ) : visible.length === 0 && individualCount === 0 ? (
        <Card className="p-0">
          <EmptyState message="No batch has started yet. A batch shows up here once its program has started." />
        </Card>
      ) : (
        <div className="grid grid-cols-1 gap-3 md:grid-cols-2 xl:grid-cols-3">
          {visible.map((b) => (
            <button
              key={b.batchId}
              type="button"
              onClick={() => setOpen({ kind: "batch", batch: b })}
              className="flex flex-col gap-2 rounded-xl border border-border bg-card p-4 text-left transition-colors hover:bg-accent/40"
            >
              <div className="flex items-start justify-between gap-2">
                <div className="min-w-0">
                  <p className="truncate font-semibold">{b.batchName}</p>
                  <p className="truncate text-xs text-muted-foreground">{b.programName}</p>
                </div>
                <Badge variant={b.programStatus === "ACTIVE" ? "success" : "secondary"}>{b.programStatus === "ACTIVE" ? "Active" : b.programStatus === "COMPLETED" ? "Completed" : "Paused"}</Badge>
              </div>
              <p className="flex items-center gap-1.5 text-sm font-medium">
                <CalendarClock className="h-4 w-4 shrink-0 text-muted-foreground" aria-hidden />
                {batchTimingLabel(b.daysOfWeek, b.startTime, b.endTime)}
              </p>
              <p className="flex items-center gap-1.5 text-xs text-muted-foreground">
                <MapPin className="h-3.5 w-3.5 shrink-0" aria-hidden /> {b.courtName}
                {b.coachName && (
                  <>
                    <UserRound className="ml-2 h-3.5 w-3.5 shrink-0" aria-hidden /> {b.coachName}
                  </>
                )}
              </p>
              <div className="mt-1 flex items-center justify-between text-xs text-muted-foreground">
                <span>
                  {b.upcomingCount} upcoming · {b.totalCount} total
                </span>
                <ChevronRight className="h-4 w-4" aria-hidden />
              </div>
            </button>
          ))}
          {individualCount > 0 && programId === ALL && (
            <button
              type="button"
              onClick={() => setOpen({ kind: "individual" })}
              className="flex flex-col gap-2 rounded-xl border border-dashed border-border bg-card p-4 text-left transition-colors hover:bg-accent/40"
            >
              <p className="font-semibold">Individual sessions</p>
              <p className="text-xs text-muted-foreground">Sessions scheduled one by one, outside a program.</p>
              <div className="mt-1 flex items-center justify-between text-xs text-muted-foreground">
                <span>{individualCount} total</span>
                <ChevronRight className="h-4 w-4" aria-hidden />
              </div>
            </button>
          )}
        </div>
      )}
    </div>
  );
}

/** One batch's sessions (or the individual sessions), with a status filter and paging. */
function BatchSessions({ facilityId, open, sportIds, onBack }: { facilityId: string; open: NonNullable<Open>; sportIds: string[] | null; onBack: () => void }) {
  const batch = open.kind === "batch" ? open.batch : null;
  const [status, setStatus] = useState(ALL);
  const [page, setPage] = useState(0);
  const [rows, setRows] = useState<SessionRow[] | null>(null);
  const [totalCount, setTotalCount] = useState(0);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => setPage(0), [status]);

  const load = useCallback(async () => {
    setError(null);
    const result = await getCoachingService().listBatchSessions({
      facilityId,
      batchId: batch?.batchId ?? null,
      status: status === ALL ? null : (status as SessionStatus),
      sportIds,
      limit: PAGE_SIZE,
      offset: page * PAGE_SIZE,
    });
    setRows(result.sessions);
    setTotalCount(result.totalCount);
  }, [facilityId, batch?.batchId, status, page, sportIds]);

  useEffect(() => {
    let cancelled = false;
    setRows(null);
    load().catch((e) => {
      if (cancelled) return;
      setError(e instanceof ServiceError ? e.message : "Unable to load sessions.");
      setRows([]);
    });
    return () => {
      cancelled = true;
    };
  }, [load]);

  return (
    <div className="space-y-4">
      <button type="button" onClick={onBack} className="flex items-center gap-1.5 text-sm text-muted-foreground hover:text-foreground">
        <ArrowLeft className="h-4 w-4" aria-hidden /> All batches
      </button>

      <Card className="p-4">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div className="min-w-0">
            <h2 className="text-lg font-semibold">{batch ? batch.batchName : "Individual sessions"}</h2>
            {batch ? (
              <>
                <p className="text-sm text-muted-foreground">
                  {batch.programName} · {batchTimingLabel(batch.daysOfWeek, batch.startTime, batch.endTime)}
                </p>
                <p className="text-xs text-muted-foreground">
                  {batch.courtName}
                  {batch.coachName ? ` · ${batch.coachName}` : ""}
                  {batch.programStartDate ? ` · Starts ${fmtDate(batch.programStartDate)}` : ""}
                  {batch.programEndDate ? ` · Ends ${fmtDate(batch.programEndDate)}` : ""}
                </p>
              </>
            ) : (
              <p className="text-sm text-muted-foreground">Sessions scheduled one by one, outside a program.</p>
            )}
          </div>
          <div className="space-y-1.5">
            <span className="block text-xs text-muted-foreground">Status</span>
            <Select value={status} onValueChange={setStatus}>
              <SelectTrigger className="w-[12rem]">
                <SelectValue />
              </SelectTrigger>
              <SelectContent>
                <SelectItem value={ALL}>All Status</SelectItem>
                {(Object.keys(SESSION_STATUS_LABEL) as SessionStatus[]).map((s) => (
                  <SelectItem key={s} value={s}>
                    {SESSION_STATUS_LABEL[s]}
                  </SelectItem>
                ))}
              </SelectContent>
            </Select>
          </div>
        </div>
      </Card>

      <Card className="p-0">
        {error ? (
          <ErrorState message={error} onRetry={() => void load()} />
        ) : rows === null ? (
          <TableSkeleton />
        ) : rows.length === 0 ? (
          <EmptyState message="No sessions match this filter." />
        ) : (
          <div className="overflow-x-auto">
            <Table>
              <TableHeader>
                <TableRow>
                  <TableHead>When</TableHead>
                  <TableHead>Coach</TableHead>
                  <TableHead>Court</TableHead>
                  <TableHead className="text-right">Students</TableHead>
                  <TableHead>Status</TableHead>
                </TableRow>
              </TableHeader>
              <TableBody>
                {rows.map((s) => (
                  <TableRow key={s.id}>
                    <TableCell className="whitespace-nowrap">
                      <Link href={`/coaching/sessions/${s.id}`} className="font-medium hover:underline">
                        {fmtDateTime(s.startAt)}
                      </Link>
                    </TableCell>
                    <TableCell className="text-muted-foreground">{s.coachName}</TableCell>
                    <TableCell className="text-muted-foreground">{s.courtName}</TableCell>
                    <TableCell className="text-right tabular-nums">
                      {s.enrolledCount} / {Math.max(s.capacity, s.enrolledCount)}
                    </TableCell>
                    <TableCell>{sessionStatusBadge(s.status)}</TableCell>
                  </TableRow>
                ))}
              </TableBody>
            </Table>
          </div>
        )}
        <Pagination page={page} pageSize={PAGE_SIZE} totalCount={totalCount} onPage={setPage} unit="sessions" />
      </Card>
    </div>
  );
}
