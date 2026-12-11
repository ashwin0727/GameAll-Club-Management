import { describe, expect, it } from "vitest";
import { useState } from "react";
import { fireEvent, render, screen, within } from "@testing-library/react";
import { CourtAccessStep } from "@/features/memberships/components/court-access-step";
import type { PlanWizardDraft } from "@/features/memberships/create-plan-wizard";
import type { PlayingArea } from "@/features/courts-setup/types";

const courts = [
  { id: "c1", name: "Badminton Court 1", status: "ACTIVE" },
  { id: "c2", name: "Badminton Court 2", status: "ACTIVE" },
] as unknown as PlayingArea[];

const base: PlanWizardDraft = {
  name: "Monthly",
  description: "",
  planType: "TIME_BASED",
  category: "Regular Membership",
  priceInr: 1000,
  durationDays: 30,
  joiningFeeInr: 0,
  securityDepositInr: 0,
  showBadge: false,
  badgeText: "Popular",
  courtIds: ["c1", "c2"],
  playingDays: [1, 2, 3, 4, 5, 6],
  timeWindows: [{ id: "w1", courtId: "c2", daysOfWeek: [1, 2, 3, 4, 5, 6], startTime: "07:00", endTime: "08:00", capacity: 999 }],
  allowAdvanceBooking: true,
  limitConsecutiveSlots: false,
  features: [],
  isActive: true,
};

function Harness() {
  const [draft, setDraft] = useState(base);
  return (
    <CourtAccessStep
      draft={draft}
      set={(key, value) => setDraft((d) => ({ ...d, [key]: value }))}
      show={() => undefined}
      courts={courts}
      courtSchedules={undefined}
      loading={false}
    />
  );
}

describe("Court Access time slot card", () => {
  it("labels the time, court and days separately, with every playing day as its own switch", () => {
    render(<Harness />);
    expect(screen.getByText("Time")).toBeInTheDocument();
    expect(screen.getByText("Court")).toBeInTheDocument();
    expect(screen.getByText("Days")).toBeInTheDocument();
    const days = screen.getByText("Days").parentElement!;
    for (const d of ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]) expect(within(days).getByRole("button", { name: d })).toHaveAttribute("aria-pressed", "true");
    expect(within(days).queryByRole("button", { name: "Sun" })).not.toBeInTheDocument(); // not a playing day of the plan
  });

  it("a day can be switched off and back on for just this slot", () => {
    render(<Harness />);
    const days = screen.getByText("Days").parentElement!;
    fireEvent.click(within(days).getByRole("button", { name: "Sat" }));
    expect(within(days).getByRole("button", { name: "Sat" })).toHaveAttribute("aria-pressed", "false"); // still offered, now off
    fireEvent.click(within(days).getByRole("button", { name: "Sat" }));
    expect(within(days).getByRole("button", { name: "Sat" })).toHaveAttribute("aria-pressed", "true");
  });

  it("Duplicate adds a second slot in the following hour", () => {
    render(<Harness />);
    fireEvent.click(screen.getByRole("button", { name: "Duplicate This Time Slot" }));
    expect(screen.getAllByText("Days")).toHaveLength(2);
    expect(screen.getAllByRole("button", { name: "Remove This Time Slot" })).toHaveLength(2);
  });
});
