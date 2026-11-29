import { describe, expect, it } from "vitest";
import { renderHook } from "@testing-library/react";
import type { ReactNode } from "react";
import { PermissionProvider, usePermissionContext } from "@/features/auth/context/permission-provider";
import type { FacilityContext } from "@/features/auth/api/auth.api";

const ctx = (over: Partial<FacilityContext>): FacilityContext => ({ facilityId: "f1", facilityName: "Club", baseRole: "manager", permissions: [], plan: null, ...over });

function perms(context: FacilityContext) {
  const wrapper = ({ children }: { children: ReactNode }) => <PermissionProvider context={context}>{children}</PermissionProvider>;
  return renderHook(() => usePermissionContext(), { wrapper }).result.current!;
}

describe("a coach login on the web", () => {
  // The database lists COACHING_OWN_ONLY for anyone with a coach profile, whatever their role.
  const coach = perms(ctx({ permissions: ["COACHING_OWN_ONLY"] }));

  it("is recognised, and only ever opens Programs, Students and Profile", () => {
    expect(coach.coachLogin).toBe(true);
    expect(coach.canAccessPath("/coaching/programs")).toBe(true);
    expect(coach.canAccessPath("/coaching/students")).toBe(true);
    expect(coach.canAccessPath("/profile/personal")).toBe(true);
    for (const path of ["/dashboard", "/calendar", "/memberships", "/finance", "/reports", "/coaching", "/coaching/schedule", "/profile/facility"]) {
      expect(coach.canAccessPath(path), path).toBe(false);
    }
  });

  it("has Programs and Students (view only) even when the role was given nothing", () => {
    expect(coach.canViewPage("COACHING_PROGRAMS")).toBe(true);
    expect(coach.canViewPage("COACHING_STUDENTS")).toBe(true);
    expect(coach.canEditPage("COACHING_PROGRAMS")).toBe(false);
  });

  it("does not change what an owner or an ordinary manager gets", () => {
    const owner = perms(ctx({ baseRole: "owner", permissions: ["COACHING_OWN_ONLY"] }));
    expect(owner.coachLogin).toBe(false);
    expect(owner.canAccessPath("/finance")).toBe(true);
    const manager = perms(ctx({ permissions: [] }));
    expect(manager.coachLogin).toBe(false);
  });
});
