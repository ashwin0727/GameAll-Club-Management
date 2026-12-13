"use client";

import { useEffect, useMemo, useRef, useState } from "react";
import { useRouter } from "next/navigation";
import {
  ArrowLeft,
  ArrowRight,
  Calendar,
  Check,
  CreditCard,
  Infinity as InfinityIcon,
  Info } from "lucide-react";
import { Card } from "@/components/ui/card";
import { Skeleton } from "@/components/ui/skeleton";
import { SelectField } from "@/components/shared/select-field";
import { MoreOptions } from "@/components/shared/more-options";
import { PlanCreatedSuccess } from "@/features/memberships/components/plan-created-success";
import type { MembershipPlan } from "@/features/memberships/types";
import { PlanWizardHeader, PlanWizardIntroPanel, PlanWizardSidePanel } from "@/features/memberships/components/plan-wizard-chrome";
import { PlanWizardStepper } from "@/features/memberships/components/plan-wizard-stepper";
import { PlanReadyPanel, PlanReviewStep } from "@/features/memberships/components/plan-review-step";
import { CourtAccessStep, newSlotId, PlanAccessSummary, SportSelectPanel, type PlanSport } from "@/features/memberships/components/court-access-step";
import { accessFromWindows, applySportAccess, defaultSportAccess, sportAccessProblem } from "@/features/memberships/sport-access";
import { useFacility } from "@/features/facility/hooks/use-facility";
import { newBatchName } from "@/features/membership-sessions/batch-name";
import type { SportAccess } from "@/features/memberships/create-plan-wizard";
import { useSportFilter } from "@/features/facility/hooks/use-sport-filter";
import {
  billingIntervalLabel,
} from "@/features/memberships/plan-insights";
import { useFacilitySportNames, usePlayingAreasList } from "@/features/memberships/hooks/use-member-schedule";
import { useCourtSchedules } from "@/features/bookings/hooks/use-booking-calendar-data";
import { useQuery } from "@tanstack/react-query";
import { useFacilityBatches } from "@/features/membership-sessions/hooks/use-facility-batches";
import { duplicatePlanMessage, findDuplicatePlan } from "@/features/memberships/duplicate-guards";
import { getMembershipService } from "@/services/memberships";
import { getMembershipSessionService } from "@/services/membership-sessions";
import { ServiceError } from "@/services/shared/service-error";
import {
  composeFeatures,
  draftFromPlan,
  DURATION_PRESETS,
  fieldErrors,
  furthestReachableStep,
  isStepComplete,
  PLAN_CATEGORIES,
  PLAN_WIZARD_STEPS,
  validateStep,
  type PlanWizardDraft,
  type PlanWizardStep,
} from "@/features/memberships/create-plan-wizard";
import { cn } from "@/lib/utils";


function Field({
  label,
  required,
  error,
  hint,
  children,
}: {
  label: string;
  required?: boolean;
  error?: string;
  hint?: string;
  children: React.ReactNode;
}) {
  return (
    <div>
      <p className="mb-1.5 text-sm font-semibold text-foreground/80">
        {label}
        {required && <span className="text-destructive"> *</span>}
      </p>
      {children}
      {hint && !error && (
        <p className="mt-1 text-xs text-muted-foreground">{hint}</p>
      )}
      {error && <p className="mt-1 text-xs text-destructive">{error}</p>}
    </div>
  );
}

// The [&::-webkit-...] rules hide the native up/down spinner on a number input (Chrome/Safari);
// [appearance:textfield] does the same for Firefox. Harmless on a text input, so it's just part
// of the one shared class every field in this wizard already uses.
const inputClass =
  "h-10 w-full rounded-lg border border-input bg-card px-3 text-sm outline-none transition-colors hover:border-foreground/30 focus-visible:border-foreground/40 [appearance:textfield] [&::-webkit-inner-spin-button]:appearance-none [&::-webkit-inner-spin-button]:m-0 [&::-webkit-outer-spin-button]:appearance-none [&::-webkit-outer-spin-button]:m-0";

function inr(v: number): string {
  return `₹${v.toLocaleString("en-IN")}`;
}

