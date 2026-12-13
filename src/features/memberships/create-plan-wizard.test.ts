import { describe, expect, it } from "vitest";
import {
  composeFeatures,
  draftFromPlan,
  formatDayRuns,
  planScheduleSummary,
  fieldErrors,
  findOverlap,
  furthestReachableStep,
  isStepComplete,
  PLAN_WIZARD_STEPS,
  validateStep,
  windowsOverlap,
  type PlanTimeWindow,
  type PlanWizardDraft,
} from "@/features/memberships/create-plan-wizard";

function draft(overrides: Partial<PlanWizardDraft> = {}): PlanWizardDraft {
  return {
    name: "Monthly Membership",
    description: "",
    planType: "TIME_BASED",
    category: "Regular Membership",
    priceInr: 2500,
    durationDays: 30,
    joiningFeeInr: 0,
    securityDepositInr: 0,
    showBadge: true,
    badgeText: "Popular",
    courtIds: ["court-1"],
    playingDays: [1, 2, 3, 4, 5],
    timeWindows: [{ id: "w1", courtId: "court-1", daysOfWeek: [1, 2, 3, 4, 5], startTime: "06:00", endTime: "07:00", capacity: 4 }],
    sportAccess: {},
    includedSportIds: [],
    allowAdvanceBooking: true,
    limitConsecutiveSlots: false,
    features: [],
    isActive: true,
    ...overrides,
  };
}

function window(overrides: Partial<PlanTimeWindow> = {}): PlanTimeWindow {
  return { id: "w1", courtId: "court-1", daysOfWeek: [1, 2, 3, 4, 5], startTime: "06:00", endTime: "07:00", capacity: 4, ...overrides };
}

describe("PLAN_WIZARD_STEPS", () => {
  it("is the four steps from the design, in order", () => {
    expect(PLAN_WIZARD_STEPS.map((s) => s.title)).toEqual(["Plan Details", "Court Access", "Review & Create"]);
  });
});

describe("fieldErrors / validateStep", () => {
  it("requires a plan name", () => {
    expect(validateStep(1, draft())).toBeNull();
    expect(fieldErrors(1, draft({ name: "" })).name).toMatch(/plan name is required/i);
    expect(fieldErrors(1, draft({ name: "  " })).name).toMatch(/plan name is required/i);
  });

  it("caps the description at 200 characters", () => {
    expect(fieldErrors(1, draft({ description: "x".repeat(200) })).description).toBeUndefined();
    expect(fieldErrors(1, draft({ description: "x".repeat(201) })).description).toBeDefined();
  });

  it("requires a price greater than 0 and a positive whole-day duration", () => {
    expect(validateStep(1, draft())).toBeNull();
    expect(fieldErrors(1, draft({ priceInr: -1 })).priceInr).toBeDefined();
    expect(fieldErrors(1, draft({ priceInr: 0 })).priceInr).toMatch(/price must be greater than 0/i);
    expect(fieldErrors(1, draft({ durationDays: 0 })).durationDays).toBeDefined();
    expect(fieldErrors(1, draft({ durationDays: 30.5 })).durationDays).toBeDefined();
  });

  it("rejects a negative joining fee or security deposit, but allows 0 or empty", () => {
    expect(fieldErrors(1, draft({ joiningFeeInr: -1 })).joiningFeeInr).toBeDefined();
    expect(fieldErrors(1, draft({ joiningFeeInr: 0 })).joiningFeeInr).toBeUndefined();
    expect(fieldErrors(1, draft({ joiningFeeInr: 500 })).joiningFeeInr).toBeUndefined();
    expect(fieldErrors(1, draft({ securityDepositInr: -1 })).securityDepositInr).toBeDefined();
    expect(fieldErrors(1, draft({ securityDepositInr: 0 })).securityDepositInr).toBeUndefined();
  });

  it("requires at least one court, one playing day and one time window", () => {
    expect(validateStep(2, draft())).toBeNull();
    expect(fieldErrors(2, draft({ courtIds: [] })).courtIds).toMatch(/select at least one court/i);
    expect(fieldErrors(2, draft({ playingDays: [] })).playingDays).toMatch(/select at least one playing day/i);
    expect(fieldErrors(2, draft({ timeWindows: [] })).timeWindows).toMatch(/add at least one time window/i);
  });

  it("rejects a time window whose end isn't after its start, or with no capacity", () => {
    expect(fieldErrors(2, draft({ timeWindows: [window({ startTime: "08:00", endTime: "07:00" })] })).timeWindows).toBeDefined();
    expect(fieldErrors(2, draft({ timeWindows: [window({ startTime: "07:00", endTime: "07:00" })] })).timeWindows).toBeDefined();
    expect(fieldErrors(2, draft({ timeWindows: [window({ capacity: 0 })] })).timeWindows).toBeDefined();
  });

  it("never blocks Review & Create", () => {
    expect(validateStep(3, draft())).toBeNull();
  });
});

describe("furthestReachableStep / isStepComplete", () => {
  it("stops at the first of steps 1-2 that isn't finished", () => {
    expect(furthestReachableStep(draft({ name: "" }))).toBe(1);
    expect(furthestReachableStep(draft({ durationDays: 0 }))).toBe(1);
    expect(furthestReachableStep(draft({ courtIds: [] }))).toBe(2);
  });

  it("reaches the end once name/price/duration/court-access are all valid", () => {
    expect(furthestReachableStep(draft())).toBe(3);
  });

  it("only marks a step complete once it's behind you and valid", () => {
    expect(isStepComplete(1, draft(), 3)).toBe(true);
    expect(isStepComplete(2, draft(), 3)).toBe(true);
    expect(isStepComplete(3, draft(), 3)).toBe(false); // not behind current
    expect(isStepComplete(1, draft({ name: "" }), 3)).toBe(false);
    expect(isStepComplete(2, draft({ courtIds: [] }), 3)).toBe(false);
  });
});

