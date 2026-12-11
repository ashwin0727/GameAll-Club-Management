import { describe, expect, it } from "vitest";
import { plainPlanName } from "./plan-name";

describe("plainPlanName", () => {
  it("drops the court part added to older plans", () => {
    expect(plainPlanName("Test - Badminton Court 2, Badminton Court 3, Badminton Court 1")).toBe("Test");
    expect(plainPlanName("Monthly Membership - Court A")).toBe("Monthly Membership");
  });
  it("leaves other names alone", () => {
    expect(plainPlanName("Pro - Elite")).toBe("Pro - Elite");
    expect(plainPlanName("Weekend Plan")).toBe("Weekend Plan");
    expect(plainPlanName("Batch 1(5 A.M to 6 A.M)")).toBe("Batch 1(5 A.M to 6 A.M)");
  });
});
