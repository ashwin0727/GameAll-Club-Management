import { describe, expect, it } from "vitest";
import { extendedEndDate, nthSessionDate, programWeeks, sessionsPerStudent, studentEndDate } from "@/features/coaching/student-dates";

// Dec 2026: 1 Dec is a Tuesday. A Tue/Wed/Thu batch.
const TUE_WED_THU = [2, 3, 4];

describe("a student's own end date", () => {
  it("counts the batch's days from the day the student starts (12 sessions starting Tue 1 Dec ends Thu 24 Dec)", () => {
    expect(studentEndDate(TUE_WED_THU, "2026-12-01", 12)).toBe("2026-12-24");
  });

  it("is later for a student who joins later, whatever the program's dates", () => {
    // starting Thu 3 Dec: 3 Dec, 8-10, 15-17, 22-24, 29, 30  = 12 sessions
    expect(studentEndDate(TUE_WED_THU, "2026-12-03", 12)).toBe("2026-12-30");
  });

  it("starts counting on the start day itself when it is a batch day, and on the next batch day otherwise", () => {
    expect(nthSessionDate(TUE_WED_THU, "2026-12-01", 1)).toBe("2026-12-01");
    expect(nthSessionDate(TUE_WED_THU, "2026-12-05", 1)).toBe("2026-12-08"); // Sat -> next Tue
  });

  it("has no end date without batch days or a session count", () => {
    expect(studentEndDate([], "2026-12-01", 12)).toBeNull();
    expect(studentEndDate(TUE_WED_THU, "2026-12-01", null)).toBeNull();
  });
});

describe("a missed session adds one more", () => {
  it("moves the end date to the batch's next day after it", () => {
    expect(extendedEndDate(TUE_WED_THU, "2026-12-24")).toBe("2026-12-29"); // Thu 24 -> next Tue
    expect(extendedEndDate(TUE_WED_THU, "2026-12-23")).toBe("2026-12-24"); // Wed 23 -> Thu
  });

  it("two missed sessions move it two batch days on", () => {
    expect(extendedEndDate(TUE_WED_THU, "2026-12-24", 2)).toBe("2026-12-30");
  });
});

describe("sessions per student and program length", () => {
  it("uses the program's session count", () => {
    expect(sessionsPerStudent({ sessionCount: 12, sessionsPerWeek: 3 })).toBe(12);
    expect(programWeeks({ sessionCount: 12, sessionsPerWeek: 3 })).toBe(4);
  });

  it("falls back to sessions a week x weeks for older programs that only have dates", () => {
    const old = { sessionsPerWeek: 3, startDate: "2026-12-01", endDate: "2026-12-29" };
    expect(sessionsPerStudent(old)).toBe(12);
    expect(programWeeks(old)).toBe(4);
  });

  it("is unknown without either", () => {
    expect(sessionsPerStudent({})).toBeNull();
    expect(programWeeks({ sessionsPerWeek: 3 })).toBeNull();
  });
});
