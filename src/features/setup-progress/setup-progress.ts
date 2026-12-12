/** How far a club has got with Memberships and Coaching. A count is null when the person may not see that module. */
export interface SetupProgress {
  plans: number | null;
  members: number | null;
  programs: number | null;
  coaches: number | null;
  students: number | null;
}

export type SetupPrompt = "no-plan" | "no-members" | "no-program" | "no-coach" | "no-students";

/** Parses what get_setup_progress returns; anything unexpected reads as "nothing to say". */
export function parseSetupProgress(data: unknown): SetupProgress {
  const d = (data && typeof data === "object" ? data : {}) as Record<string, unknown>;
  const n = (v: unknown) => (typeof v === "number" && Number.isFinite(v) ? v : null);
  return { plans: n(d.plans), members: n(d.members), programs: n(d.programs), coaches: n(d.coaches), students: n(d.students) };
}

/**
 * Every "get started" popup that applies, Memberships first. Each module is judged on its own, so a club with neither a plan nor a program
 * gets both (shown as slides). Membership: no plan, else no members. Coaching: no program, else no coach, else no students (students need
 * a coach first). A module the person cannot see (null) is never mentioned.
 */
export function chooseSetupPrompts(p: SetupProgress): SetupPrompt[] {
  const out: SetupPrompt[] = [];
  if (p.plans !== null) {
    if (p.plans === 0) out.push("no-plan");
    else if (p.members === 0) out.push("no-members");
  }
  if (p.programs !== null) {
    if (p.programs === 0) out.push("no-program");
    else if (p.coaches === 0) out.push("no-coach");
    else if (p.students === 0) out.push("no-students");
  }
  return out;
}
