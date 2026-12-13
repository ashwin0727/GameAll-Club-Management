"use client";

import { Building2, CalendarDays, Check, Crown, IndianRupee, Layers, Lightbulb, MapPin, PlayCircle, Ticket, Zap, type LucideIcon } from "lucide-react";
import { Card } from "@/components/ui/card";
import { useTour } from "@/features/tour/tour-provider";
import type { PlanWizardStep } from "@/features/memberships/create-plan-wizard";
import type { Facility } from "@/features/onboarding/types";

/** What the left panel and the right "Setup Tips" panel say on each step. */
const STEP_COPY: Record<PlanWizardStep, { heading: string; blurb: string; checklist: string[]; tips: { icon: LucideIcon; text: string }[] }> = {
  1: {
    heading: "Create a Membership Plan",
    blurb: "Set up a membership plan with the core details to get started quickly.",
    checklist: ["Plan name", "Payment type", "Membership price", "Duration & fees"],
    tips: [
      { icon: CalendarDays, text: "Keep the plan name simple (e.g., Monthly, Quarterly, Annual)." },
      { icon: IndianRupee, text: "Set a competitive and clear price for your members." },
      { icon: Layers, text: "Choose Time Based for a fixed period, or Recurring to renew automatically." },
    ],
  },
  2: {
    heading: "Choose Courts & Timings",
    blurb: "Pick the courts this plan can use and when members can play.",
    checklist: ["Courts", "Playing days", "Time slots", "Capacity per slot"],
    tips: [
      { icon: Ticket, text: "Each time slot can have its own court, hours and days." },
      { icon: CalendarDays, text: "Use the day shortcuts (Weekdays, Weekends) to save time." },
      { icon: Layers, text: "Duplicate a slot to add the next hour in one tap." },
    ],
  },
  3: {
    heading: "Review & Create",
    blurb: "Check everything once, then create the plan and start enrolling members.",
    checklist: ["Plan details", "Price & duration", "Courts & schedule", "Benefits & rules"],
    tips: [
      { icon: Check, text: "Use Edit on any section to change it without losing the rest." },
      { icon: Ticket, text: "A plan is its courts, days and hours, so two plans can't be identical." },
      { icon: Layers, text: "You can add benefits and rules before you create the plan." },
    ],
  },
};

/** The top bar: crown tile, title, one-line description and "Watch Setup Guide" (this page's tour, when it has one). */
export function PlanWizardHeader() {
  const tour = useTour();
  return (
    <div className="flex flex-wrap items-center justify-between gap-3">
      <div className="flex min-w-0 items-center gap-4">
        <span className="flex h-14 w-14 shrink-0 items-center justify-center rounded-2xl bg-[#F1EBFF] text-[#4817C2] dark:bg-background">
          <Crown className="h-7 w-7" aria-hidden />
        </span>
        <div className="min-w-0">
          <h1 className="text-xl font-extrabold text-[#1B1340] dark:text-foreground sm:text-2xl">Membership Quick Setup</h1>
          <p className="text-sm text-muted-foreground">Create a membership plan in simple steps and start enrolling members.</p>
        </div>
      </div>
      {tour.available && (
        <button
          type="button"
          onClick={tour.replay}
          className="flex h-10 items-center gap-2 rounded-xl border border-[#4817C2] bg-white px-4 text-sm font-semibold text-[#4817C2] transition-colors hover:bg-[#F4EFFF] dark:bg-background"
        >
          <PlayCircle className="h-4 w-4" aria-hidden /> Watch Setup Guide
        </button>
      )}
    </div>
  );
}