function durationDaysToMonths(days: number): number {
  return Math.max(1, Math.round(days / 30));
}

/**
 * The Duration (fixed plans) / Billing Interval (recurring plans) dropdown — 1 Month, 3 Months, 6 Months, 1 Year or Custom. Both are the same
 * `durationDays` value under a different label. "Custom" opens a months box right beside the dropdown.
 */
function DurationDropdown({
  value,
  onChange,
  onBlur,
  hasError,
  customOpen,
  setCustomOpen,
  customText,
  setCustomText,
  ariaLabel,
}: {
  value: number;
  onChange: (days: number) => void;
  onBlur: () => void;
  hasError: boolean;
  customOpen: boolean;
  setCustomOpen: (open: boolean) => void;
  customText: string;
  setCustomText: (text: string) => void;
  ariaLabel: string;
}) {
  const matched = DURATION_PRESETS.find((p) => p.days === value)?.label;
  const selected = customOpen || !matched ? "Custom" : matched;
  return (
    <div className="flex items-start gap-2">
      <SelectField
        wrapperClassName="min-w-0 flex-1"
        value={selected}
        ariaLabel={ariaLabel}
        className={cn(inputClass, hasError && selected !== "Custom" && "border-destructive")}
        options={DURATION_PRESETS.map((p) => ({ value: p.label, label: p.label }))}
        onValueChange={(label) => {
          const preset = DURATION_PRESETS.find((p) => p.label === label);
          if (!preset) return;
          if (preset.days === null) {
            setCustomOpen(true);
            // arriving from a preset: nudge off it so only Custom reads as chosen
            const days = DURATION_PRESETS.some((pp) => pp.days === value) ? value + 1 : value;
            onChange(days);
            setCustomText(String(durationDaysToMonths(days)));
          } else {
            setCustomOpen(false);
            onChange(preset.days);
          }
        }}
      />
      {selected === "Custom" && (
        <div className={cn("flex h-10 w-36 shrink-0 items-center gap-1.5 rounded-lg border bg-card pl-3 pr-3 transition-colors focus-within:border-foreground/40", hasError ? "border-destructive" : "border-input")}>
          <input
            type="number"
            onWheel={(e) => e.currentTarget.blur()}
            min={1}
            autoFocus={customOpen}
            value={customText}
            onChange={(e) => {
              const raw = e.target.value;
              setCustomText(raw);
              const months = Math.round(Number(raw));
              // Blank/zero/negative/non-numeric all mean "no valid value yet" — write 0 rather than clamping to 1, so validation blocks Next.
              onChange(raw.trim() !== "" && Number.isFinite(months) && months >= 1 ? months * 30 : 0);
            }}
            onBlur={onBlur}
            placeholder="Months"
            aria-label="Custom months"
            className="w-0 min-w-0 flex-1 bg-transparent text-sm font-medium text-foreground outline-none [appearance:textfield] [&::-webkit-inner-spin-button]:appearance-none [&::-webkit-inner-spin-button]:m-0 [&::-webkit-outer-spin-button]:appearance-none [&::-webkit-outer-spin-button]:m-0"
          />
          <span className="shrink-0 text-xs text-muted-foreground">month{customText === "1" ? "" : "s"}</span>
        </div>
      )}
    </div>
  );
}

/**
 * Create Membership Plan — a five-step wizard matching the Add Member wizard's own conventions
 * (vertical stepper here instead of horizontal, same hero, same Card-per-step shape). The Plan
 * Preview is purpose-built for this wizard (not the shared `PlanCard`, whose icon/tagline/CTA
 * layout doesn't match this design) — it reads straight off `draft`, so it can never drift from
 * what Review & Create is about to save.
 */
/**
 * `copyFromPlanId` starts the wizard from an existing plan ("Create similar"): its description, category, type, price, duration, fees, badge,
 * courts, days and time slots, ready to change. Nothing is saved until Create Plan.
 */
