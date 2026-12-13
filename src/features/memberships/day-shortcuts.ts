// One-tap day sets and the "duplicate this slot" time maths, shared by the plan wizard and the coaching program wizard — the same rules as the
// Venue phone app (mobile/lib/core/utils/day_presets.dart and slot_times.dart). Days are 0 = Sunday … 6 = Saturday.

export interface DayShortcut {
  label: string;
  days: number[];
}

const ALL_SHORTCUTS: DayShortcut[] = [
  { label: "Mon–Fri", days: [1, 2, 3, 4, 5] },
  { label: "Weekends", days: [6, 0] },
  { label: "Every day", days: [0, 1, 2, 3, 4, 5, 6] },
  { label: "Mon · Wed · Fri", days: [1, 3, 5] },
  { label: "Tue · Thu", days: [2, 4] },
  { label: "Tue · Thu · Sat", days: [2, 4, 6] },
  { label: "Mon · Wed", days: [1, 3] },
];

/**
 * The shortcuts worth offering. With `exactly` set (a coaching program takes exactly that many days a week) only the sets of that size are
 * offered, so one click can never produce a selection the form then rejects.
 */
export function dayShortcutsFor(exactly?: number | null): DayShortcut[] {
  if (exactly == null) return ALL_SHORTCUTS.slice(0, 4);
  return ALL_SHORTCUTS.filter((s) => s.days.length === exactly);
}

/** Whether `selected` is exactly this shortcut's days (order does not matter). */
export function shortcutMatches(shortcut: DayShortcut, selected: readonly number[]): boolean {
  const a = new Set(shortcut.days);
  const b = new Set(selected);
  if (a.size !== b.size) return false;
  for (const d of a) if (!b.has(d)) return false;
  return true;
}

/** Minutes since midnight of "HH:MM" (a trailing ":SS" is ignored); null when it is not a clock time. */
export function clockMinutes(hhmm: string): number | null {
  const m = /^(\d{1,2}):(\d{2})/.exec(hhmm);
  if (!m) return null;
  const h = Number(m[1]);
  const min = Number(m[2]);
  if (h > 23 || min > 59) return null;
  return h * 60 + min;
}

function clockText(minutes: number): string {
  return `${String(Math.floor(minutes / 60)).padStart(2, "0")}:${String(minutes % 60).padStart(2, "0")}`;
}

/**
 * The slot of the same length that starts when `start`–`end` ends. When it would run past midnight (or the input is not a valid slot) the same
 * times come back, so the copy is still a valid slot the owner can adjust.
 */
export function followingSlot(start: string, end: string): { start: string; end: string } {
  const s = clockMinutes(start);
  const e = clockMinutes(end);
  if (s == null || e == null || e <= s) return { start, end };
  const nextEnd = e + (e - s);
  if (nextEnd > 23 * 60 + 59) return { start, end };
  return { start: clockText(e), end: clockText(nextEnd) };
}

/** The end time for a slot that has just been given this start: one hour later (membership slots are mostly an hour), capped at 23:59. */
export function oneHourAfter(start: string): string {
  const s = clockMinutes(start);
  if (s == null) return start;
  return clockText(Math.min(s + 60, 23 * 60 + 59));
}
