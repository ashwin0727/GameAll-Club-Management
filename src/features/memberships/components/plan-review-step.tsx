"use client";

import {
  AlertCircle,
  CalendarCheck,
  CalendarCog,
  Check,
  Clock,
  Crown,
  Hourglass,
  Pencil,
  ShieldCheck,
  Trophy,
  UserPlus,
  Wallet,
  type LucideIcon,
} from "lucide-react";
import { Card } from "@/components/ui/card";
import { formatClock12 } from "@/features/memberships/components/member-schedule-grid";
import type { PlanSport } from "@/features/memberships/components/court-access-step";
import { formatDayRuns, type PlanWizardDraft } from "@/features/memberships/create-plan-wizard";
import { cn } from "@/lib/utils";

const inr = (v: number) => `₹${v.toLocaleString("en-IN")}`;

function EditButton({ onClick, label }: { onClick: () => void; label: string }) {
  return (
    <button
      type="button"
      onClick={onClick}
      aria-label={label}
      className="flex h-8 shrink-0 items-center gap-1.5 rounded-lg border border-[#C9B6F5] bg-white px-3 text-xs font-semibold text-[#4817C2] transition-colors hover:bg-[#F4EFFF] dark:bg-card"
    >
      <Pencil className="h-3 w-3" aria-hidden /> Edit
    </button>
  );
}

/** One labelled value in a row of facts ("Duration — 1 Month"). */
function Fact({ icon: Icon, label, children }: { icon: LucideIcon; label: string; children: React.ReactNode }) {
  return (
    <div className="min-w-0">
      <p className="flex items-center gap-1.5 text-xs font-semibold text-muted-foreground">
        <Icon className="h-3.5 w-3.5 shrink-0 text-[#4817C2]" aria-hidden />
        {label}
      </p>
      <div className="mt-0.5 text-sm font-bold text-[#1B1340] dark:text-foreground">{children}</div>
    </div>
  );
}

function dayLabel(days: readonly number[]): string {
  if (days.length === 0) return "—";
  return days.length === 7 ? "All Days" : formatDayRuns(days);
}