/** Left column: what this step is about, a short checklist, and the "Quick & Simple" note. */
export function PlanWizardIntroPanel({ step }: { step: PlanWizardStep }) {
  const c = STEP_COPY[step];
  return (
    <Card className="hidden h-fit flex-col gap-4 rounded-2xl border-[#E9DFFB] bg-gradient-to-b from-[#F4EFFF] via-white to-white p-5 dark:border-border dark:from-card dark:via-card dark:to-card lg:flex">
      <div className="relative mx-auto flex h-32 w-44 items-center justify-center" aria-hidden>
        <span className="absolute left-2 top-6 h-20 w-32 -rotate-6 rounded-2xl bg-[#B9A2F2]/60" />
        <span className="relative flex h-24 w-36 rotate-3 items-center justify-center rounded-2xl bg-gradient-to-br from-[#7B4DF0] to-[#4817C2] text-amber-300 shadow-lg shadow-[#4817C2]/30">
          <Crown className="h-10 w-10" />
        </span>
        <span className="absolute right-3 top-2 h-3 w-3 rounded-full bg-amber-300" />
      </div>
      <div className="text-center">
        <h2 className="text-xl font-extrabold leading-tight text-[#1B1340] dark:text-foreground">{c.heading}</h2>
        <p className="mt-2 text-sm text-muted-foreground">{c.blurb}</p>
      </div>
      <ul className="space-y-2.5">
        {c.checklist.map((item) => (
          <li key={item} className="flex items-center gap-2.5 text-sm font-medium">
            <span className="flex h-5 w-5 shrink-0 items-center justify-center rounded-full border border-[#4817C2] text-[#4817C2]">
              <Check className="h-3 w-3" strokeWidth={3} aria-hidden />
            </span>
            {item}
          </li>
        ))}
      </ul>
      <div className="flex items-center gap-3 rounded-2xl bg-white p-3 shadow-sm dark:bg-background">
        <Zap className="h-6 w-6 shrink-0 text-amber-500" aria-hidden />
        <div>
          <p className="text-sm font-bold text-[#4817C2]">Quick &amp; Simple</p>
          <p className="text-xs text-muted-foreground">Get a plan ready in minutes</p>
        </div>
      </div>
    </Card>
  );
}

/** Right column: the venue the plan is for, and a few tips for this step. */
export function PlanWizardSidePanel({ step, facility }: { step: PlanWizardStep; facility: Facility | null | undefined }) {
  const tips = STEP_COPY[step].tips;
  const where = [facility?.address?.area, facility?.address?.city].filter(Boolean).join(", ");
  return (
    <div className="space-y-4">
      <Card className="rounded-2xl border-[#E9DFFB] p-4 dark:border-border">
        <p className="flex items-center gap-2 text-base font-bold text-[#1B1340] dark:text-foreground">
          <span className="flex h-8 w-8 items-center justify-center rounded-lg bg-[#F4EFFF] text-[#4817C2] dark:bg-background">
            <MapPin className="h-4 w-4" aria-hidden />
          </span>
          Selected Venue
        </p>
        <div className="mt-3 flex items-center gap-3 rounded-xl bg-[#F4EFFF] p-3 dark:bg-background">
          <Building2 className="h-6 w-6 shrink-0 text-[#4817C2]" aria-hidden />
          <div className="min-w-0 flex-1">
            <p className="truncate text-sm font-bold text-[#1B1340] dark:text-foreground">{facility?.name ?? "Your venue"}</p>
            {where && <p className="truncate text-xs text-muted-foreground">{where}</p>}
          </div>
          <span className="shrink-0 rounded-full bg-success/15 px-2 py-0.5 text-[11px] font-semibold text-success">Active</span>
        </div>
      </Card>

      <Card className="rounded-2xl border-[#E9DFFB] p-4 dark:border-border">
        <p className="flex items-center gap-2 text-base font-bold text-[#1B1340] dark:text-foreground">
          <span className="flex h-8 w-8 items-center justify-center rounded-lg bg-[#F4EFFF] text-[#4817C2] dark:bg-background">
            <Lightbulb className="h-4 w-4" aria-hidden />
          </span>
          Setup Tips
        </p>
        <ul className="mt-3 space-y-3">
          {tips.map(({ icon: Icon, text }) => (
            <li key={text} className="flex items-start gap-3 text-sm text-foreground/80">
              <span className="flex h-9 w-9 shrink-0 items-center justify-center rounded-lg bg-[#F4EFFF] text-[#4817C2] dark:bg-background">
                <Icon className="h-4 w-4" aria-hidden />
              </span>
              <span className="pt-1">{text}</span>
            </li>
          ))}
        </ul>
      </Card>
    </div>
  );
}
