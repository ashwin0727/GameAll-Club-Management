export type PlanWizardStep = 1 | 2 | 3;

export const PLAN_WIZARD_STEPS: { step: PlanWizardStep; title: string; hint: string }[] = [
  { step: 1, title: "Plan Details", hint: "Name, duration & pricing" },
  { step: 2, title: "Court Access", hint: "Set court timings" },
  { step: 3, title: "Review & Create", hint: "Confirm and publish" },
];

/** Fixed duration presets, in days — "Custom" lets the owner type any other length. Reused for
 *  both a TIME_BASED plan's Duration and a RECURRING plan's Billing Interval, since `durationDays`
 *  is the same field either way (see PlanWizardDraft's own note on it). */
export const DURATION_PRESETS: { label: string; days: number | null }[] = [
  { label: "1 Month", days: 30 },
  { label: "3 Months", days: 90 },
  { label: "6 Months", days: 180 },
  { label: "1 Year", days: 365 },
  { label: "Custom", days: null },
];

export const PLAN_CATEGORIES = ["Regular Membership", "Premium Membership", "Student Membership", "Corporate Membership", "Other"];

/**
 * One recurring slot this plan reserves — becomes a real `membership_batches` row (via the
 * existing `createBatch`) once the plan itself exists, exactly the mechanism the Add Member
 * wizard's own Playing Schedule step already writes to. `id` is a local draft key only, so
 * added/removed windows can be tracked before any of them are real rows.
 */
export interface PlanTimeWindow {
  id: string;
  courtId: string;
  daysOfWeek: number[];
  startTime: string; // "HH:MM"
  endTime: string;
  capacity: number;
}

/** One time slot of a sport's access ("7:00–8:00"): it applies to every court the sport has chosen, on the sport's days. */
export interface SportSlot {
  id: string;
  startTime: string; // "HH:MM"
  endTime: string;
}

/** What one sport contributes to a plan: the courts members may use, the days, and the time slots. */
export interface SportAccess {
  courtIds: string[];
  /** 0=Sunday..6=Saturday. */
  days: number[];
  slots: SportSlot[];
}

export interface PlanWizardDraft {
  name: string;
  description: string;
  planType: "TIME_BASED" | "RECURRING";
  category: string;
  priceInr: number;
  durationDays: number;
  /** 0 means "not set" — folded to `undefined` on save, same as an empty field. */
  joiningFeeInr: number;
  securityDepositInr: number;
  /** The Plan Details step's badge toggle — `badgeText` is kept even while `showBadge` is off,
   *  so switching it back on restores whatever was typed before. */
  showBadge: boolean;
  badgeText: string;
  /** Which courts this plan can reserve time on. A time window's own courtId must be one of these. */
  courtIds: string[];
  /** The day set new time windows default to when added — each window still carries its own
   *  daysOfWeek afterward, same as a real membership_batches row does. */
  playingDays: number[];
  timeWindows: PlanTimeWindow[];
  /** Court Access, sport by sport (keyed by facility sport id). `courtIds`, `playingDays` and `timeWindows` above are worked out from
   *  the sports in `includedSportIds` (see sport-access.ts), so saving and the review keep reading them as before. */
  sportAccess: Record<string, SportAccess>;
  includedSportIds: string[];
  /** Booking-flow preferences — captured for the owner's reference and folded into the plan's
   *  features, since neither has a real enforcement mechanism in the booking engine yet. */
  allowAdvanceBooking: boolean;
  limitConsecutiveSlots: boolean;
  features: string[];
  isActive: boolean;
}

/** Court/day/time slots aren't capacity-limited anywhere in the booking engine (see
 *  0089_membership_batches_unlimited_slots.sql) — Court Access doesn't expose a capacity field
 *  for that reason, and every window a plan creates gets this generously high placeholder
 *  instead of an artificial 1-member cap. */
export const UNLIMITED_WINDOW_CAPACITY = 999;

/** "Full name is required." / "Full name is invalid." — every field's message follows this shape. */
function requiredMsg(label: string): string {
  return `${label} is required.`;
}

export interface FieldErrors {
  [field: string]: string | undefined;
}

