import {
  UNLIMITED_WINDOW_CAPACITY,
  type PlanTimeWindow,
  type PlanWizardDraft,
  type SportAccess,
  type SportSlot,
} from "@/features/memberships/create-plan-wizard";

/** The access-day pills on a sport: three ready-made sets, and Custom for anything else. */
export const ACCESS_DAY_PRESETS = [
  { key: "mon-fri", label: "Mon – Fri", days: [1, 2, 3, 4, 5] },
  { key: "mon-sat", label: "Mon – Sat", days: [1, 2, 3, 4, 5, 6] },
  { key: "all", label: "All Days", days: [0, 1, 2, 3, 4, 5, 6] },
] as const;

export type AccessDayPreset = (typeof ACCESS_DAY_PRESETS)[number]["key"] | "custom";

export function accessDayPreset(days: readonly number[]): AccessDayPreset {
  const sorted = [...new Set(days)].sort((a, b) => a - b).join(",");
  return ACCESS_DAY_PRESETS.find((p) => p.days.join(",") === sorted)?.key ?? "custom";
}

/** "Morning", "Afternoon", "Evening" or "Night" for a slot, from its start time — the same four periods the time picker uses. */
export function slotPeriod(startTime: string): { label: "Morning" | "Afternoon" | "Evening" | "Night"; night: boolean } {
  const hour = Number((startTime.split(":")[0] ?? "0")) || 0;
  if (hour < 11) return { label: "Morning", night: false };
  if (hour < 16) return { label: "Afternoon", night: false };
  if (hour < 20) return { label: "Evening", night: true };
  return { label: "Night", night: true };
}

/** What a sport starts with when it is first added to a plan: no courts yet, Mon–Sat, one hour-long slot. */
export function defaultSportAccess(newId: () => string): SportAccess {
  return { courtIds: [], days: [1, 2, 3, 4, 5, 6], slots: [{ id: newId(), startTime: "07:00", endTime: "08:00" }] };
}

/** The plan's courts, days and time windows, worked out from the sports that are in the plan. One window per slot per court. */
export function deriveFromAccess(
  access: Record<string, SportAccess>,
  included: readonly string[],
): Pick<PlanWizardDraft, "courtIds" | "playingDays" | "timeWindows"> {
  const courtIds: string[] = [];
  const days = new Set<number>();
  const timeWindows: PlanTimeWindow[] = [];
  for (const sportId of included) {
    const a = access[sportId];
    if (!a) continue;
    for (const id of a.courtIds) if (!courtIds.includes(id)) courtIds.push(id);
    for (const d of a.days) days.add(d);
    for (const slot of a.slots) {
      for (const courtId of a.courtIds) {
        timeWindows.push({
          id: `${slot.id}|${courtId}`,
          courtId,
          daysOfWeek: [...a.days].sort((x, y) => x - y),
          startTime: slot.startTime,
          endTime: slot.endTime,
          capacity: UNLIMITED_WINDOW_CAPACITY,
        });
      }
    }
  }
  return { courtIds, playingDays: [...days].sort((x, y) => x - y), timeWindows };
}

/** The draft with these sports' access applied: the per-sport data is stored and the plan-wide lists are recomputed from it. */
export function applySportAccess(draft: PlanWizardDraft, access: Record<string, SportAccess>, included: string[]): PlanWizardDraft {
  return { ...draft, sportAccess: access, includedSportIds: included, ...deriveFromAccess(access, included) };
}

/**
 * Per-sport access from an existing plan's windows ("Create similar"): each sport gets the courts its windows use, the days any of them
 * use, and one slot per distinct start–end time.
 */
export function accessFromWindows(
  windows: readonly PlanTimeWindow[],
  sportOfCourt: (courtId: string) => string | undefined,
  newId: () => string,
): { access: Record<string, SportAccess>; included: string[] } {
  const access: Record<string, SportAccess> = {};
  const included: string[] = [];
  for (const w of windows) {
    const sportId = sportOfCourt(w.courtId);
    if (!sportId) continue;
    let a = access[sportId];
    if (!a) {
      a = { courtIds: [], days: [], slots: [] };
      access[sportId] = a;
      included.push(sportId);
    }
    if (!a.courtIds.includes(w.courtId)) a.courtIds.push(w.courtId);
    for (const d of w.daysOfWeek) if (!a.days.includes(d)) a.days.push(d);
    if (!a.slots.some((s: SportSlot) => s.startTime === w.startTime && s.endTime === w.endTime)) {
      a.slots.push({ id: newId(), startTime: w.startTime, endTime: w.endTime });
    }
  }
  for (const a of Object.values(access)) a.days.sort((x, y) => x - y);
  return { access, included };
}

/** The first thing missing on a sport that is in the plan ("Select at least one Badminton court."), or null when each is complete. */
export function sportAccessProblem(
  access: Record<string, SportAccess>,
  included: readonly string[],
  sportName: (sportId: string) => string,
): string | null {
  for (const id of included) {
    const a = access[id];
    const name = sportName(id);
    if (!a || a.courtIds.length === 0) return `Select at least one ${name} court.`;
    if (a.days.length === 0) return `Select at least one playing day for ${name}.`;
    if (a.slots.length === 0) return `Add at least one time slot for ${name}.`;
  }
  return null;
}
