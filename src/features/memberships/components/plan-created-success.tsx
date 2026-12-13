"use client";

import { BarChart3, CalendarCheck, CalendarDays, Check, ChevronRight, Crown, Eye, Layers, LayoutGrid, Sparkles, UserPlus, Users, Wallet, type LucideIcon } from "lucide-react";
import { Card } from "@/components/ui/card";
import { durationLabel } from "@/features/memberships/plan-insights";
import { planCategoryLabel } from "@/features/memberships/plan-created";
import type { MembershipPlan } from "@/features/memberships/types";

function inr(v: number): string {
  return `₹${v.toLocaleString("en-IN")}`;
}

const CONFETTI = [
  "left-[22%] top-[8%] bg-pink-400",
  "left-[30%] top-[0%] bg-blue-400",
  "left-[16%] top-[30%] bg-yellow-400",
  "right-[30%] top-[2%] bg-yellow-400",
  "right-[20%] top-[16%] bg-teal-400",
  "right-[24%] top-[34%] bg-orange-400",
  "right-[14%] top-[26%] bg-blue-400",
];

function Stat({ icon: Icon, label, value }: { icon: LucideIcon; label: string; value: string }) {
  return (
    <div className="flex items-center gap-3 px-4 py-2 sm:py-0">
      <Icon className="h-5 w-5 shrink-0 text-[#4817C2]" aria-hidden />
      <div className="min-w-0">
        <p className="text-xs text-muted-foreground">{label}</p>
        <p className="text-sm font-bold text-[#1B1340] dark:text-foreground">{value}</p>
      </div>
    </div>
  );
}

function NextCard({ icon: Icon, title, body, onClick }: { icon: LucideIcon; title: string; body: string; onClick: () => void }) {
  return (
    <button
      type="button"
      onClick={onClick}
      className="flex items-center gap-3 rounded-2xl border border-[#E9DFFB] bg-white p-4 text-left shadow-sm transition-colors hover:bg-[#F9F6FF] dark:border-border dark:bg-card"
    >
      <span className="flex h-12 w-12 shrink-0 items-center justify-center rounded-xl bg-[#F4EFFF] text-[#4817C2] dark:bg-background">
        <Icon className="h-5 w-5" aria-hidden />
      </span>
      <span className="min-w-0 flex-1">
        <span className="block text-sm font-extrabold text-[#1B1340] dark:text-foreground">{title}</span>
        <span className="block text-xs text-muted-foreground">{body}</span>
      </span>
      <ChevronRight className="h-4 w-4 shrink-0 text-muted-foreground" aria-hidden />
    </button>
  );
}

/**
 * Shown right after a plan is saved: the plan at a glance, the two things to do next (add the first member, open the plan),
 * and a "What's Next?" row of shortcuts.
 */
