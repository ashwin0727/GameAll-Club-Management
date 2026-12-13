import { describe, expect, it } from "vitest";
import { useState } from "react";
import { fireEvent, render, screen, within } from "@testing-library/react";
import { CourtAccessStep, PlanAccessSummary, SportSelectPanel, type PlanSport } from "@/features/memberships/components/court-access-step";
import type { PlanWizardDraft, SportAccess } from "@/features/memberships/create-plan-wizard";
import type { PlayingArea } from "@/features/courts-setup/types";

const courts = [
  { id: "c1", name: "Badminton Court 1", status: "ACTIVE", facilitySportId: "bad" },
  { id: "c2", name: "Badminton Court 2", status: "ACTIVE", facilitySportId: "bad" },
] as unknown as PlayingArea[];
const sport: PlanSport = { id: "bad", name: "Badminton", courts };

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
  courtIds: ["c1"],
  playingDays: [1, 2, 3, 4, 5, 6],
  timeWindows: [],
  sportAccess: { bad: { courtIds: ["c1"], days: [1, 2, 3, 4, 5, 6], slots: [{ id: "s1", startTime: "07:00", endTime: "08:00" }] } },
  includedSportIds: ["bad"],
  allowAdvanceBooking: true,
  limitConsecutiveSlots: false,
  features: [],
  isActive: true,
};

function Harness() {
  const [draft, setDraft] = useState(base);
  const [included, setIncluded] = useState(true);
  const access: SportAccess | null = draft.sportAccess.bad ?? null;
  return (
    <CourtAccessStep
      draft={draft}
      sport={sport}
      access={access}
      included={included}
      onChange={(a, inc) => {
        setIncluded(inc);
        setDraft((d) => ({ ...d, sportAccess: { ...d.sportAccess, bad: a } }));
      }}
      set={(key, value) => setDraft((d) => ({ ...d, [key]: value }))}
      show={() => undefined}
      courtSchedules={undefined}
      loading={false}
      problem={null}
    />
  );
}

describe("Court Access redesign", () => {
  it("names the slot from its start time and lists the sport's courts", () => {
    render(<Harness />);
    expect(screen.getByText("Morning")).toBeInTheDocument();
    expect(screen.getByRole("button", { name: /Badminton Court 1/ })).toHaveAttribute("aria-pressed", "true");
    expect(screen.getByRole("button", { name: /Badminton Court 2/ })).toHaveAttribute("aria-pressed", "false");
  });

  it("a court can be toggled on", () => {
    render(<Harness />);
    fireEvent.click(screen.getByRole("button", { name: /Badminton Court 2/ }));
    expect(screen.getByRole("button", { name: /Badminton Court 2/ })).toHaveAttribute("aria-pressed", "true");
  });

  it("Duplicate adds a second slot", () => {
    render(<Harness />);
    fireEvent.click(screen.getByRole("button", { name: "Duplicate This Time Slot" }));
    expect(screen.getAllByTestId("sport-slot")).toHaveLength(2);
  });

  it("Custom reveals a pill for every day", () => {
    render(<Harness />);
    fireEvent.click(screen.getByRole("button", { name: "Custom" }));
    expect(screen.getByRole("button", { name: "Sat" })).toHaveAttribute("aria-pressed", "true");
    fireEvent.click(screen.getByRole("button", { name: "Sat" }));
    expect(screen.getByRole("button", { name: "Sat" })).toHaveAttribute("aria-pressed", "false");
  });

  it("Booking Rules are collapsed until opened", () => {
    render(<Harness />);
    expect(screen.queryByText("Allow Advance Booking")).not.toBeInTheDocument();
    fireEvent.click(screen.getByRole("button", { name: /Booking Rules/ }));
    expect(screen.getByText("Allow Advance Booking")).toBeInTheDocument();
  });
});

describe("Sport select panel and summary", () => {
  it("ticks a sport into the plan", () => {
    const toggled: string[] = [];
    render(<SportSelectPanel sports={[sport]} activeId="bad" included={[]} onSelect={() => {}} onToggle={(id) => toggled.push(id)} />);
    fireEvent.click(screen.getByRole("checkbox", { name: "Include Badminton in plan" }));
    expect(toggled).toEqual(["bad"]);
    expect(within(screen.getByRole("list")).getByText("2 Courts")).toBeInTheDocument();
  });

  it("summary says when no sport is included, and names the sport when it is", () => {
    const { rerender } = render(<PlanAccessSummary draft={{ ...base, includedSportIds: [] }} sports={[sport]} />);
    expect(screen.getByText("No sport is in this plan yet.")).toBeInTheDocument();
    rerender(<PlanAccessSummary draft={base} sports={[sport]} />);
    expect(screen.getByText("Badminton")).toBeInTheDocument();
  });
});
