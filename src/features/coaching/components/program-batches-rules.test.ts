import { describe, expect, it } from "vitest";
import { findBatchConflict } from "@/features/coaching/components/use-program-wizard-form";
import { programLifecycleAction } from "@/features/coaching/components/program-lifecycle";
import { batchTimingLabel, fmtClock } from "@/features/coaching/components/shared";

const evening = { name: "Evening", daysOfWeek: [1, 3, 5], startTime: "16:00", endTime: "17:00", courtId: "c1" };

describe("findBatchConflict (batches of one program)", () => {
  it("allows the same days and time on a different court (two courts, two batches side by side)", () => {
    expect(findBatchConflict([evening], { name: "Court 2", daysOfWeek: [1, 3, 5], startTime: "16:00", endTime: "17:00", courtId: "c2" })).toBeNull();
  });

  it("allows different days at the same time and court", () => {
    expect(findBatchConflict([evening], { name: "Weekend", daysOfWeek: [6, 0], startTime: "16:00", endTime: "17:00", courtId: "c1" })).toBeNull();
  });

  it("allows the same court and days at a non-overlapping time, back-to-back included", () => {
    expect(findBatchConflict([evening], { name: "Morning", daysOfWeek: [1, 3, 5], startTime: "06:00", endTime: "07:00", courtId: "c1" })).toBeNull();
    expect(findBatchConflict([evening], { name: "Late", daysOfWeek: [1], startTime: "17:00", endTime: "18:00", courtId: "c1" })).toBeNull();
  });

  it("rejects the same court on a shared day at an overlapping time, naming the day and time", () => {
    const msg = findBatchConflict([evening], { name: "Clash", daysOfWeek: [3, 4], startTime: "16:30", endTime: "17:30", courtId: "c1" });
    expect(msg).toContain("Wed");
    expect(msg).toContain("16:00–17:00");
    expect(msg).toContain("this court");
  });

  it("says nothing about the time until a court is chosen", () => {
    expect(findBatchConflict([evening], { name: "No court yet", daysOfWeek: [1], startTime: "16:00", endTime: "17:00" })).toBeNull();
  });

  it("rejects a repeated batch name", () => {
    expect(findBatchConflict([evening], { name: " evening ", daysOfWeek: [6], startTime: "08:00", endTime: "09:00", courtId: "c2" })).toContain("already exists");
  });
});

describe("programLifecycleAction", () => {
  const today = "2026-11-28";
  it("offers Start before a program has begun and End while it runs", () => {
    expect(programLifecycleAction({ status: "DRAFT", startDate: null }, today)).toBe("start");
    expect(programLifecycleAction({ status: "ACTIVE", startDate: "2026-12-05" }, today)).toBe("start");
    expect(programLifecycleAction({ status: "ACTIVE", startDate: "2026-11-28" }, today)).toBe("end");
    expect(programLifecycleAction({ status: "ACTIVE", startDate: "2026-10-01" }, today)).toBe("end");
    expect(programLifecycleAction({ status: "ACTIVE", startDate: null }, today)).toBe("end");
  });

  it("offers nothing once a program has ended", () => {
    expect(programLifecycleAction({ status: "COMPLETED", startDate: "2026-01-01" }, today)).toBeNull();
    expect(programLifecycleAction({ status: "ARCHIVED", startDate: null }, today)).toBeNull();
  });
});

describe("batch timing label", () => {
  it("formats clock times and orders the days", () => {
    expect(fmtClock("16:00:00")).toBe("4:00 PM");
    expect(fmtClock("00:30")).toBe("12:30 AM");
    expect(fmtClock("12:00")).toBe("12:00 PM");
    expect(batchTimingLabel([5, 1, 3], "16:00:00", "17:30:00")).toBe("Mon, Wed, Fri · 4:00 PM – 5:30 PM");
  });
});