export function PlanCreatedSuccess({
  plan,
  venueName,
  sportCount,
  courtCount,
  onAddMember,
  onViewPlan,
  onManageBookings,
  onTrackPerformance,
}: {
  plan: MembershipPlan;
  venueName: string | undefined;
  sportCount: number;
  courtCount: number;
  onAddMember: () => void;
  onViewPlan: () => void;
  onManageBookings: () => void;
  onTrackPerformance: () => void;
}) {
  const category = planCategoryLabel(plan.category);
  return (
    <div className="relative w-full space-y-6 overflow-hidden rounded-3xl bg-gradient-to-b from-[#F4EFFF] via-white to-white px-4 py-8 dark:from-card dark:via-card dark:to-card sm:px-8">
      <div className="relative flex flex-col items-center text-center">
        <div className="relative mb-4 flex h-32 w-64 items-center justify-center" aria-hidden>
          {CONFETTI.map((c) => (
            <span key={c} className={`absolute h-2.5 w-1 rotate-45 rounded-sm ${c}`} />
          ))}
          <span className="absolute left-10 top-6 h-20 w-36 -rotate-6 rounded-2xl bg-[#B9A2F2]/70" />
          <span className="relative flex h-24 w-40 rotate-3 items-center justify-center rounded-2xl bg-gradient-to-br from-[#7B4DF0] to-[#4817C2] text-amber-300 shadow-lg shadow-[#4817C2]/30">
            <Crown className="h-10 w-10" />
          </span>
          <span className="absolute bottom-2 right-14 flex h-12 w-12 items-center justify-center rounded-full bg-emerald-500 text-white shadow-md ring-4 ring-white dark:ring-card">
            <Check className="h-6 w-6" strokeWidth={3.5} />
          </span>
        </div>
        <h1 className="flex flex-wrap items-center justify-center gap-2 text-2xl font-extrabold text-[#1B1340] dark:text-foreground sm:text-3xl">
          <Sparkles className="h-6 w-6 text-amber-400" aria-hidden /> Membership Plan Created Successfully!{" "}
          <Sparkles className="h-6 w-6 text-amber-400" aria-hidden />
        </h1>
        <p className="mt-2 text-sm text-foreground/80 sm:text-base">
          Your membership plan <span className="font-bold">“{plan.name}”</span> has been created and is ready to use.
        </p>
      </div>

      <Card className="rounded-2xl border-[#E9DFFB] p-4 dark:border-border">
        <div className="flex flex-col gap-3 lg:flex-row lg:items-center">
          <div className="flex min-w-0 items-center gap-3 lg:w-[38%]">
            <span className="flex h-12 w-12 shrink-0 items-center justify-center rounded-xl bg-[#F4EFFF] text-[#4817C2] dark:bg-background">
              <Crown className="h-5 w-5" aria-hidden />
            </span>
            <div className="min-w-0">
              <div className="flex flex-wrap items-center gap-2">
                <p className="break-words text-base font-extrabold text-[#1B1340] dark:text-foreground">{plan.name}</p>
                {category && <span className="rounded-full bg-[#F1EBFF] px-2 py-0.5 text-[11px] font-semibold text-[#4817C2] dark:bg-background">{category.replace(/ Plan$/, "")}</span>}
              </div>
              {venueName && <p className="text-xs text-muted-foreground">{venueName}</p>}
            </div>
          </div>
          <div className="grid flex-1 grid-cols-2 divide-[#EFE8FC] sm:grid-cols-4 sm:divide-x dark:divide-border">
            <Stat icon={CalendarDays} label="Duration" value={durationLabel(plan.durationDays)} />
            <Stat icon={Wallet} label="Price" value={inr(plan.priceInr)} />
            <Stat icon={Layers} label="Sports" value={`${sportCount} ${sportCount === 1 ? "Sport" : "Sports"}`} />
            <Stat icon={LayoutGrid} label="Courts" value={`${courtCount} ${courtCount === 1 ? "Court" : "Courts"}`} />
          </div>
        </div>
      </Card>

      <div className="flex flex-col items-stretch justify-center gap-3 sm:flex-row">
        <button
          type="button"
          onClick={onAddMember}
          className="flex h-12 items-center justify-center gap-2 rounded-xl bg-[#4817C2] px-8 text-sm font-semibold text-white transition-opacity hover:opacity-90"
        >
          <Users className="h-4 w-4" aria-hidden /> Add First Member
        </button>
        <button
          type="button"
          onClick={onViewPlan}
          className="flex h-12 items-center justify-center gap-2 rounded-xl border border-[#4817C2] bg-white px-8 text-sm font-semibold text-[#4817C2] transition-colors hover:bg-[#F4EFFF] dark:bg-card"
        >
          <Eye className="h-4 w-4" aria-hidden /> View Membership Plan
        </button>
      </div>

      <section className="space-y-3 pt-2">
        <h2 className="text-center text-xl font-extrabold text-[#1B1340] dark:text-foreground">What&apos;s Next?</h2>
        <div className="grid grid-cols-1 gap-3 md:grid-cols-3">
          <NextCard icon={UserPlus} title="Add Members" body="Enroll players into this membership plan." onClick={onAddMember} />
          <NextCard icon={CalendarCheck} title="Manage Bookings" body="View and manage membership bookings." onClick={onManageBookings} />
          <NextCard icon={BarChart3} title="Track Performance" body="Monitor member activity and court usage." onClick={onTrackPerformance} />
        </div>
      </section>
    </div>
  );
}
