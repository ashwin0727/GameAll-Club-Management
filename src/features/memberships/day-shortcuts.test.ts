import { describe, expect, it } from "vitest";
import { clockMinutes, dayShortcutsFor, followingSlot, shortcutMatches } from "@/features/memberships/day-shortcuts";

describe("dayShortcutsFor", () => {
  it("offers the common weeks when no day count is required", () => {
    expect(dayShortcutsFor().map((s) => s.label)).toEqual(["Mon–Fri", "Weekends", "Every day", "Mon · Wed · Fri"]);
  });

  it("offers only sets of the required size, so a click never makes an invalid selection", () => {
    expect(dayShortcutsFor(3).every((s) => s.days.length === 3)).toBe(true);
    expect(dayShortcutsFor(5).map((s) => s.label)).toEqual(["Mon–Fri"]);
    expect(dayShortcutsFor(7).map((s) => s.label)).toEqual(["Every day"]);
    expect(dayShortcutsFor(1)).toEqual([]);
  });

  it("matches a selection regardless of order", () => {
    const weekdays = dayShortcutsFor()[0]!;
    expect(shortcutMatches(weekdays, [5, 4, 3, 2, 1])).toBe(true);
    expect(shortcutMatches(weekdays, [1, 2, 3, 4])).toBe(false);
  });
});

describe("followingSlot", () => {
  it("is the next slot of the same length", () => {
    expect(followingSlot("16:00", "17:00")).toEqual({ start: "17:00", end: "18:00" });
    expect(followingSlot("06:30", "08:00")).toEqual({ start: "08:00", end: "09:30" });
    expect(followingSlot("16:00:00", "17:00:00")).toEqual({ start: "17:00", end: "18:00" });
  });

  it("keeps the same times when the copy would run past midnight, or the input is not a slot", () => {
    expect(followingSlot("22:30", "23:30")).toEqual({ start: "22:30", end: "23:30" });
    expect(followingSlot("17:00", "16:00")).toEqual({ start: "17:00", end: "16:00" });
    expect(followingSlot("x", "y")).toEqual({ start: "x", end: "y" });
  });

  it("reads clock times", () => {
    expect(clockMinutes("07:05")).toBe(425);
    expect(clockMinutes("24:00")).toBeNull();
  });
});