/**
 * Every field's own error, keyed by field name — mirrors the Add Member wizard's
 * `fieldErrors`/`validateStep` split: this is what the form shows under each input,
 * `validateStep` below is just the first of these, for the step tracker.
 */
export function fieldErrors(step: PlanWizardStep, draft: PlanWizardDraft): FieldErrors {
  const errors: FieldErrors = {};

  if (step === 1) {
    if (!draft.name.trim()) errors.name = requiredMsg("Plan name");
    if (draft.description.length > 200) errors.description = "Description can't be more than 200 characters.";
    if (!(draft.priceInr > 0)) errors.priceInr = "Price must be greater than 0.";
    if (!Number.isInteger(draft.durationDays) || draft.durationDays <= 0) errors.durationDays = "Duration must be at least 1 day.";
    if (draft.joiningFeeInr < 0) errors.joiningFeeInr = "Joining fee can't be negative.";
    if (draft.securityDepositInr < 0) errors.securityDepositInr = "Security deposit can't be negative.";
  }

  if (step === 2) {
    if (draft.courtIds.length === 0) errors.courtIds = "Select at least one court.";
    if (draft.playingDays.length === 0) errors.playingDays = "Select at least one playing day.";
    if (draft.timeWindows.length === 0) errors.timeWindows = "Add at least one time window.";
    const invalidWindow = draft.timeWindows.find((w) => w.startTime >= w.endTime || w.capacity <= 0);
    if (invalidWindow) errors.timeWindows = "Every time window needs an end time after its start time and a capacity of at least 1.";
  }

  return errors;
}

/** True when two windows would double-book the same court — same court, at least one shared
 *  weekday, and overlapping clock times. Informational only: the booking engine itself already
 *  allows a court's capacity to be shared across batches (see 0089_membership_batches_unlimited_
 *  slots.sql), so this doesn't block saving — it's surfaced as a heads-up, not an error. */
export function windowsOverlap(a: PlanTimeWindow, b: PlanTimeWindow): boolean {
  if (a.courtId !== b.courtId) return false;
  if (!a.daysOfWeek.some((d) => b.daysOfWeek.includes(d))) return false;
  return a.startTime < b.endTime && b.startTime < a.endTime;
}

/** The first *other* window this one overlaps with, if any. */
export function findOverlap(windows: PlanTimeWindow[], target: PlanTimeWindow): PlanTimeWindow | undefined {
  return windows.find((w) => w.id !== target.id && windowsOverlap(w, target));
}

export function validateStep(step: PlanWizardStep, draft: PlanWizardDraft): string | null {
  const errors = fieldErrors(step, draft);
  return Object.values(errors).find((e): e is string => Boolean(e)) ?? null;
}

/** The furthest step reachable — a step only opens once everything before it is valid. Step 3
 *  (Review & Create) has nothing of its own to require, so it's reachable as soon as 1-2 are
 *  filled in. */
export function furthestReachableStep(draft: PlanWizardDraft): PlanWizardStep {
  for (const { step } of PLAN_WIZARD_STEPS) {
    if (step <= 2 && validateStep(step, draft) !== null) return step;
  }
  return 3;
}

export function isStepComplete(step: PlanWizardStep, draft: PlanWizardDraft, current: PlanWizardStep): boolean {
  if (step >= current) return false;
  return step > 2 || validateStep(step, draft) === null;
}

/** The feature list actually saved: the ones typed in Benefits & Rules, trimmed and de-blanked. */
export function composeFeatures(draft: Pick<PlanWizardDraft, "features">): string[] {
  return draft.features.map((f) => f.trim()).filter(Boolean);
}

/**
 * "Create similar": the draft a new plan starts from when it is copied from `plan`. Everything is carried over except what makes it a
 * different plan — the owner changes the name, price, days, hours or court. The court part the app added to the name is taken off, so the
 * owner edits the plain name, and the source plan's active time slots come with it as editable windows.
 */
