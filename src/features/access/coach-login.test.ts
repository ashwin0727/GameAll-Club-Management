import { describe, expect, it } from "vitest";
import { COACH_LOGIN_HOME, coachLoginMayOpen } from "@/features/access/coach-login";

describe("coach login: the only pages a coach can open", () => {
  it("opens Programs, Students, a student's page and Profile", () => {
    for (const path of [
      "/coaching/programs",
      "/coaching/programs/abc",
      "/coaching/students",
      "/coaching/enrollments/xyz",
      "/profile",
      "/profile/personal",
      "/profile/settings",
      "/profile/support",
    ]) {
      expect(coachLoginMayOpen(path), path).toBe(true);
    }
  });

  it("does not open Home, the Coaching overview, schedule, sessions, reports or anything outside coaching", () => {
    for (const path of [
      "/dashboard",
      "/coaching",
      "/coaching/schedule",
      "/coaching/sessions",
      "/coaching/sessions/s1",
      "/coaching/reports",
      "/coaching/coaches",
      "/calendar",
      "/bookings",
      "/finance",
      "/finance/pending-payments",
      "/reports/revenue",
      "/memberships",
      "/users-roles/staff",
      "/plans",
    ]) {
      expect(coachLoginMayOpen(path), path).toBe(false);
    }
  });

  it("keeps the facility and payout pages of Profile away from a coach", () => {
    expect(coachLoginMayOpen("/profile/facility")).toBe(false);
    expect(coachLoginMayOpen("/profile/payments")).toBe(false);
  });

  it("never opens a page that creates or changes a program or student", () => {
    expect(coachLoginMayOpen("/coaching/programs/new")).toBe(false);
    expect(coachLoginMayOpen("/coaching/students/new")).toBe(false);
    expect(coachLoginMayOpen("/coaching/students/bulk-success")).toBe(false);
  });

  it("lands on Programs", () => {
    expect(COACH_LOGIN_HOME).toBe("/coaching/programs");
    expect(coachLoginMayOpen(COACH_LOGIN_HOME)).toBe(true);
  });
});
