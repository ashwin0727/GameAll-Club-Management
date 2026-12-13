"use client";

import { useState } from "react";
import { AlertTriangle, CalendarClock, CalendarCog, ChevronDown, Check, ChevronRight, Copy, FileText, Info, LayoutGrid, Moon, Plus, Sun, Trash2, Users } from "lucide-react";
import { Card } from "@/components/ui/card";
import { followingSlot, oneHourAfter } from "@/features/memberships/day-shortcuts";
import { ToggleSwitch } from "@/features/bookings/components/toggle-switch";
import { TimeField } from "@/features/memberships/components/time-field";
import { formatClock12 } from "@/features/memberships/components/member-schedule-grid";
import { formatDayRuns, type PlanWizardDraft, type SportAccess, type SportSlot } from "@/features/memberships/create-plan-wizard";
import { ACCESS_DAY_PRESETS, accessDayPreset, defaultSportAccess, slotPeriod } from "@/features/memberships/sport-access";
import { windowsForDay } from "@/features/bookings/slots";
import type { PlayingArea } from "@/features/courts-setup/types";
import type { OperatingSchedule } from "@/features/operating-hours/types";
import { cn } from "@/lib/utils";

const DAY_ABBR = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];

/** A sport the club has courts for: its courts are what a plan can give access to. */
export interface PlanSport {
  id: string;
  name: string;
  courts: PlayingArea[];
}

function toMinutes(t: string): number {
  const [h, m] = t.split(":").map(Number);
  return (h ?? 0) * 60 + (m ?? 0);
}

/** Whether `startTime`-`endTime` sits fully inside a court's operating hours on every one of `days` — informational only (no operating-hours
 *  record for a court just means "no data", not "closed", so this never blocks Next, only warns). */
function outsideOperatingHours(
  schedules: Map<string, OperatingSchedule | null> | undefined,
  courtId: string,
  days: number[],
  startTime: string,
  endTime: string,
): boolean {
  if (!schedules || schedules.size === 0) return false;
  const schedule = schedules.get(courtId);
  if (!schedule) return false;
  const startMin = toMinutes(startTime);
  const endMin = toMinutes(endTime);
  return days.some((dow) => {
    const day = schedule.days.find((d) => d.dayOfWeek === dow);
    if (!day) return false;
    if (day.isClosed) return true;
    if (day.is24Hours) return false;
    return !windowsForDay(day).some((w) => startMin >= w.startMin && endMin <= w.endMin);
  });
}

let slotIdSeq = 0;
export function newSlotId(): string {
  slotIdSeq += 1;
  return `s-${Date.now()}-${slotIdSeq}`;
}

const PURPLE = "text-[#4817C2]";

/** Left column: the sports the club has courts for. Tick one to put it in the plan; click one to set up its access. */
export function SportSelectPanel({
  sports,
  activeId,
  included,
  onSelect,
  onToggle,
}: {
  sports: PlanSport[];
  activeId: string | null;
  included: readonly string[];
  onSelect: (id: string) => void;
  onToggle: (id: string) => void;
}) {
  return (
    <Card className="h-fit space-y-3 rounded-2xl border-[#E9DFFB] p-4 dark:border-border">
      <div>
        <p className="text-lg font-extrabold text-[#1B1340] dark:text-foreground">Select Sports</p>
        <p className="text-xs text-muted-foreground">Choose the sports to include in this plan and configure access for each.</p>
      </div>
      <ul className="space-y-2">
        {sports.map((s) => {
          const on = included.includes(s.id);
          const active = s.id === activeId;
          return (
            <li key={s.id}>
              <div
                className={cn(
                  "flex items-center gap-3 rounded-xl border p-3 transition-colors",
                  active ? "border-[#4817C2] bg-[#F4EFFF] shadow-sm dark:bg-background" : "border-[#E9DFFB] bg-white hover:bg-[#F9F6FF] dark:border-border dark:bg-card",
                )}
              >
                <input
                  type="checkbox"
                  checked={on}
                  onChange={() => onToggle(s.id)}
                  aria-label={`Include ${s.name} in plan`}
                  className="h-4 w-4 shrink-0 rounded border-input accent-[#4817C2]"
                />
                <button type="button" onClick={() => onSelect(s.id)} className="flex min-w-0 flex-1 items-center gap-3 text-left" aria-label={`Set up ${s.name}`}>
                  <span className="min-w-0 flex-1">
                    <span className="block truncate text-sm font-bold text-[#1B1340] dark:text-foreground">{s.name}</span>
                    <span className="block text-xs text-muted-foreground">
                      {s.courts.length} {s.courts.length === 1 ? "Court" : "Courts"}
                    </span>
                  </span>
                  <ChevronRight className="h-4 w-4 shrink-0 text-muted-foreground" aria-hidden />
                </button>
              </div>
            </li>
          );
        })}
      </ul>
    </Card>
  );
}