/** Review & Create: the plan, what it gives access to, and its booking rules, each with an Edit that jumps back to its step. */
export function PlanReviewStep({
  draft,
  planName,
  venueName,
  sports,
  error,
  onEdit,
  onRetry,
}: {
  draft: PlanWizardDraft;
  planName: string;
  venueName: string | undefined;
  sports: PlanSport[];
  error: string | null;
  onEdit: (step: 1 | 2) => void;
  onRetry: () => void;
}) {
  const recurring = draft.planType === "RECURRING";
  const months = Math.max(1, Math.round(draft.durationDays / 30));
  const durationText = months === 1 ? "1 Month" : months === 12 ? "1 Year" : `${months} Months`;
  const included = sports.filter((s) => draft.includedSportIds.includes(s.id));

  return (
    <Card className="space-y-4 rounded-2xl border-[#E9DFFB] p-4 dark:border-border sm:p-5">
      <div>
        <h2 className="text-2xl font-extrabold text-[#1B1340] dark:text-foreground">Review &amp; Create</h2>
        <p className="text-sm text-muted-foreground">Please review the membership plan details before creating it.</p>
      </div>

      {/* Plan */}
      <section className="rounded-2xl border border-[#E9DFFB] p-4 dark:border-border">
        <div className="flex flex-wrap items-start justify-between gap-3">
          <div className="flex min-w-0 items-center gap-3">
            <span className="flex h-14 w-14 shrink-0 items-center justify-center rounded-2xl bg-[#F4EFFF] text-[#4817C2] dark:bg-background">
              <Crown className="h-6 w-6" aria-hidden />
            </span>
            <div className="min-w-0">
              <div className="flex flex-wrap items-center gap-2">
                <p className="break-words text-lg font-extrabold text-[#1B1340] dark:text-foreground">{planName || "New Plan"}</p>
                <span className="rounded-full bg-[#F1EBFF] px-2.5 py-0.5 text-xs font-semibold text-[#4817C2] dark:bg-background">
                  {draft.category || "Membership"}
                </span>
                {draft.showBadge && (
                  <span className="rounded-full bg-success/15 px-2.5 py-0.5 text-xs font-semibold text-success">{draft.badgeText.trim() || "Popular"}</span>
                )}
              </div>
              {venueName && <p className="text-sm text-muted-foreground">{venueName}</p>}
            </div>
          </div>
          <EditButton onClick={() => onEdit(1)} label="Edit plan details" />
        </div>
        <div className="mt-4 grid grid-cols-2 gap-x-4 gap-y-3 border-t border-[#EFE8FC] pt-4 dark:border-border sm:grid-cols-3 lg:grid-cols-6">
          <Fact icon={Wallet} label="Payment Type">
            {recurring ? "Recurring" : "Time Based"}
          </Fact>
          <Fact icon={Hourglass} label={recurring ? "Billing Interval" : "Duration"}>
            {recurring ? (months === 1 ? "Every month" : `Every ${months} months`) : durationText}
          </Fact>
          <Fact icon={Wallet} label="Price">
            {inr(draft.priceInr)}
            {recurring && <span className="text-xs font-semibold text-muted-foreground"> / {months === 1 ? "month" : durationText.toLowerCase()}</span>}
          </Fact>
          <Fact icon={Wallet} label="Joining Fee">
            {draft.joiningFeeInr > 0 ? inr(draft.joiningFeeInr) : "None"}
          </Fact>
          <Fact icon={ShieldCheck} label="Security Deposit">
            {draft.securityDepositInr > 0 ? `${inr(draft.securityDepositInr)} (Refundable)` : "None"}
          </Fact>
          <Fact icon={Check} label="Status">
            Active
          </Fact>
        </div>
      </section>

      {/* Access */}
      <section className="rounded-2xl border border-[#E9DFFB] dark:border-border">
        <div className="flex items-center gap-3 border-b border-[#EFE8FC] px-4 py-3 dark:border-border">
          <CalendarCog className="h-5 w-5 text-[#4817C2]" aria-hidden />
          <h3 className="flex-1 text-base font-extrabold text-[#1B1340] dark:text-foreground">Access &amp; Rules</h3>
        </div>
        {included.length === 0 ? (
          <p className="p-4 text-sm text-muted-foreground">No sport is in this plan.</p>
        ) : (
          <ul className="divide-y divide-[#EFE8FC] dark:divide-border">
            {included.map((s) => {
              const a = draft.sportAccess[s.id];
              const picked = new Set(a?.courtIds ?? []);
              return (
                <li key={s.id} data-testid={`review-sport-${s.id}`} className="grid grid-cols-1 gap-3 px-4 py-3 lg:grid-cols-[11rem_minmax(0,1fr)_8rem_13rem_auto] lg:items-start">
                  <div className="flex items-center gap-3">
                    <span className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl bg-[#F4EFFF] text-[#4817C2] dark:bg-background">
                      <Trophy className="h-5 w-5" aria-hidden />
                    </span>
                    <div className="min-w-0">
                      <p className="truncate text-sm font-extrabold text-[#1B1340] dark:text-foreground">{s.name}</p>
                      <p className="text-xs text-muted-foreground">
                        {picked.size} of {s.courts.length} {s.courts.length === 1 ? "Court" : "Courts"}
                      </p>
                    </div>
                  </div>
                  <div className="min-w-0">
                    <p className="text-xs font-semibold text-muted-foreground">Courts</p>
                    <div className="mt-1 flex flex-wrap gap-1.5">
                      {s.courts.map((c) => (
                        <span
                          key={c.id}
                          className={cn(
                            "rounded-md border px-2 py-0.5 text-xs font-semibold",
                            picked.has(c.id) ? "border-[#C9B6F5] bg-[#F1EBFF] text-[#4817C2] dark:bg-background" : "border-input text-muted-foreground",
                          )}
                        >
                          {c.name}
                        </span>
                      ))}
                    </div>
                  </div>
                  <div>
                    <p className="text-xs font-semibold text-muted-foreground">Access Days</p>
                    <p className="mt-1 text-sm font-bold text-[#1B1340] dark:text-foreground">{dayLabel(a?.days ?? [])}</p>
                  </div>
                  <div>
                    <p className="flex items-center gap-1 text-xs font-semibold text-muted-foreground">
                      <Clock className="h-3 w-3 text-[#4817C2]" aria-hidden /> Playing Time
                    </p>
                    <div className="mt-1 space-y-0.5 text-sm font-bold text-[#1B1340] dark:text-foreground">
                      {(a?.slots ?? []).map((t) => (
                        <p key={t.id}>
                          {formatClock12(t.startTime)} – {formatClock12(t.endTime)}
                        </p>
                      ))}
                      {(a?.slots.length ?? 0) === 0 && <p>—</p>}
                    </div>
                  </div>
                  <div className="lg:justify-self-end">
                    <EditButton onClick={() => onEdit(2)} label={`Edit ${s.name} access`} />
                  </div>
                </li>
              );
            })}
          </ul>
        )}
      </section>

      {/* Booking rules */}
      <section className="rounded-2xl border border-[#E9DFFB] p-4 dark:border-border">
        <div className="flex flex-wrap items-center gap-x-8 gap-y-3">
          <div className="flex items-center gap-3">
            <CalendarCheck className="h-5 w-5 text-[#4817C2]" aria-hidden />
            <h3 className="text-base font-extrabold text-[#1B1340] dark:text-foreground">Booking Rules</h3>
          </div>
          <Fact icon={CalendarCheck} label="Advance Booking">
            {draft.allowAdvanceBooking ? "Allowed" : "Not allowed"}
          </Fact>
          <Fact icon={Hourglass} label="Consecutive Slots">
            {draft.limitConsecutiveSlots ? "Limited" : "Unlimited"}
          </Fact>
          <div className="ml-auto">
            <EditButton onClick={() => onEdit(2)} label="Edit booking rules" />
          </div>
        </div>
        <p className="mt-3 flex items-start gap-2 rounded-xl bg-[#F4EFFF] p-3 text-xs text-foreground/80 dark:bg-background">
          <ShieldCheck className="mt-0.5 h-3.5 w-3.5 shrink-0 text-[#4817C2]" aria-hidden />
          Selected court capacity is reserved for members on this plan. Guest bookings cannot use it unless the owner releases it.{" "}
          {recurring ? "Access continues while the recurring membership remains active." : "Access ends when the membership expires."}
        </p>
      </section>

      {error && (
        <div className="flex items-start gap-2.5 rounded-xl border border-destructive/30 bg-destructive/5 p-3">
          <AlertCircle className="mt-0.5 h-4 w-4 shrink-0 text-destructive" aria-hidden />
          <div className="min-w-0 flex-1 text-sm">
            <p className="font-semibold text-destructive">Unable to create membership plan.</p>
            <p className="mt-0.5 text-foreground/80">{error}</p>
            <div className="mt-2 flex gap-2">
              <button type="button" onClick={onRetry} className="flex h-8 items-center rounded-lg border border-input bg-card px-3 text-xs font-semibold text-foreground transition-colors hover:bg-accent">
                Try Again
              </button>
              <button type="button" onClick={() => onEdit(1)} className="flex h-8 items-center rounded-lg border border-input bg-card px-3 text-xs font-semibold text-foreground transition-colors hover:bg-accent">
                Go Back &amp; Edit
              </button>
            </div>
          </div>
        </div>
      )}
    </Card>
  );
}

/** Right column of Review & Create: "Ready to Create?" with what has been set, and what to do next. */
export function PlanReadyPanel() {
  return (
    <Card className="h-fit space-y-4 rounded-2xl border-[#E9DFFB] p-5 dark:border-border">
      <div className="relative mx-auto flex h-28 w-44 items-center justify-center" aria-hidden>
        <span className="absolute left-3 top-5 h-20 w-32 -rotate-6 rounded-2xl bg-[#B9A2F2]/60" />
        <span className="relative flex h-24 w-36 rotate-3 items-center justify-center rounded-2xl bg-gradient-to-br from-[#7B4DF0] to-[#4817C2] text-amber-300 shadow-lg shadow-[#4817C2]/30">
          <Crown className="h-10 w-10" />
        </span>
        <span className="absolute right-3 top-1 h-3 w-3 rounded-full bg-amber-300" />
      </div>
      <div className="text-center">
        <h3 className="text-xl font-extrabold text-[#1B1340] dark:text-foreground">Ready to Create?</h3>
        <p className="mt-2 text-sm text-muted-foreground">Your membership plan is all set. Once created, you can start enrolling members right away.</p>
      </div>
      <ul className="space-y-2.5">
        {["Plan details configured", "Sports & courts selected", "Access days & time slots set", "Booking rules reviewed"].map((t) => (
          <li key={t} className="flex items-center gap-2.5 text-sm font-medium">
            <span className="flex h-5 w-5 shrink-0 items-center justify-center rounded-full border border-[#4817C2] text-[#4817C2]">
              <Check className="h-3 w-3" strokeWidth={3} aria-hidden />
            </span>
            {t}
          </li>
        ))}
      </ul>
      <div className="flex items-center gap-3 rounded-2xl bg-[#F4EFFF] p-3 dark:bg-background">
        <span className="flex h-10 w-10 shrink-0 items-center justify-center rounded-full bg-white text-[#4817C2] dark:bg-card">
          <UserPlus className="h-5 w-5" aria-hidden />
        </span>
        <div>
          <p className="text-sm font-bold text-[#4817C2]">Next Step</p>
          <p className="text-xs text-muted-foreground">Add your first member after creating the plan.</p>
        </div>
      </div>
    </Card>
  );
}
