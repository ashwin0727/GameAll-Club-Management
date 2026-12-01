/**
 * A coaching END DATE belongs to the student, not the program: a program takes its first ten students and ten more later. A student's
 * end date is the day their Nth session falls on, counting the batch's days from the day they start, where N is the number of sessions
 * every student gets (12 sessions = 4 weeks x 3 days). It mirrors _coaching_student_end_date in migration 0217, so the screen and the
 * database agree.
 */

interface ProgramLike {
  sessionCount?: number | null;
  sessionsPerWeek?: number | null;
  startDate?: string | null;
  endDate?: string | null;
}

/** How many sessions each student gets: the program's sessions-per-student, or (older programs) sessions a week x weeks. */
export function sessionsPerStudent(p: ProgramLike): number | null {
  if (p.sessionCount && p.sessionCount > 0) return p.sessionCount;
  if (p.sessionsPerWeek && p.startDate && p.endDate) {
    const weeks = Math.max(1, Math.round((new Date(p.endDate).getTime() - new Date(p.startDate).getTime()) / (7 * 86_400_000)));
    return p.sessionsPerWeek * weeks;
  }
  return null;
}

/** The program's length in weeks, for display ("4 Weeks"). */
export function programWeeks(p: ProgramLike): number | null {
  const n = sessionsPerStudent(p);
  if (n && p.sessionsPerWeek && p.sessionsPerWeek > 0) return Math.max(1, Math.ceil(n / p.sessionsPerWeek));
  return null;
}

function toIso(d: Date): string {
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
}

function parseIso(iso: string): Date {
  const [y, m, d] = iso.split("-").map(Number);
  return new Date(y!, (m ?? 1) - 1, d ?? 1);
}

/** The date of the nth session counting the given weekdays (0 = Sunday) from `fromIso` inclusive; null when there is nothing to count. */
export function nthSessionDate(daysOfWeek: number[], fromIso: string, n: number): string | null {
  if (!fromIso || n <= 0 || daysOfWeek.length === 0) return null;
  const days = new Set(daysOfWeek);
  const day = parseIso(fromIso);
  let count = 0;
  for (let i = 0; i <= 1500; i++) {
    if (days.has(day.getDay())) {
      count += 1;
      if (count >= n) return toIso(day);
    }
    day.setDate(day.getDate() + 1);
  }
  return null;
}

/** A student who starts on `startIso` in a batch on `daysOfWeek` gets `sessions` sessions: this is their last day. */
export function studentEndDate(daysOfWeek: number[], startIso: string, sessions: number | null): string | null {
  return sessions ? nthSessionDate(daysOfWeek, startIso, sessions) : null;
}

/** A missed (or skipped) session adds one more, on the batch's next day after the current end date. */
export function extendedEndDate(daysOfWeek: number[], currentEndIso: string, extra = 1): string | null {
  const next = parseIso(currentEndIso);
  next.setDate(next.getDate() + 1);
  return nthSessionDate(daysOfWeek, toIso(next), extra);
}
