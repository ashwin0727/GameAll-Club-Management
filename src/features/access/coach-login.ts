/**
 * A "coach login" is a signed-in staff member whose role carries COACHING_OWN_ONLY. They are given a small app: Coaching (only
 * Program and Students) and Profile. This is the one list of URLs they may open; the menu and the route guard both read it,
 * so the two can never disagree. The database scopes the data itself (migration 0215): a coach only ever receives their own
 * programs and the students in their batches, and never any payment figures.
 */
const COACH_LOGIN_PREFIXES = ["/coaching/programs", "/coaching/students", "/coaching/enrollments", "/profile"];

/** Profile pages that belong to the facility, not to a coach. */
const COACH_LOGIN_BLOCKED = ["/profile/facility", "/profile/payments"];

/** Pages that create or change a program or a student: a coach only views. */
const COACH_LOGIN_WRITE = /\/(new|add|edit|record|bulk-success)(\/|$)/;

function under(path: string, prefix: string): boolean {
  return path === prefix || path.startsWith(prefix + "/");
}

export function coachLoginMayOpen(path: string): boolean {
  if (COACH_LOGIN_BLOCKED.some((p) => under(path, p))) return false;
  if (COACH_LOGIN_WRITE.test(path)) return false;
  return COACH_LOGIN_PREFIXES.some((p) => under(path, p));
}

/** Where a coach login lands instead of the Home / Coaching overview pages they don't have. */
export const COACH_LOGIN_HOME = "/coaching/programs";