describe("windowsOverlap / findOverlap", () => {
  it("flags two windows on the same court sharing a day and overlapping clock times", () => {
    const a = window({ startTime: "06:00", endTime: "08:00" });
    const b = window({ id: "w2", startTime: "07:00", endTime: "09:00" });
    expect(windowsOverlap(a, b)).toBe(true);
  });

  it("doesn't flag different courts, disjoint days, or back-to-back (non-overlapping) times", () => {
    const base = window();
    expect(windowsOverlap(base, window({ id: "w2", courtId: "court-2" }))).toBe(false);
    expect(windowsOverlap(base, window({ id: "w2", daysOfWeek: [6, 0] }))).toBe(false);
    expect(windowsOverlap(base, window({ id: "w2", startTime: "07:00", endTime: "08:00" }))).toBe(false);
  });

  it("finds the first other window a given one overlaps, ignoring itself", () => {
    const a = window({ id: "w1" });
    const b = window({ id: "w2", startTime: "06:30", endTime: "07:30" });
    expect(findOverlap([a, b], a)?.id).toBe("w2");
    expect(findOverlap([a], a)).toBeUndefined();
  });
});

describe("composeFeatures", () => {
  it("trims and drops blank entries from the typed feature list", () => {
    expect(composeFeatures(draft({ features: [" Priority booking ", "", "  "] }))).toEqual(["Priority booking"]);
  });

  it("returns an empty list when no features were typed", () => {
    expect(composeFeatures(draft({ features: [] }))).toEqual([]);
  });
});

describe("draftFromPlan (Create similar)", () => {
  const plan = {
    name: "Monthly Membership - Court 1",
    description: "Regular play",
    category: "Premium Membership",
    planType: "TIME_BASED" as const,
    priceInr: 2500,
    durationDays: 30,
    joiningFeeInr: 500,
    securityDepositInr: null,
    badgeText: "Best Deal",
    features: ["Free towel"],
  };
  const slots = [{ courtId: "c1", daysOfWeek: [5, 1, 3], startTime: "07:00:00", endTime: "08:00:00", capacity: 999 }];
  let n = 0;
  const copy = () => draftFromPlan(plan, slots, (id) => (id === "c1" ? "Court 1" : undefined), () => `w${++n}`);

  it("carries the plan over, with the court part taken off the name", () => {
    const d = copy();
    expect(d.name).toBe("Monthly Membership");
    expect(d).toMatchObject({ priceInr: 2500, durationDays: 30, joiningFeeInr: 500, securityDepositInr: 0, category: "Premium Membership", showBadge: true, badgeText: "Best Deal" });
    expect(d.features).toEqual(["Free towel"]);
  });

  it("brings the plan's courts, days and time slots as editable windows", () => {
    const d = copy();
    expect(d.courtIds).toEqual(["c1"]);
    expect(d.playingDays).toEqual([1, 3, 5]);
    expect(d.timeWindows).toHaveLength(1);
    expect(d.timeWindows![0]).toMatchObject({ courtId: "c1", daysOfWeek: [1, 3, 5], startTime: "07:00", endTime: "08:00", capacity: 999 });
  });

  it("leaves a name that has no court part alone, and falls back for an unknown category or no badge", () => {
    const d = draftFromPlan({ ...plan, name: "Weekend Plan", category: "Something Else", badgeText: null }, [], () => undefined, () => "x");
    expect(d.name).toBe("Weekend Plan");
    expect(d.category).toBe("Regular Membership");
    expect(d.showBadge).toBe(false);
    expect(d.timeWindows).toEqual([]);
    expect(d.playingDays).toBeUndefined(); // no slots → the wizard's own Mon–Fri default stays
  });
});

describe("planScheduleSummary (Final Summary)", () => {
  const w = (id: string, courtId: string, startTime = "07:00", endTime = "08:00", daysOfWeek = [1, 2, 3, 4, 5, 6]): PlanTimeWindow => ({ id, courtId, daysOfWeek, startTime, endTime, capacity: 999 });
  const name = (id: string) => `Court ${id}`;
  const fmt = (t: string) => t;

  it("shows the same hours on every court once, not once per court", () => {
    const lines = planScheduleSummary([w("a", "1"), w("b", "2"), w("c", "3")], ["1", "2", "3"], name, fmt);
    expect(lines).toEqual(["Mon–Sat · 07:00 – 08:00"]);
  });

  it("names the courts only when a line does not cover all of them", () => {
    const lines = planScheduleSummary([w("a", "1"), w("b", "2"), w("c", "2", "18:00", "19:00")], ["1", "2"], name, fmt);
    expect(lines).toEqual(["Mon–Sat · 07:00 – 08:00", "Mon–Sat · 18:00 – 19:00 (Court 2)"]);
  });

  it("keeps different days as different lines", () => {
    const lines = planScheduleSummary([w("a", "1"), w("b", "1", "07:00", "08:00", [0, 6])], ["1"], name, fmt);
    expect(lines).toEqual(["Mon–Sat · 07:00 – 08:00", "Sun, Sat · 07:00 – 08:00"]);
  });

  it("writes runs of days as a range, and none when there are no slots", () => {
    expect(formatDayRuns([1, 2, 3])).toBe("Mon–Wed");
    expect(formatDayRuns([1, 3, 5])).toBe("Mon, Wed, Fri");
    expect(planScheduleSummary([], ["1"], name, fmt)).toEqual([]);
  });
});
