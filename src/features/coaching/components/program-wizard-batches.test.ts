import { describe, expect, it } from "vitest";
import { act, renderHook } from "@testing-library/react";
import { batchDraftError, daysPerWeekError, emptyBatchDraft, isBatchComplete, useProgramWizardForm } from "@/features/coaching/components/use-program-wizard-form";

const filled = (over = {}) => ({ ...emptyBatchDraft(), name: "Morning", daysOfWeek: [1, 2, 3], startTime: "06:00", endTime: "07:00", courtId: "c1", ...over });

describe("Batches step rules", () => {
  it("a batch needs a name, a day, a court and an end after the start", () => {
    expect(isBatchComplete(emptyBatchDraft())).toBe(false);
    expect(isBatchComplete(filled())).toBe(true);
    expect(isBatchComplete(filled({ name: " " }))).toBe(false);
    expect(isBatchComplete(filled({ daysOfWeek: [] }))).toBe(false);
    expect(isBatchComplete(filled({ courtId: "" }))).toBe(false);
    expect(isBatchComplete(filled({ endTime: "06:00" }))).toBe(false);
    // the coach is optional
    expect(isBatchComplete(filled({ coachId: "" }))).toBe(true);
  });

  it("flags a later batch that shares a day at an overlapping time, but not different days or times", () => {
    const first = filled();
    expect(batchDraftError([first, filled({ name: "B", daysOfWeek: [3], startTime: "06:30", endTime: "07:30" })], 1)).toContain("Wed");
    expect(batchDraftError([first, filled({ name: "B", daysOfWeek: [4, 5] })], 1)).toBeNull();
    expect(batchDraftError([first, filled({ name: "B", startTime: "07:00", endTime: "08:00" })], 1)).toBeNull();
    expect(batchDraftError([first, filled({ name: "B", startTime: "08:00", endTime: "07:00" })], 1)).toContain("end time");
  });
});

describe("Coaching Days Per Week must match Sessions Per Week", () => {
  it("accepts exactly N days for N sessions a week, and rejects fewer or more", () => {
    expect(daysPerWeekError([1, 2, 3], 3)).toBeNull();
    expect(daysPerWeekError([1, 2], 3)).toContain("exactly 3 days");
    expect(daysPerWeekError([1, 2, 3, 4], 3)).toContain("You have selected 4");
    expect(daysPerWeekError([1], 1)).toBeNull();
    expect(daysPerWeekError([1, 2], 1)).toContain("exactly 1 day ");
    expect(daysPerWeekError([1, 2], null)).toBeNull(); // nothing to compare with
  });

  it("the batch check reports it before anything else", () => {
    const b = filled({ daysOfWeek: [1, 3] });
    expect(batchDraftError([b], 0, 3)).toContain("exactly 3 days");
    expect(batchDraftError([b], 0, 2)).toBeNull();
  });

  it("the default wizard (3 sessions a week) only accepts batches on exactly 3 days", () => {
    const { result } = renderHook(() => useProgramWizardForm("f1"));
    expect(result.current.sessionsPerWeek).toBe(3);
    act(() => result.current.updateBatch(0, filled({ daysOfWeek: [1, 3] })));
    expect(result.current.step3Valid).toBe(false);
    act(() => result.current.updateBatch(0, { daysOfWeek: [1, 2, 3, 4] }));
    expect(result.current.step3Valid).toBe(false);
    act(() => result.current.updateBatch(0, { daysOfWeek: [1, 2, 3] }));
    expect(result.current.step3Valid).toBe(true);
    // changing Sessions Per Week re-checks the days
    act(() => result.current.setSessionsPerWeek(2));
    expect(result.current.step3Valid).toBe(false);
  });
});

describe("the wizard's default batch", () => {
  it("starts with one batch, adds more, and only the later ones can be removed", () => {
    const { result } = renderHook(() => useProgramWizardForm("f1"));
    expect(result.current.batches).toHaveLength(1);

    act(() => result.current.removeBatch(0)); // the default batch stays
    expect(result.current.batches).toHaveLength(1);

    act(() => result.current.addBatch());
    act(() => result.current.addBatch());
    expect(result.current.batches).toHaveLength(3);

    act(() => result.current.updateBatch(1, { name: "Second" }));
    act(() => result.current.updateBatch(2, { name: "Third" }));
    act(() => result.current.removeBatch(1));
    expect(result.current.batches.map((b) => b.name)).toEqual(["", "Third"]);
  });

  it("is valid only when every batch is complete and none clash; incomplete ones are not submitted", () => {
    const { result } = renderHook(() => useProgramWizardForm("f1"));
    expect(result.current.step3Valid).toBe(false);

    act(() => result.current.updateBatch(0, filled()));
    expect(result.current.step3Valid).toBe(true);
    expect(result.current.draftBatches).toHaveLength(1);

    act(() => result.current.addBatch());
    expect(result.current.step3Valid).toBe(false); // the new section is still empty
    expect(result.current.draftBatches).toHaveLength(1);

    act(() => result.current.updateBatch(1, filled({ name: "Clash", daysOfWeek: [3, 4, 5], startTime: "06:30", endTime: "07:30", courtId: "c1" })));
    expect(result.current.step3Valid).toBe(false);

    // the same days and time on another court is fine
    act(() => result.current.updateBatch(1, { courtId: "c2" }));
    expect(result.current.step3Valid).toBe(true);
    act(() => result.current.updateBatch(1, { courtId: "c1", daysOfWeek: [4, 5, 6] }));
    expect(result.current.step3Valid).toBe(true);
    expect(result.current.draftBatches.map((b) => b.name)).toEqual(["Morning", "Clash"]);
  });
});