export function CreatePlanWizardPage({ copyFromPlanId = null }: { copyFromPlanId?: string | null }) {
  const router = useRouter();
  const [created, setCreated] = useState<{ plan: MembershipPlan; sportCount: number; courtCount: number } | null>(null);
  const { data: facility, isLoading: facilityLoading } = useFacility();
  const facilityId = facility?.id ?? null;

  const [step, setStep] = useState<PlanWizardStep>(1);
  const [draft, setDraft] = useState<PlanWizardDraft>({
    name: "",
    description: "",
    planType: "TIME_BASED",
    category: PLAN_CATEGORIES[0]!,
    priceInr: 0,
    durationDays: 30,
    joiningFeeInr: 0,
    securityDepositInr: 0,
    showBadge: false,
    badgeText: "Popular",
    courtIds: [],
    // Mon-Fri, matching the same default the Add Member wizard's own Playing Schedule step seeds.
    playingDays: [1, 2, 3, 4, 5],
    timeWindows: [],
    sportAccess: {},
    includedSportIds: [],
    allowAdvanceBooking: true,
    limitConsecutiveSlots: false,
    features: [],
    isActive: true,
  });
  // "Custom" has no days value of its own (durationPreset below only derives "Custom" from a
  // durationDays that doesn't match a fixed preset) — so clicking it while a preset is already
  // selected did nothing at all. This tracks the click explicitly, so it also opens the custom
  // input immediately, before any value has been typed.
  const [customDurationOpen, setCustomDurationOpen] = useState(false);
  // The Custom-duration input's own typed text — kept separate from `draft.durationDays` so the
  // field can sit empty while the owner is mid-edit (deleting down to nothing) instead of
  // snapping back to "1". An empty/invalid value writes durationDays to 0, which fieldErrors
  // already flags as invalid, so "Next" stays blocked until a real month count is entered.
  const [customMonthsInput, setCustomMonthsInput] = useState("");
  const [touchedFields, setTouchedFields] = useState<Set<string>>(new Set());
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);

  // The sports ticked in the top bar (null = All Sports, nothing to filter).
  const sportScope = useSportFilter(facilityId).sportSet;
  const areasQuery = usePlayingAreasList(facilityId);
  // Every active court: a plan can now cover several sports, each with its own courts, days and time slots (Court Access step).
  const courts = useMemo(() => (areasQuery.data ?? []).filter((a) => a.status === "ACTIVE"), [areasQuery.data]);
  // what the plan is called: exactly what was typed (the courts are shown separately, never added to the name)
  const fullPlanName = draft.name.trim();
  const courtSchedulesQuery = useCourtSchedules(facilityId, courts);
  const sportNamesQuery = useFacilitySportNames(facilityId);

  // The sports that have courts, in the order the courts come, with their courts.
  const sports: PlanSport[] = useMemo(() => {
    const out: PlanSport[] = [];
    for (const c of courts) {
      let sp = out.find((x) => x.id === c.facilitySportId);
      if (!sp) {
        sp = { id: c.facilitySportId, name: sportNamesQuery.data?.get(c.facilitySportId) ?? "Sport", courts: [] };
        out.push(sp);
      }
      sp.courts.push(c);
    }
    return out;
  }, [courts, sportNamesQuery.data]);
  const [activeSportId, setActiveSportId] = useState<string | null>(null);
  const activeSport = sports.find((x) => x.id === activeSportId) ?? sports[0] ?? null;
  const sportName = (id: string) => sports.find((x) => x.id === id)?.name ?? "this sport";

  const set = <K extends keyof PlanWizardDraft>(
    key: K,
    value: PlanWizardDraft[K],
  ) => setDraft((d) => ({ ...d, [key]: value }));

  /** Changes one sport's access (and whether it is in the plan); the plan's courts, days and time windows follow from it. */
  const commitSportAccess = (sportId: string, access: SportAccess, included: boolean) =>
    setDraft((d) => {
      const nextAccess = { ...d.sportAccess, [sportId]: access };
      const nextIncluded = included ? (d.includedSportIds.includes(sportId) ? d.includedSportIds : [...d.includedSportIds, sportId]) : d.includedSportIds.filter((x) => x !== sportId);
      return applySportAccess(d, nextAccess, nextIncluded);
    });

  // A new plan starts with the sport chosen in the top bar (when it is one sport) already in it, so the first look is not an empty list.
  const seededSport = useRef(false);
  useEffect(() => {
    if (seededSport.current || copyFromPlanId || sports.length === 0) return;
    seededSport.current = true;
    const pick = (sportScope && sportScope.size === 1 ? sports.find((x) => sportScope.has(x.id)) : undefined) ?? (sports.length === 1 ? sports[0] : undefined);
    if (!pick) return;
    setActiveSportId(pick.id);
    setDraft((d) => (d.includedSportIds.length > 0 ? d : applySportAccess(d, { ...d.sportAccess, [pick.id]: defaultSportAccess(newSlotId) }, [pick.id])));
  }, [sports, sportScope, copyFromPlanId]);

  // An exact repeat of an existing plan's courts, days and hours is not allowed; the same hours on
  // different days (or other courts) is a different plan and is fine.
  const existingPlansQuery = useQuery({
    queryKey: ["membership-plans-all", facilityId],
    enabled: Boolean(facilityId),
    queryFn: () => getMembershipService().getFacilityPlans(facilityId!),
  });
  const existingBatches = useFacilityBatches(facilityId).data;
  const duplicatePlan = findDuplicatePlan(
    draft.timeWindows,
    (existingPlansQuery.data ?? []).map((p) => ({
      id: p.id,
      name: p.name,
      slots: (existingBatches ?? []).filter((b) => b.isActive && b.planId === p.id),
    })),
  );
  const duplicateError = duplicatePlan ? duplicatePlanMessage(duplicatePlan.name) : null;

  // "Create similar": once the plan, its slots and the courts are loaded, start the draft from them (once).
  const copyApplied = useRef(false);
  const copySource = copyFromPlanId ? (existingPlansQuery.data ?? []).find((p) => p.id === copyFromPlanId) ?? null : null;
  useEffect(() => {
    if (!copyFromPlanId || copyApplied.current) return;
    if (!existingPlansQuery.data || !existingBatches || !areasQuery.data) return;
    copyApplied.current = true;
    const src = existingPlansQuery.data.find((p) => p.id === copyFromPlanId);
    if (!src) return;
    const slots = existingBatches.filter((b) => b.isActive && b.planId === src.id && courts.some((c) => c.id === b.courtId));
    let n = 0;
    setDraft((d) => {
      const copied = { ...d, ...draftFromPlan(src, slots, (id) => courts.find((c) => c.id === id)?.name, () => `copy-${Date.now()}-${++n}`) };
      const { access, included } = accessFromWindows(copied.timeWindows, (id) => courts.find((c) => c.id === id)?.facilitySportId, newSlotId);
      return applySportAccess(copied, access, included);
    });
    const first = slots.map((b) => courts.find((c) => c.id === b.courtId)?.facilitySportId).find(Boolean);
    if (first) setActiveSportId(first);
    if (!DURATION_PRESETS.some((p) => p.days === src.durationDays)) {
      setCustomDurationOpen(true);
      setCustomMonthsInput(String(Math.max(1, Math.round(src.durationDays / 30))));
    }
  }, [copyFromPlanId, existingPlansQuery.data, existingBatches, areasQuery.data, courts]);

  // A club can't have two plans with the same name (the database enforces it) — say so on the name instead of failing on save.
  const nameTaken = fullPlanName ? (existingPlansQuery.data ?? []).find((p) => p.name.trim().toLowerCase() === fullPlanName.toLowerCase()) : undefined;
  const nameTakenError = nameTaken ? `A plan named “${fullPlanName}” already exists. Give this plan a different name.` : null;

  const accessProblem = sportAccessProblem(draft.sportAccess, draft.includedSportIds, sportName);
  const errors: Record<string, string | undefined> = {
    ...fieldErrors(step, draft),
    ...(step === 1 && nameTakenError ? { name: nameTakenError } : {}),
    ...(step === 2 && duplicateError ? { timeWindows: duplicateError } : {}),
  };
  const stepError = validateStep(step, draft) ?? (step === 1 ? nameTakenError : step === 2 ? accessProblem ?? duplicateError ?? nameTakenError : null);
  const furthest = furthestReachableStep(draft);
  const show = (field: string) =>
    touchedFields.has(field) ? errors[field] : undefined;

  function next() {
    if (stepError) {
      setTouchedFields(new Set(Object.keys(errors)));
      return;
    }
    setStep((s) => Math.min(3, s + 1) as PlanWizardStep);
  }

  function back() {
    if (step === 1) {
      router.push("/memberships/v1/plans");
      return;
    }
    setStep((s) => Math.max(1, s - 1) as PlanWizardStep);
  }

  async function submit() {
    // `saving` already disables the button, but a fast double-click can land both events before
    // the first re-render — this closes that gap so a second call never fires createPlan twice.
    if (saving || !facilityId || stepError) {
      setTouchedFields(new Set(Object.keys(errors)));
      return;
    }
    if (duplicateError) {
      setError(duplicateError);
      return;
    }
    setSaving(true);
    setError(null);
    try {
      const plan = await getMembershipService().createPlan({
        facilityId,
        name: fullPlanName,
        description: draft.description.trim() || undefined,
        category: draft.category || undefined,
        planType: draft.planType,
        priceInr: draft.priceInr,
        durationDays: draft.durationDays,
        joiningFeeInr: draft.joiningFeeInr || undefined,
        securityDepositInr: draft.securityDepositInr || undefined,
        badgeText: draft.showBadge ? draft.badgeText.trim() || "Popular" : null,
        features: composeFeatures(draft),
      });

      // Court Access's time windows become real recurring slots now that the plan they belong to
      // actually exists — the same createBatch the Add Member wizard's own Playing Schedule step
      // already writes to, so a member who joins this plan is offered these exact slots.
      for (const w of draft.timeWindows) {
        const court = courts.find((c) => c.id === w.courtId);
        if (!court) continue;
        await getMembershipSessionService().createBatch({
          facilityId,
          planId: plan.id,
          facilitySportId: court.facilitySportId,
          courtId: w.courtId,
          name: newBatchName(plan.name, w.startTime, w.endTime),
          daysOfWeek: w.daysOfWeek,
          startTime: w.startTime,
          endTime: w.endTime,
          capacity: w.capacity,
        });
      }

      setCreated({ plan, sportCount: draft.includedSportIds.length, courtCount: draft.courtIds.length });
      setSaving(false);
    } catch (err) {
      setError(
        err instanceof ServiceError
          ? err.message
          : "Unable to create this plan.",
      );
      setSaving(false);
    }
  }

  if (created) {
    return (
      <PlanCreatedSuccess
        plan={created.plan}
        venueName={facility?.name}
        sportCount={created.sportCount}
        courtCount={created.courtCount}
        onAddMember={() => router.push("/memberships/v1/new")}
        onManageBookings={() => router.push("/memberships/v1/schedule")}
        onTrackPerformance={() => router.push("/memberships/v1")}
        onViewPlan={() => router.push(`/memberships/v1/plans/${created.plan.id}`)}
      />
    );
  }

  if (facilityLoading) {
    return (
      <div className="space-y-5">
        <Skeleton className="h-[120px] w-full rounded-2xl" />
        <div className="grid grid-cols-1 gap-4 lg:grid-cols-[280px_1fr]">
          <Skeleton className="h-96 w-full rounded-xl" />
          <Skeleton className="h-96 w-full rounded-xl" />
        </div>
      </div>
    );
  }

  return (
    <div className="space-y-4">
      {/* One flat block, no cards: the title row, then the step tracker straight under it. */}
      <div className="space-y-5 pb-1">
        <PlanWizardHeader />
        <PlanWizardStepper
          current={step}
          furthest={furthest}
          isDone={(s) => isStepComplete(s, draft, step)}
          onSelect={(s) => {
            setTouchedFields(new Set());
            setStep(s);
          }}
        />
      </div>

      {step === 2 && (
        <div className="grid grid-cols-1 gap-4 lg:grid-cols-[270px_1fr_320px]">
          <SportSelectPanel
            sports={sports}
            activeId={activeSport?.id ?? null}
            included={draft.includedSportIds}
            onSelect={setActiveSportId}
            onToggle={(id) => {
              const on = draft.includedSportIds.includes(id);
              setActiveSportId(id);
              commitSportAccess(id, draft.sportAccess[id] && !on && draft.sportAccess[id]!.slots.length > 0 ? draft.sportAccess[id]! : on ? (draft.sportAccess[id] ?? defaultSportAccess(newSlotId)) : defaultSportAccess(newSlotId), !on);
            }}
          />
          <CourtAccessStep
            draft={draft}
            sport={activeSport}
            access={activeSport ? draft.sportAccess[activeSport.id] ?? null : null}
            included={activeSport ? draft.includedSportIds.includes(activeSport.id) : false}
            onChange={(access, included) => activeSport && commitSportAccess(activeSport.id, access, included)}
            courtSchedules={courtSchedulesQuery.data}
            loading={areasQuery.isLoading}
            show={show}
            set={set}
            problem={touchedFields.size > 0 ? accessProblem : null}
          />
          <PlanAccessSummary draft={draft} sports={sports} />
        </div>
      )}

      {step === 3 && (
        <div className="grid grid-cols-1 gap-4 lg:grid-cols-[minmax(0,1fr)_320px]">
          <PlanReviewStep
            draft={draft}
            planName={fullPlanName}
            venueName={facility?.name}
            sports={sports}
            error={error}
            onEdit={(n) => setStep(n)}
            onRetry={submit}
          />
          <PlanReadyPanel />
        </div>
      )}

      {step === 1 && (
      <div className="grid grid-cols-1 gap-4 lg:grid-cols-[270px_1fr_320px]">
        <PlanWizardIntroPanel step={step} />

        <Card className="space-y-5 rounded-2xl border-[#E9DFFB] p-5 dark:border-border sm:p-6">
          {step === 1 && (
            <>
              <div>
                <p className="text-lg font-bold text-black dark:text-foreground">
                  Plan Details
                </p>
                <p className="text-sm text-muted-foreground">
                  Enter the basic information for this membership plan.
                </p>
              </div>

              {copySource && (
                <p className="rounded-lg bg-blue-500/10 p-3 text-xs text-foreground/80">
                  Starting from “{copySource.name}”. Change the name, then the price, days or time slots to make it a different plan.
                </p>
              )}

              <Field
                label="Plan Name"
                required
                error={show("name")}
                hint="e.g. Monthly Membership, 3 Months Plan, Weekend Plan."
              >
                <input
                  value={draft.name}
                  onChange={(e) => set("name", e.target.value)}
                  onBlur={() => setTouchedFields((s) => new Set(s).add("name"))}
                  className={cn(
                    inputClass,
                    show("name") && "border-destructive",
                  )}
                  placeholder="Monthly Membership"
                />
              </Field>

              <Field label="Payment Type" required>
                <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
                  <button
                    type="button"
                    onClick={() => set("planType", "TIME_BASED")}
                    className={cn(
                      "flex items-start gap-3 rounded-xl border p-3 text-left transition-colors",
                      draft.planType === "TIME_BASED" ? "border-success bg-success/10" : "border-input hover:bg-accent/50",
                    )}
                  >
                    <span
                      className={cn(
                        "flex h-9 w-9 shrink-0 items-center justify-center rounded-lg",
                        draft.planType === "TIME_BASED" ? "bg-success text-white" : "border border-input text-muted-foreground",
                      )}
                    >
                      <Calendar className="h-4.5 w-4.5" aria-hidden />
                    </span>
                    <span>
                      <span className="block text-sm font-semibold text-foreground">Time Based</span>
                      <span className="block text-xs text-muted-foreground">Pay once for a fixed period</span>
                    </span>
                  </button>
                  <button
                    type="button"
                    onClick={() => set("planType", "RECURRING")}
                    className={cn(
                      "flex items-start gap-3 rounded-xl border p-3 text-left transition-colors",
                      draft.planType === "RECURRING" ? "border-success bg-success/10" : "border-input hover:bg-accent/50",
                    )}
                  >
                    <span
                      className={cn(
                        "flex h-9 w-9 shrink-0 items-center justify-center rounded-lg",
                        draft.planType === "RECURRING" ? "bg-success text-white" : "border border-input text-muted-foreground",
                      )}
                    >
                      <InfinityIcon className="h-4.5 w-4.5" aria-hidden />
                    </span>
                    <span>
                      <span className="block text-sm font-semibold text-foreground">Recurring</span>
                      <span className="block text-xs text-muted-foreground">Renews automatically</span>
                    </span>
                  </button>
                </div>
              </Field>

              {/* Price on the left, how long (or how often it renews) on the right. */}
              <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
                <Field label="Membership Price (₹)" required error={show("priceInr")}>
                  <input
                    type="number"
                    onWheel={(e) => e.currentTarget.blur()}
                    min={0}
                    value={draft.priceInr || ""}
                    onChange={(e) => set("priceInr", Math.max(0, Number(e.target.value) || 0))}
                    onBlur={() => setTouchedFields((s) => new Set(s).add("priceInr"))}
                    className={cn(inputClass, show("priceInr") && "border-destructive")}
                    placeholder="2500"
                  />
                </Field>
                <Field label={draft.planType === "RECURRING" ? "Billing Interval" : "Duration"} required error={show("durationDays")}>
                  <DurationDropdown
                    ariaLabel={draft.planType === "RECURRING" ? "Billing interval" : "Duration"}
                    value={draft.durationDays}
                    onChange={(days) => set("durationDays", days)}
                    onBlur={() => setTouchedFields((s) => new Set(s).add("durationDays"))}
                    hasError={Boolean(show("durationDays"))}
                    customOpen={customDurationOpen}
                    setCustomOpen={setCustomDurationOpen}
                    customText={customMonthsInput}
                    setCustomText={setCustomMonthsInput}
                  />
                </Field>
              </div>

              {draft.planType === "RECURRING" ? (
                <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
                  <div className="flex items-start gap-3 rounded-xl border border-input p-3">
                    <span className="flex h-9 w-9 shrink-0 items-center justify-center rounded-lg bg-success/15 text-success">
                      <InfinityIcon className="h-4.5 w-4.5" aria-hidden />
                    </span>
                    <span>
                      <span className="block text-sm font-semibold text-foreground">Recurring Payment</span>
                      <span className="block text-xs text-muted-foreground">Renews every cycle</span>
                    </span>
                  </div>
                  <div className="flex items-start gap-3 rounded-xl border border-input p-3">
                    <span className="flex h-9 w-9 shrink-0 items-center justify-center rounded-lg bg-blue-500/15 text-blue-600 dark:text-blue-400">
                      <CreditCard className="h-4.5 w-4.5" aria-hidden />
                    </span>
                    <span>
                      <span className="block text-sm font-semibold text-foreground">Auto-Renewal</span>
                      <span className="block text-xs text-muted-foreground">Charged automatically</span>
                    </span>
                  </div>
                </div>
              ) : (
                <div className="flex items-start gap-3 rounded-xl border border-input p-3">
                  <span className="flex h-9 w-9 shrink-0 items-center justify-center rounded-lg bg-success/15 text-success">
                    <CreditCard className="h-4.5 w-4.5" aria-hidden />
                  </span>
                  <span>
                    <span className="block text-sm font-semibold text-foreground">One-time Payment</span>
                    <span className="block text-xs text-muted-foreground">Pay once, active until expiry</span>
                  </span>
                </div>
              )}

              <MoreOptions
                title="Joining Fee / Security Deposit"
                summary={`${draft.joiningFeeInr > 0 ? `Joining fee ${inr(draft.joiningFeeInr)}` : "No joining fee"} · ${draft.securityDepositInr > 0 ? `Deposit ${inr(draft.securityDepositInr)}` : "no deposit"}`}
                forceOpen={Boolean(show("joiningFeeInr") || show("securityDepositInr"))}
              >
              <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
                <Field
                  label="Joining Fee (Optional)"
                  error={show("joiningFeeInr")}
                  hint="One-time fee charged during registration (e.g. ₹500)."
                >
                  <div className="flex items-center gap-2 rounded-lg border border-input bg-card px-3">
                    <span className="text-sm text-muted-foreground">₹</span>
                    <input
                      type="number"
                      onWheel={(e) => e.currentTarget.blur()}
                      min={0}
                      value={draft.joiningFeeInr || ""}
                      onChange={(e) =>
                        set(
                          "joiningFeeInr",
                          Math.max(0, Number(e.target.value) || 0),
                        )
                      }
                      onBlur={() =>
                        setTouchedFields((s) => new Set(s).add("joiningFeeInr"))
                      }
                      className="h-10 w-full bg-transparent text-sm outline-none [appearance:textfield] [&::-webkit-inner-spin-button]:appearance-none [&::-webkit-inner-spin-button]:m-0 [&::-webkit-outer-spin-button]:appearance-none [&::-webkit-outer-spin-button]:m-0"
                      placeholder="Enter joining fee"
                    />
                  </div>
                </Field>
                <Field
                  label="Security Deposit (Optional)"
                  error={show("securityDepositInr")}
                  hint="Refundable amount (e.g. ₹1,000)."
                >
                  <div className="flex items-center gap-2 rounded-lg border border-input bg-card px-3">
                    <span className="text-sm text-muted-foreground">₹</span>
                    <input
                      type="number"
                      onWheel={(e) => e.currentTarget.blur()}
                      min={0}
                      value={draft.securityDepositInr || ""}
                      onChange={(e) =>
                        set(
                          "securityDepositInr",
                          Math.max(0, Number(e.target.value) || 0),
                        )
                      }
                      onBlur={() =>
                        setTouchedFields((s) =>
                          new Set(s).add("securityDepositInr"),
                        )
                      }
                      className="h-10 w-full bg-transparent text-sm outline-none [appearance:textfield] [&::-webkit-inner-spin-button]:appearance-none [&::-webkit-inner-spin-button]:m-0 [&::-webkit-outer-spin-button]:appearance-none [&::-webkit-outer-spin-button]:m-0"
                      placeholder="Enter security deposit"
                    />
                  </div>
                </Field>
              </div>
              </MoreOptions>

              <div className="flex items-start gap-2 rounded-lg bg-blue-500/10 p-3 text-xs text-foreground/80">
                <Info
                  className="mt-0.5 h-3.5 w-3.5 shrink-0 text-blue-600 dark:text-blue-400"
                  aria-hidden
                />
                <p>
                  {draft.planType === "RECURRING" ? (
                    <>
                      This membership will automatically renew{" "}
                      <span className="font-semibold">
                        {billingIntervalLabel(draft.durationDays)}
                      </span>
                      . Members can cancel at any time from their account or by
                      contacting the club.
                    </>
                  ) : (
                    "This membership has a fixed duration and will expire automatically at the end of the selected period."
                  )}
                </p>
              </div>
            </>
          )}
        </Card>

        <PlanWizardSidePanel step={step} facility={facility} />
      </div>
      )}

      <Card className="flex flex-wrap items-center justify-between gap-3 rounded-xl p-4">
        <button
          type="button"
          onClick={back}
          className="flex h-10 items-center gap-2 rounded-lg border border-input bg-card px-5 text-sm font-semibold text-foreground transition-colors hover:bg-accent"
        >
          <ArrowLeft className="h-4 w-4" aria-hidden />
          {step === 1 ? "Cancel" : "Back"}
        </button>

        {step < 3 ? (
          <button
            type="button"
            onClick={next}
            className="flex h-10 items-center gap-2 rounded-lg bg-[#4817C2] px-5 text-sm font-semibold text-white transition-opacity hover:opacity-90"
          >
            {/* The full "Next: <step title>" reads fine once there's room for it; on a phone-width
             *  screen it's just "Next" so this row never forces horizontal scroll next to Back. */}
            <span className="hidden sm:inline">{`Next: ${PLAN_WIZARD_STEPS[step]!.title}`}</span>
            <span className="sm:hidden">Next</span>
            <ArrowRight className="h-4 w-4" aria-hidden />
          </button>
        ) : (
          <button
            type="button"
            disabled={saving}
            onClick={submit}
            className="flex h-10 items-center gap-2 rounded-lg bg-[#4817C2] px-5 text-sm font-semibold text-white transition-opacity hover:opacity-90 disabled:opacity-60"
          >
            <Check className="h-4 w-4" aria-hidden />
            {saving ? "Creating…" : "Create Membership Plan"}
          </button>
        )}
      </Card>
    </div>
  );
}
