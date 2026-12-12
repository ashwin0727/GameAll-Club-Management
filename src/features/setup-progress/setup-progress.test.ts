import { describe, expect, it } from "vitest";
import { chooseSetupPrompts, parseSetupProgress, type SetupProgress } from "./setup-progress";

const p = (o: Partial<SetupProgress>): SetupProgress => ({ plans: 1, members: 1, programs: 1, coaches: 1, students: 1, ...o });

describe("chooseSetupPrompts", () => {
  it("gives one popup per module that still has set-up to do, Memberships first", () => {
    expect(chooseSetupPrompts(p({ plans: 0, programs: 0 }))).toEqual(["no-plan", "no-program"]);
    expect(chooseSetupPrompts(p({ plans: 0 }))).toEqual(["no-plan"]);
    expect(chooseSetupPrompts(p({ programs: 0 }))).toEqual(["no-program"]);
  });
  it("asks for people once the set-up exists", () => {
    expect(chooseSetupPrompts(p({ members: 0 }))).toEqual(["no-members"]);
    expect(chooseSetupPrompts(p({ coaches: 0 }))).toEqual(["no-coach"]);
    expect(chooseSetupPrompts(p({ students: 0 }))).toEqual(["no-students"]);
    expect(chooseSetupPrompts(p({ members: 0, students: 0 }))).toEqual(["no-members", "no-students"]);
  });
  it("no coach beats no students", () => {
    expect(chooseSetupPrompts(p({ coaches: 0, students: 0 }))).toEqual(["no-coach"]);
  });
  it("no plan beats no members", () => {
    expect(chooseSetupPrompts(p({ plans: 0, members: 0 }))).toEqual(["no-plan"]);
  });
  it("says nothing when everything is in place, and never mentions a module the person cannot see", () => {
    expect(chooseSetupPrompts(p({}))).toEqual([]);
    expect(chooseSetupPrompts(p({ plans: null, members: null }))).toEqual([]);
    expect(chooseSetupPrompts({ plans: 0, members: 0, programs: null, coaches: null, students: null })).toEqual(["no-plan"]);
    expect(chooseSetupPrompts({ plans: null, members: null, programs: 0, coaches: 0, students: 0 })).toEqual(["no-program"]);
  });
});

describe("parseSetupProgress", () => {
  it("reads the counts and treats junk as unknown", () => {
    expect(parseSetupProgress({ plans: 2, members: 0, programs: null })).toEqual({ plans: 2, members: 0, programs: null, coaches: null, students: null });
    expect(parseSetupProgress("x")).toEqual({ plans: null, members: null, programs: null, coaches: null, students: null });
  });
});