/** Centre column: one sport's access — courts, days, time slots — plus the booking rules. */
export function CourtAccessStep({
  draft,
  sport,
  access,
  included,
  onChange,
  courtSchedules,
  loading,
  show,
  set,
  problem,
}: {
  draft: PlanWizardDraft;
  sport: PlanSport | null;
  /** The sport's access as stored, or null before it has ever been added. */
  access: SportAccess | null;
  included: boolean;
  /** Replaces this sport's access and whether it is in the plan. */
  onChange: (access: SportAccess, included: boolean) => void;
  courtSchedules: Map<string, OperatingSchedule | null> | undefined;
  loading: boolean;
  show: (field: string) => string | undefined;
  set: <K extends keyof PlanWizardDraft>(key: K, value: PlanWizardDraft[K]) => void;
  problem: string | null;
}) {
  const [customDays, setCustomDays] = useState(false);
  const [rulesOpen, setRulesOpen] = useState(false);

  if (loading) return <Card className="rounded-2xl p-6 text-sm text-muted-foreground">Loading courts…</Card>;
  if (!sport) {
    return (
      <Card className="rounded-2xl border-[#E9DFFB] p-6 text-sm text-muted-foreground dark:border-border">
        No active courts are set up at this facility yet, so there is nothing to give access to.
      </Card>
    );
  }

  const a: SportAccess = access ?? { courtIds: [], days: [], slots: [] };
  const allSelected = sport.courts.length > 0 && sport.courts.every((c) => a.courtIds.includes(c.id));
  const preset = accessDayPreset(a.days);
  const showCustom = customDays || preset === "custom";
  const update = (patch: Partial<SportAccess>) => onChange({ ...a, ...patch }, included);

  function toggleInclude(on: boolean) {
    // First time on: start from Mon–Sat with one slot, so there is something to see and edit.
    onChange(access && (access.slots.length > 0 || access.courtIds.length > 0) ? a : defaultSportAccess(newSlotId), on);
  }
  function toggleCourt(id: string) {
    update({ courtIds: a.courtIds.includes(id) ? a.courtIds.filter((c) => c !== id) : [...a.courtIds, id] });
  }
  function toggleDay(d: number) {
    update({ days: a.days.includes(d) ? a.days.filter((x) => x !== d) : [...a.days, d].sort((x, y) => x - y) });
  }
  function updateSlot(id: string, patch: Partial<SportSlot>) {
    update({ slots: a.slots.map((s) => (s.id === id ? { ...s, ...patch } : s)) });
  }
  function addSlot() {
    const last = a.slots[a.slots.length - 1];
    const next = last ? followingSlot(last.startTime, last.endTime) : { start: "07:00", end: "08:00" };
    update({ slots: [...a.slots, { id: newSlotId(), startTime: next.start, endTime: next.end }] });
  }
  function duplicateSlot(id: string) {
    const at = a.slots.findIndex((s) => s.id === id);
    const src = a.slots[at];
    if (!src) return;
    const next = followingSlot(src.startTime, src.endTime);
    update({ slots: [...a.slots.slice(0, at + 1), { id: newSlotId(), startTime: next.start, endTime: next.end }, ...a.slots.slice(at + 1)] });
  }

  const overlaps = (s: SportSlot) => a.slots.some((o) => o.id !== s.id && s.startTime < o.endTime && o.startTime < s.endTime);
  const outside = (s: SportSlot) => a.courtIds.some((cid) => outsideOperatingHours(courtSchedules, cid, a.days, s.startTime, s.endTime));

  return (
    <Card className="space-y-3 rounded-2xl border-[#E9DFFB] p-4 dark:border-border sm:p-5">
      <div className="flex items-center justify-between gap-3">
        <div className="flex min-w-0 items-center gap-3">
          <span className="flex h-11 w-11 shrink-0 items-center justify-center rounded-xl bg-[#F4EFFF] text-[#4817C2] dark:bg-background">
            <CalendarCog className="h-5 w-5" aria-hidden />
          </span>
          <div className="flex min-w-0 flex-wrap items-center gap-2">
            <h2 className="truncate text-xl font-extrabold text-[#1B1340] dark:text-foreground">{sport.name}</h2>
            <span className="rounded-full bg-[#F1EBFF] px-2.5 py-0.5 text-xs font-semibold text-[#4817C2] dark:bg-background">
              {sport.courts.length} {sport.courts.length === 1 ? "Court" : "Courts"}
            </span>
          </div>
        </div>
        <label className="flex shrink-0 items-center gap-2 text-sm font-medium">
          Include in Plan
          <ToggleSwitch checked={included} onChange={toggleInclude} label={`Include ${sport.name} in plan`} onClass="bg-[#4817C2]" />
        </label>
      </div>

      {!included ? (
        <p className="rounded-xl border border-dashed border-[#E4DAFB] p-6 text-center text-sm text-muted-foreground">
          {sport.name} is not in this plan. Turn on <span className="font-semibold">Include in Plan</span> to choose its courts, days and time slots.
        </p>
      ) : (
        <>
          {/* Court access */}
          <section className="space-y-2 border-t border-[#EFE8FC] pt-3 dark:border-border">
            <div className="flex items-center justify-between gap-2">
              <p className="text-base font-bold text-[#1B1340] dark:text-foreground">
                Court Access <span className="text-xs font-normal text-muted-foreground">(Select courts for this sport)</span>
              </p>
              <label className="flex items-center gap-1.5 text-xs text-muted-foreground">
                <input
                  type="checkbox"
                  checked={allSelected}
                  onChange={() => update({ courtIds: allSelected ? [] : sport.courts.map((c) => c.id) })}
                  className="h-4 w-4 rounded border-input accent-[#4817C2]"
                />
                Select All
              </label>
            </div>
            <div className="grid grid-cols-2 gap-2 sm:grid-cols-3 xl:grid-cols-4">
              {sport.courts.map((court) => {
                const selected = a.courtIds.includes(court.id);
                return (
                  <button
                    key={court.id}
                    type="button"
                    onClick={() => toggleCourt(court.id)}
                    aria-pressed={selected}
                    className={cn(
                      "relative flex flex-col items-center gap-1 rounded-xl border px-2 py-2 text-center transition-colors",
                      selected ? "border-[#4817C2] bg-[#F4EFFF] dark:bg-background" : "border-[#E9DFFB] bg-white hover:bg-[#F9F6FF] dark:border-border dark:bg-card",
                    )}
                  >
                    {selected && (
                      <span className="absolute right-1.5 top-1.5 flex h-4 w-4 items-center justify-center rounded-full bg-[#4817C2] text-white">
                        <Check className="h-2.5 w-2.5" strokeWidth={4} aria-hidden />
                      </span>
                    )}
                    <LayoutGrid className={cn("h-5 w-5", selected ? PURPLE : "text-muted-foreground")} aria-hidden />
                    <span className={cn("text-xs font-semibold", selected ? "text-[#1B1340] dark:text-foreground" : "text-muted-foreground")}>{court.name}</span>
                  </button>
                );
              })}
            </div>
            {show("courtIds") && a.courtIds.length === 0 && <p className="text-xs text-destructive">{show("courtIds")}</p>}
          </section>

          {/* Access days */}
          <section className="space-y-2 border-t border-[#EFE8FC] pt-3 dark:border-border">
            <p className="text-base font-bold text-[#1B1340] dark:text-foreground">
              Access Days <span className="text-xs font-normal text-muted-foreground">(When can members play?)</span>
            </p>
            <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
              {[...ACCESS_DAY_PRESETS.map((p) => ({ key: p.key as string, label: p.label as string })), { key: "custom", label: "Custom" }].map((p) => {
                const on = p.key === "custom" ? showCustom : !showCustom && preset === p.key;
                return (
                  <button
                    key={p.key}
                    type="button"
                    aria-pressed={on}
                    onClick={() => {
                      if (p.key === "custom") {
                        setCustomDays(true);
                        return;
                      }
                      setCustomDays(false);
                      update({ days: [...ACCESS_DAY_PRESETS.find((x) => x.key === p.key)!.days] });
                    }}
                    className={cn(
                      "flex h-9 items-center justify-center gap-1.5 rounded-xl border text-sm font-semibold transition-colors",
                      on ? "border-[#4817C2] bg-[#F4EFFF] text-[#1B1340] dark:bg-background dark:text-foreground" : "border-[#E9DFFB] bg-white text-muted-foreground hover:bg-[#F9F6FF] dark:border-border dark:bg-card",
                    )}
                  >
                    {p.label}
                    {on && <Check className={cn("h-3.5 w-3.5", PURPLE)} strokeWidth={3.5} aria-hidden />}
                  </button>
                );
              })}
            </div>
            {showCustom && (
              <div className="flex flex-wrap gap-1.5">
                {DAY_ABBR.map((label, i) => {
                  const on = a.days.includes(i);
                  return (
                    <button
                      key={i}
                      type="button"
                      aria-pressed={on}
                      onClick={() => toggleDay(i)}
                      className={cn(
                        "flex h-8 min-w-[3.25rem] items-center justify-center gap-1 rounded-md border px-2 text-xs font-semibold transition-colors",
                        on ? "border-[#4817C2] bg-[#F4EFFF] text-[#4817C2]" : "border-input text-muted-foreground hover:bg-accent/30",
                      )}
                    >
                      {on && <Check className="h-3 w-3" strokeWidth={3.5} aria-hidden />}
                      {label}
                    </button>
                  );
                })}
              </div>
            )}
            {show("playingDays") && a.days.length === 0 && <p className="text-xs text-destructive">{show("playingDays")}</p>}
          </section>

          {/* Time slots */}
          <section className="space-y-2 border-t border-[#EFE8FC] pt-3 dark:border-border">
            <p className="text-base font-bold text-[#1B1340] dark:text-foreground">
              Playing Time Slots <span className="text-xs font-normal text-muted-foreground">(When can members book?)</span>
            </p>
            <div className="space-y-1.5">
              {a.slots.map((s) => {
                const period = slotPeriod(s.startTime);
                const Icon = period.night ? Moon : Sun;
                return (
                  <div key={s.id} className="rounded-xl bg-[#F9F6FF] px-2.5 py-2 dark:bg-background" data-testid="sport-slot">
                    <div className="flex flex-wrap items-center gap-x-3 gap-y-2">
                      <span className="flex w-28 shrink-0 items-center gap-2 text-sm font-bold text-[#1B1340] dark:text-foreground">
                        <Icon className={cn("h-4 w-4", PURPLE)} aria-hidden /> {period.label}
                      </span>
                      <div className="flex min-w-0 flex-1 items-center gap-2">
                        <TimeField value={s.startTime} onChange={(v) => updateSlot(s.id, { startTime: v, endTime: oneHourAfter(v) })} ariaLabel={`Start time, ${period.label} slot`} />
                        <span className="text-muted-foreground" aria-hidden>
                          –
                        </span>
                        <TimeField value={s.endTime} onChange={(v) => updateSlot(s.id, { endTime: v })} ariaLabel={`End time, ${period.label} slot`} />
                      </div>
                      <div className="ml-auto flex items-center gap-1">
                        <button
                          type="button"
                          onClick={() => duplicateSlot(s.id)}
                          aria-label="Duplicate This Time Slot"
                          title="Duplicate this time slot (the next hour)"
                          className="flex h-9 w-9 items-center justify-center rounded-lg text-muted-foreground transition-colors hover:bg-accent hover:text-foreground"
                        >
                          <Copy className="h-4 w-4" aria-hidden />
                        </button>
                        <button
                          type="button"
                          onClick={() => update({ slots: a.slots.filter((x) => x.id !== s.id) })}
                          aria-label="Remove This Time Slot"
                          className="flex h-9 w-9 items-center justify-center rounded-lg text-muted-foreground transition-colors hover:bg-destructive/10 hover:text-destructive"
                        >
                          <Trash2 className="h-4 w-4" aria-hidden />
                        </button>
                      </div>
                    </div>
                    {overlaps(s) && (
                      <p className="mt-2 flex items-center gap-1.5 text-xs text-warning">
                        <AlertTriangle className="h-3.5 w-3.5 shrink-0" aria-hidden />
                        Overlaps another slot of {sport.name}, allowed (courts can share capacity), just flagging it.
                      </p>
                    )}
                    {outside(s) && (
                      <p className="mt-2 flex items-center gap-1.5 text-xs text-destructive">
                        <AlertTriangle className="h-3.5 w-3.5 shrink-0" aria-hidden />
                        This falls outside a selected court&apos;s operating hours on at least one of the days.
                      </p>
                    )}
                  </div>
                );
              })}
              {a.slots.length === 0 && <p className="rounded-xl border border-dashed border-input p-4 text-center text-xs text-muted-foreground">No time slots yet. Add one below.</p>}
            </div>
            <button
              type="button"
              onClick={addSlot}
              className="flex h-9 items-center gap-1.5 rounded-lg border border-[#C9B6F5] bg-white px-3 text-xs font-semibold text-[#4817C2] transition-colors hover:bg-[#F4EFFF] dark:bg-card"
            >
              <Plus className="h-3.5 w-3.5" aria-hidden />
              Add Time Slot
            </button>
            {show("timeWindows") && <p className="text-xs text-destructive">{show("timeWindows")}</p>}
          </section>
        </>
      )}

      {problem && <p className="rounded-lg bg-destructive/10 p-2.5 text-xs text-destructive">{problem}</p>}

      {/* Booking rules (for the whole plan) */}
      <section className="border-t border-[#EFE8FC] pt-3 dark:border-border">
        <button type="button" onClick={() => setRulesOpen((o) => !o)} aria-expanded={rulesOpen} className="flex w-full items-center gap-3 text-left">
          <span className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl bg-[#F4EFFF] text-[#4817C2] dark:bg-background">
            <CalendarClock className="h-5 w-5" aria-hidden />
          </span>
          <span className="min-w-0 flex-1">
            <span className="block text-base font-bold text-[#1B1340] dark:text-foreground">
              Booking Rules <span className="text-xs font-normal text-muted-foreground">(Optional)</span>
            </span>
            <span className="block text-xs text-muted-foreground">Limit bookings, or add advance booking rules.</span>
          </span>
          <ChevronDown className={cn("h-5 w-5 shrink-0 text-muted-foreground transition-transform", rulesOpen && "rotate-180")} aria-hidden />
        </button>
        {rulesOpen && (
          <div className="mt-2.5 space-y-2.5">
            <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
              <div className="flex items-center justify-between gap-3 rounded-xl border border-input p-3">
                <div className="flex items-center gap-2.5">
                  <span className="flex h-9 w-9 shrink-0 items-center justify-center rounded-lg bg-[#07101F] text-white">
                    <CalendarClock className="h-4.5 w-4.5" aria-hidden />
                  </span>
                  <div>
                    <p className="text-sm font-semibold text-foreground">Allow Advance Booking</p>
                    <p className="text-xs text-muted-foreground">Let members book slots in advance</p>
                  </div>
                </div>
                <ToggleSwitch checked={draft.allowAdvanceBooking} onChange={(v) => set("allowAdvanceBooking", v)} label="Allow Advance Booking" onClass="bg-[#4817C2]" />
              </div>
              <div className="flex items-center justify-between gap-3 rounded-xl border border-input p-3">
                <div className="flex items-center gap-2.5">
                  <span className="flex h-9 w-9 shrink-0 items-center justify-center rounded-lg bg-blue-500/10 text-blue-600 dark:text-blue-400">
                    <Users className="h-4.5 w-4.5" aria-hidden />
                  </span>
                  <div>
                    <p className="text-sm font-semibold text-foreground">Limit Consecutive Slots</p>
                    <p className="text-xs text-muted-foreground">Restrict back-to-back bookings</p>
                  </div>
                </div>
                <ToggleSwitch checked={draft.limitConsecutiveSlots} onChange={(v) => set("limitConsecutiveSlots", v)} label="Limit Consecutive Slots" onClass="bg-[#4817C2]" />
              </div>
            </div>
            <div className="rounded-xl border border-border p-3">
              <p className="text-sm font-semibold text-foreground">Membership Reserved Time</p>
              <p className="mt-1 text-xs leading-relaxed text-foreground/80">
                Selected court capacity is reserved for members on this plan. Guest bookings cannot use this reserved capacity unless the owner explicitly releases it,
                from the same Release Member Time to Guest workflow already used elsewhere. This rule applies the same way for Time Based and Recurring plans.
              </p>
            </div>
          </div>
        )}
      </section>
    </Card>
  );
}

/** Right column: what members get, sport by sport. */
export function PlanAccessSummary({ draft, sports }: { draft: PlanWizardDraft; sports: PlanSport[] }) {
  const shown = sports.filter((s) => draft.includedSportIds.includes(s.id));
  return (
    <div className="space-y-4">
      <Card className="space-y-3 rounded-2xl border-[#E9DFFB] p-4 dark:border-border">
        <div className="flex items-center gap-3">
          <span className="flex h-11 w-11 shrink-0 items-center justify-center rounded-xl bg-[#F4EFFF] text-[#4817C2] dark:bg-background">
            <FileText className="h-5 w-5" aria-hidden />
          </span>
          <div>
            <p className="text-lg font-extrabold text-[#1B1340] dark:text-foreground">Plan Access Summary</p>
            <p className="text-xs text-muted-foreground">Here&apos;s what members can access.</p>
          </div>
        </div>
        {shown.length === 0 ? (
          <p className="rounded-xl border border-dashed border-[#E4DAFB] p-4 text-center text-xs text-muted-foreground">No sport is in this plan yet.</p>
        ) : (
          shown.map((s) => {
            const a = draft.sportAccess[s.id];
            const names = (a?.courtIds ?? []).map((id) => s.courts.find((c) => c.id === id)?.name).filter(Boolean) as string[];
            return (
              <div key={s.id} className="rounded-xl bg-[#F4EFFF] p-3 text-sm dark:bg-background" data-testid={`access-summary-${s.id}`}>
                <p className="font-bold text-[#1B1340] dark:text-foreground">{s.name}</p>
                <dl className="mt-1.5 space-y-1 text-xs">
                  <div className="flex gap-2">
                    <dt className="w-12 shrink-0 text-muted-foreground">Courts:</dt>
                    <dd className="min-w-0 font-medium">
                      {names.length > 0 ? names.join(", ") : "—"} {names.length > 0 && <span className="text-muted-foreground">({names.length} total)</span>}
                    </dd>
                  </div>
                  <div className="flex gap-2">
                    <dt className="w-12 shrink-0 text-muted-foreground">Days:</dt>
                    <dd className="font-medium">{a && a.days.length > 0 ? (a.days.length === 7 ? "All Days" : formatDayRuns(a.days)) : "—"}</dd>
                  </div>
                  <div className="flex gap-2">
                    <dt className="w-12 shrink-0 text-muted-foreground">Time:</dt>
                    <dd className="font-medium">
                      {a && a.slots.length > 0 ? a.slots.map((t) => <span key={t.id} className="block">{formatClock12(t.startTime)} – {formatClock12(t.endTime)}</span>) : "—"}
                    </dd>
                  </div>
                </dl>
              </div>
            );
          })
        )}
        <p className="flex items-start gap-2 rounded-xl bg-[#F4EFFF] p-3 text-xs text-foreground/80 dark:bg-background">
          <Info className={cn("mt-0.5 h-3.5 w-3.5 shrink-0", PURPLE)} aria-hidden />
          You can review the complete plan summary in the next step before creating.
        </p>
      </Card>
    </div>
  );
}
