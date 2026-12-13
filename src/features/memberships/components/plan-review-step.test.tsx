import { describe, expect, it, vi } from "vitest";
import { fireEvent, render, screen, within } from "@testing-library/react";
import { PlanReadyPanel, PlanReviewStep } from "@/features/memberships/components/plan-review-step";
import type { PlanSport } from "@/features/memberships/components/court-access-step";
import type { PlanWizardDraft } from "@/features/memberships/create-plan-wizard";
import type { PlayingArea } from "@/features/courts-setup/types";

const courts = [
  { id: "c1", name: "Court 1", status: "ACTIVE", facilitySportId: "bad" },
  { id: "c2", name: "Court 2", status: "ACTIVE", facilitySportId: "bad" },
] as unknown as PlayingArea[];
const sports: PlanSport[] = [{ id: "bad", name: "Badminton", courts }];

const draft: PlanWizardDraft = {
  name: "Monthly Membership",
  description: "",
  planType: "TIME_BASED",
  category: "Regular Membership",
  priceInr: 3000,
  durationDays: 30,
  joiningFeeInr: 500,
  securityDepositInr: 0,
  showBadge: false,
  badgeText: "Popular",
  courtIds: ["c1"],
  playingDays: [0, 1, 2, 3, 4, 5, 6],
  timeWindows: [],
  sportAccess: { bad: { courtIds: ["c1"], days: [0, 1, 2, 3, 4, 5, 6], slots: [{ id: "s1", startTime: "06:00", endTime: "07:00" }] } },
  includedSportIds: ["bad"],
  allowAdvanceBooking: true,
  limitConsecutiveSlots: false,
  features: [],
  isActive: true,
};

describe("Review & Create", () => {
  it("shows the plan's money, each sport's courts, days and time, and the booking rules", () => {
    const onEdit = vi.fn();
    render(<PlanReviewStep draft={draft} planName="Monthly Membership" venueName="GameAll Arena" sports={sports} error={null} onEdit={onEdit} onRetry={() => {}} />);
    expect(screen.getByText("GameAll Arena")).toBeInTheDocument();
    expect(screen.getByText("₹3,000")).toBeInTheDocument();
    expect(screen.getByText("₹500")).toBeInTheDocument();
    const row = screen.getByTestId("review-sport-bad");
    expect(within(row).getByText("1 of 2 Courts")).toBeInTheDocument();
    expect(within(row).getByText("All Days")).toBeInTheDocument();
    expect(within(row).getByText("6:00 AM – 7:00 AM")).toBeInTheDocument();
    expect(screen.getByText("Allowed")).toBeInTheDocument();
    expect(screen.getByText("Unlimited")).toBeInTheDocument();
    fireEvent.click(within(row).getByRole("button", { name: "Edit Badminton access" }));
    expect(onEdit).toHaveBeenCalledWith(2);
    fireEvent.click(screen.getByRole("button", { name: "Edit plan details" }));
    expect(onEdit).toHaveBeenCalledWith(1);
  });

  it("shows a save error with Try Again", () => {
    const onRetry = vi.fn();
    render(<PlanReviewStep draft={draft} planName="x" venueName={undefined} sports={sports} error="boom" onEdit={() => {}} onRetry={onRetry} />);
    fireEvent.click(screen.getByRole("button", { name: "Try Again" }));
    expect(onRetry).toHaveBeenCalled();
    expect(screen.getByText("boom")).toBeInTheDocument();
  });

  it("the side panel says Ready to Create", () => {
    render(<PlanReadyPanel />);
    expect(screen.getByText("Ready to Create?")).toBeInTheDocument();
  });
});
