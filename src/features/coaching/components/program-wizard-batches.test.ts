import { describe, expect, it } from "vitest";
import { act, renderHook } from "@testing-library/react";
import {
  batchDraftError,
  daysPerWeekError,
  duplicateBatchDraft,
  emptyBatchDraft,
  isBatchComplete,
  programSeedFromDetail,
  useProgramWizardForm,
} from "@/features/coaching/components/use-program-wizard-form";
import type { ProgramDetail } from "@/features/coaching/types";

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

describe('Duplicate batch', () => {
  it('copies the batch into the following slot of the same length, with a new name, so it never clashes with the original', () => {
    const copy = duplicateBatchDraft(filled({ name: 'Evening', daysOfWeek: [1, 3, 5], startTime: '16:00', endTime: '17:00', coachId: 'k1' }));
    expect(copy).toMatchObject({ name: 'Evening 2', daysOfWeek: [1, 3, 5], startTime: '17:00', endTime: '18:00', courtId: 'c1', coachId: 'k1' });
    expect(batchDraftError([filled({ name: 'Evening', daysOfWeek: [1, 3, 5], startTime: '16:00', endTime: '17:00' }), copy], 1, 3)).toBeNull();
  });

  it('inserts the copy right after the batch it was made from', () => {
    const { result } = renderHook(() => useProgramWizardForm('f1'));
    act(() => result.current.updateBatch(0, { name: 'Morning', daysOfWeek: [1, 2, 3], courtId: 'c1' }));
    act(() => result.current.addBatch());
    act(() => result.current.duplicateBatch(0));
    expect(result.current.batches.map((b) => b.name)).toEqual(['Morning', 'Morning 2', '']);
  });
});

describe('Create similar (programSeedFromDetail)', () => {
  const detail = {
    id: 'p1', facilityId: 'f1', name: 'Junior Badminton', level: 'Intermediate', ageGroup: '7-10', category: 'GROUP', description: 'Weekly juniors',
    facilitySportId: 'fs1', defaultDurationMinutes: 45, defaultCapacity: 12, sessionCount: 36, defaultPriceMinor: 450000, isMembershipIncluded: false,
    status: 'ACTIVE', imageUrl: null, programType: 'GROUP', minCapacity: 4, programStructure: ['Footwork'], sessionFormat: null, sessionsPerWeek: 3,
    startDate: '2026-09-01', endDate: null, paymentMode: 'BOTH', feeType: 'MONTHLY', earlyBirdDiscountMinor: 50000, discountValidTill: '2026-08-01',
    taxPercent: 18, paymentNotes: null, allowWaitlist: false, allowTrialSession: true, autoEnrollNextBatch: false, sendNotifications: true,
    visibleInBooking: true, enrollmentDeadline: '2026-08-15', createdAt: '2026-08-01', stats: { activeStudents: 3, totalEnrollments: 5, scheduledSessions: 10, completedSessions: 20 },
    batches: [
      { id: 'b1', name: 'Morning', daysOfWeek: [5, 1, 3], startTime: '06:00:00', endTime: '07:00:00', capacity: 12, status: 'ACTIVE', courtId: 'c1', courtName: 'Court 1', coachId: 'k1', coachName: 'Ravi' },
      { id: 'b2', name: 'Old', daysOfWeek: [2], startTime: '08:00:00', endTime: '09:00:00', capacity: 12, status: 'INACTIVE', courtId: 'c1', courtName: 'Court 1', coachId: null, coachName: null },
    ],
  } as unknown as ProgramDetail;

  it('carries the program over, with weeks worked out from the session count and the active batches only', () => {
    const seed = programSeedFromDetail(detail);
    expect(seed).toMatchObject({
      name: 'Junior Badminton', facilitySportId: 'fs1', ageGroup: '7-10', level: 'Intermediate', sessionsPerWeek: 3, maxCapacity: '12', minCapacity: '4',
      sessionDuration: 'custom', sessionDurationCustomMinutes: '45', durationWeeks: '12', programFee: '4500', feeType: 'MONTHLY',
      earlyBirdDiscount: '500', taxApplicable: true, taxPercent: '18', allowWaitlist: false, visibleInBooking: true,
    });
    expect(seed.batches).toEqual([{ name: 'Morning', daysOfWeek: [1, 3, 5], startTime: '06:00', endTime: '07:00', courtId: 'c1', coachId: 'k1' }]);
  });

  it('leaves out dates that have passed, and starts the form from the seed', () => {
    const { result } = renderHook(() => useProgramWizardForm('f1', programSeedFromDetail(detail)));
    expect(result.current.name).toBe('Junior Badminton');
    expect(result.current.batches).toHaveLength(1);
    expect(result.current.enrollmentDeadlineEnabled).toBe(false);
    expect(result.current.discountValidTill).toBe('');
    expect(result.current.step1Valid).toBe(true);
  });
});