export function draftFromPlan(
  plan: {
    name: string;
    description: string | null;
    category: string | null;
    planType: "TIME_BASED" | "RECURRING";
    priceInr: number;
    durationDays: number;
    joiningFeeInr: number | null;
    securityDepositInr: number | null;
    badgeText: string | null;
    features: string[];
  },
  slots: { courtId: string; daysOfWeek: number[]; startTime: string; endTime: string; capacity: number }[],
  courtName: (courtId: string) => string | undefined,
  newId: () => string,
): Partial<PlanWizardDraft> {
  const clock = (t: string) => (t.length >= 5 ? t.slice(0, 5) : t);
  const courtIds: string[] = [];
  for (const s of slots) if (!courtIds.includes(s.courtId)) courtIds.push(s.courtId);
  const suffix = ` - ${courtIds.map((id) => (courtName(id) ?? "").trim()).filter(Boolean).join(", ")}`;
  const name = suffix.length > 3 && plan.name.endsWith(suffix) ? plan.name.slice(0, -suffix.length) : plan.name;
  const days = [...new Set(slots.flatMap((s) => s.daysOfWeek))].sort((a, b) => a - b);
  const badge = plan.badgeText?.trim() ?? "";
  return {
    name,
    description: plan.description ?? "",
    planType: plan.planType,
    category: plan.category && PLAN_CATEGORIES.includes(plan.category) ? plan.category : PLAN_CATEGORIES[0]!,
    priceInr: plan.priceInr,
    durationDays: plan.durationDays,
    joiningFeeInr: plan.joiningFeeInr ?? 0,
    securityDepositInr: plan.securityDepositInr ?? 0,
    showBadge: badge.length > 0,
    badgeText: badge.length > 0 ? badge : "Popular",
    features: [...plan.features],
    courtIds,
    ...(days.length > 0 ? { playingDays: days } : {}),
    timeWindows: slots.map((s) => ({
      id: newId(),
      courtId: s.courtId,
      daysOfWeek: [...s.daysOfWeek].sort((a, b) => a - b),
      startTime: clock(s.startTime),
      endTime: clock(s.endTime),
      capacity: s.capacity,
    })),
  };
}

const SUMMARY_DAY_NAMES = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];

/** "Mon–Sat" for a run of three or more days in a row, otherwise the names ("Sat, Sun" stays as two names). */
export function formatDayRuns(days: readonly number[]): string {
  const sorted = [...new Set(days)].sort((a, b) => a - b);
  const runs: number[][] = [];
  for (const d of sorted) {
    const last = runs[runs.length - 1];
    if (last && d === last[last.length - 1]! + 1) last.push(d);
    else runs.push([d]);
  }
  return runs.map((r) => (r.length >= 3 ? `${SUMMARY_DAY_NAMES[r[0]!]}–${SUMMARY_DAY_NAMES[r[r.length - 1]!]}` : r.map((d) => SUMMARY_DAY_NAMES[d]).join(", "))).join(", ");
}

/**
 * The Final Summary's Playing Schedule, one line per DISTINCT schedule: slots with the same days and hours (the same hour on three courts) are one
 * line, not three identical ones. The courts are named only when a line does not apply to every selected court.
 */
export function planScheduleSummary(
  windows: readonly PlanTimeWindow[],
  selectedCourtIds: readonly string[],
  courtName: (courtId: string) => string,
  fmtTime: (hhmm: string) => string,
): string[] {
  const groups = new Map<string, { days: number[]; start: string; end: string; courtIds: string[] }>();
  for (const w of windows) {
    const days = [...w.daysOfWeek].sort((a, b) => a - b);
    const key = `${days.join(",")}|${w.startTime}|${w.endTime}`;
    const g = groups.get(key) ?? { days, start: w.startTime, end: w.endTime, courtIds: [] };
    if (!g.courtIds.includes(w.courtId)) g.courtIds.push(w.courtId);
    groups.set(key, g);
  }
  return [...groups.values()].map((g) => {
    const base = `${formatDayRuns(g.days)} · ${fmtTime(g.start)} – ${fmtTime(g.end)}`;
    const everyCourt = selectedCourtIds.length > 0 && selectedCourtIds.every((id) => g.courtIds.includes(id));
    return everyCourt ? base : `${base} (${g.courtIds.map(courtName).join(", ")})`;
  });
}
