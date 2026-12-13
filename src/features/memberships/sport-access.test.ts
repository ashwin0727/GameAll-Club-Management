import { describe, expect, it } from "vitest";
import { accessDayPreset, accessFromWindows, applySportAccess, defaultSportAccess, deriveFromAccess, slotPeriod, sportAccessProblem } from "./sport-access";
import type { PlanWizardDraft, SportAccess } from "./create-plan-wizard";

const badminton: SportAccess = { courtIds: ["c1", "c2"], days: [1, 2, 3, 4, 5, 6], slots: [{ id: "s1", startTime: "06:00", endTime: "10:00" }, { id: "s2", startTime: "18:00", endTime: "22:00" }] };
const pickle: SportAccess = { courtIds: ["p1"], days: [0, 6], slots: [{ id: "s3", startTime: "09:00", endTime: "10:00" }] };

describe("deriveFromAccess", () => {
  it("makes one window per slot per court, on the sport's days", () => {
    const d = deriveFromAccess({ b: badminton }, ["b"]);
    expect(d.courtIds).toEqual(["c1", "c2"]);
    expect(d.timeWindows).toHaveLength(4);
    expect(d.timeWindows[0]).toMatchObject({ courtId: "c1", startTime: "06:00", endTime: "10:00", daysOfWeek: [1, 2, 3, 4, 5, 6] });
    expect(new Set(d.timeWindows.map((w) => w.id)).size).toBe(4);
  });
  it("joins several sports, each with its own days, and ignores a sport that is not in the plan", () => {
    const d = deriveFromAccess({ b: badminton, p: pickle }, ["b", "p"]);
    expect(d.courtIds).toEqual(["c1", "c2", "p1"]);
    expect(d.playingDays).toEqual([0, 1, 2, 3, 4, 5, 6]);
    expect(d.timeWindows.filter((w) => w.courtId === "p1")[0]!.daysOfWeek).toEqual([0, 6]);
    expect(deriveFromAccess({ b: badminton, p: pickle }, ["p"]).courtIds).toEqual(["p1"]);
  });
  it("applySportAccess stores the access and refreshes the plan-wide lists", () => {
    const draft = { courtIds: [], playingDays: [], timeWindows: [] } as unknown as PlanWizardDraft;
    const next = applySportAccess(draft, { b: badminton }, ["b"]);
    expect(next.includedSportIds).toEqual(["b"]);
    expect(next.timeWindows).toHaveLength(4);
  });
});

describe("accessFromWindows (Create similar)", () => {
  it("groups windows by sport into courts, days and distinct slots", () => {
    let n = 0;
    const win = (id: string, courtId: string, days: number[], s: string, e: string) => ({ id, courtId, daysOfWeek: days, startTime: s, endTime: e, capacity: 999 });
    const { access, included } = accessFromWindows(
      [win("1", "c1", [1, 2], "06:00", "10:00"), win("2", "c2", [1, 2], "06:00", "10:00"), win("3", "p1", [6], "09:00", "10:00")],
      (c) => (c.startsWith("c") ? "b" : "p"),
      () => `n${++n}`,
    );
    expect(included).toEqual(["b", "p"]);
    expect(access.b!.courtIds).toEqual(["c1", "c2"]);
    expect(access.b!.slots).toHaveLength(1);
    expect(access.p!.days).toEqual([6]);
  });
});

describe("helpers", () => {
  it("recognises the day presets", () => {
    expect(accessDayPreset([1, 2, 3, 4, 5])).toBe("mon-fri");
    expect(accessDayPreset([6, 5, 4, 3, 2, 1])).toBe("mon-sat");
    expect(accessDayPreset([0, 1, 2, 3, 4, 5, 6])).toBe("all");
    expect(accessDayPreset([1, 3])).toBe("custom");
  });
  it("names a slot from its start time", () => {
    expect(slotPeriod("06:00").label).toBe("Morning");
    expect(slotPeriod("13:00").label).toBe("Afternoon");
    expect(slotPeriod("18:00")).toEqual({ label: "Evening", night: true });
    expect(slotPeriod("21:30").label).toBe("Night");
  });
  it("says what is missing on a sport that is in the plan", () => {
    const name = (id: string) => (id === "b" ? "Badminton" : "Pickleball");
    expect(sportAccessProblem({ b: badminton }, ["b"], name)).toBeNull();
    expect(sportAccessProblem({ b: { ...badminton, courtIds: [] } }, ["b"], name)).toBe("Select at least one Badminton court.");
    expect(sportAccessProblem({ b: { ...badminton, days: [] } }, ["b"], name)).toMatch(/playing day for Badminton/);
    expect(sportAccessProblem({ b: { ...badminton, slots: [] } }, ["b"], name)).toMatch(/time slot for Badminton/);
    expect(sportAccessProblem({}, ["p"], name)).toBe("Select at least one Pickleball court.");
  });
  it("starts a new sport with Mon–Sat and one hour-long slot", () => {
    const a = defaultSportAccess(() => "x");
    expect(a.days).toEqual([1, 2, 3, 4, 5, 6]);
    expect(a.slots).toEqual([{ id: "x", startTime: "07:00", endTime: "08:00" }]);
    expect(a.courtIds).toEqual([]);
  });
});
