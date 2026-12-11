"use client";

import { useState } from "react";
import { ServiceError } from "@/services/shared/service-error";
import { getCoachingService } from "@/services/coaching";
import type { CreateProgramInput, DraftProgramBatch, ProgramDetail, ProgramFeeType, ProgramPaymentMode, ProgramType } from "@/features/coaching/types";
import { followingSlot } from "@/features/memberships/day-shortcuts";

export const PROGRAM_STEPS = ["Basic Information", "Program Details", "Batches", "Pricing & Settings", "Review & Create"] as const;
export type ProgramStep = (typeof PROGRAM_STEPS)[number];

export const AGE_GROUPS = ["4-6", "7-10", "11-14", "15-18", "Adults", "All Ages"];
export const SKILL_LEVELS = ["Beginner", "Intermediate", "Advanced", "All Levels"];

/** Program Structure options, per sport — what a Badminton program covers ("Smash", "Net Play")
 *  makes no sense for Cricket, so each sport gets its own vocabulary. Matched against the
 *  facility's own sport name (case-insensitively, by substring so "Box Cricket" still matches
 *  "cricket"); anything not listed falls back to GENERIC_PROGRAM_STRUCTURE. */
const PROGRAM_STRUCTURE_BY_SPORT: Record<string, string[]> = {
  badminton: ["Basic Techniques", "Footwork", "Smash", "Net Play", "Drop Shot", "Game Strategy", "Fitness & Agility", "Match Practice"],
  tennis: ["Forehand", "Backhand", "Serve Technique", "Footwork", "Volley", "Game Strategy", "Fitness & Agility", "Match Practice"],
  cricket: ["Batting Technique", "Bowling Technique", "Fielding Drills", "Wicket-Keeping", "Net Practice", "Game Strategy", "Fitness & Agility", "Match Practice"],
  football: ["Ball Control", "Passing & Dribbling", "Shooting Technique", "Defensive Drills", "Set Pieces", "Game Strategy", "Fitness & Agility", "Match Practice"],
  soccer: ["Ball Control", "Passing & Dribbling", "Shooting Technique", "Defensive Drills", "Set Pieces", "Game Strategy", "Fitness & Agility", "Match Practice"],
  basketball: ["Dribbling", "Shooting Technique", "Passing", "Defense Drills", "Rebounding", "Game Strategy", "Fitness & Agility", "Match Practice"],
  pickleball: ["Dinking", "Serve & Return", "Footwork", "Net Play", "Third Shot Drop", "Game Strategy", "Fitness & Agility", "Match Practice"],
  "table tennis": ["Basic Strokes", "Footwork", "Spin & Serve", "Topspin & Backspin", "Game Strategy", "Fitness & Agility", "Match Practice"],
  squash: ["Basic Strokes", "Footwork", "Serve Technique", "Court Positioning", "Game Strategy", "Fitness & Agility", "Match Practice"],
  swimming: ["Stroke Technique", "Breathing Drills", "Starts & Turns", "Endurance Building", "Fitness & Agility", "Race Practice"],
};
const GENERIC_PROGRAM_STRUCTURE = ["Basic Techniques", "Footwork", "Game Strategy", "Fitness & Agility", "Match Practice"];

/** Resolves the Program Structure chip list for a sport name (e.g. from `useFacilitySportOptions`) —
 *  a generic list until a sport is chosen, so step 2 never shows an empty picker. */
export function programStructurePresetsForSport(sportName: string | undefined | null): string[] {
  if (!sportName) return GENERIC_PROGRAM_STRUCTURE;
  // Longest key first, so "Table Tennis" is table tennis and not tennis.
  const key = Object.keys(PROGRAM_STRUCTURE_BY_SPORT)
    .sort((a, b) => b.length - a.length)
    .find((k) => sportName.toLowerCase().includes(k));
  return key ? PROGRAM_STRUCTURE_BY_SPORT[key]! : GENERIC_PROGRAM_STRUCTURE;
}

export const SESSION_DURATIONS = [
  { value: "30", label: "30 minutes" },
  { value: "60", label: "1 Hour" },
  { value: "120", label: "2 Hours" },
  { value: "custom", label: "Custom" },
];
export const SESSIONS_PER_WEEK = [1, 2, 3, 4, 5, 6, 7];
/** value = weeks. "Custom" lets the owner pick an end date directly instead. */
export const PROGRAM_DURATIONS = [
  { value: "4", label: "1 Month (4 Weeks)" },
  { value: "8", label: "2 Months (8 Weeks)" },
  { value: "12", label: "3 Months (12 Weeks)" },
  { value: "24", label: "6 Months (24 Weeks)" },
  { value: "48", label: "12 Months (48 Weeks)" },
  { value: "custom", label: "Custom" },
];
export const DAY_LABELS_SHORT = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];

export const IMAGE_MAX_BYTES = 5 * 1024 * 1024;
export const IMAGE_ACCEPT = ["image/jpeg", "image/png", "image/webp"];

/** One batch section on the Batches step. The first one is the default and always there; more can be added and removed. */
export interface BatchDraft {
  name: string;
  /** The days of the week this batch coaches on (0 = Sunday). */
  daysOfWeek: number[];
  startTime: string;
  endTime: string;
  courtId: string;
  /** "" = no specific coach. */
  coachId: string;
}

export function emptyBatchDraft(): BatchDraft {
  return { name: "", daysOfWeek: [], startTime: "16:00", endTime: "17:00", courtId: "", coachId: "" };
}

/**
 * A copy of `b` for "Duplicate batch": same days, court and coach, in the slot that follows it (same length), named "<name> 2" — so a
 * second batch the same day is one click and only the name may need a touch. (A repeated name is a clash, so the copy never repeats it.)
 */
export function duplicateBatchDraft(b: BatchDraft): BatchDraft {
  const next = followingSlot(b.startTime, b.endTime);
  const name = b.name.trim();
  return { ...b, daysOfWeek: [...b.daysOfWeek], name: name ? `${name} 2` : "", startTime: next.start, endTime: next.end };
}

/** What "Create similar" starts the wizard from — only what is set is used; everything else keeps the wizard's own default. */
export interface ProgramSeed {
  name?: string;
  description?: string;
  facilitySportId?: string;
  programType?: ProgramType;
  ageGroup?: string;
  level?: string;
  highlights?: string[];
  sessionDuration?: string;
  sessionDurationCustomMinutes?: string;
  sessionsPerWeek?: number;
  durationWeeks?: string;
  customWeeks?: string;
  maxCapacity?: string;
  minCapacity?: string;
  sessionFormat?: string;
  batches?: BatchDraft[];
  programFee?: string;
  paymentMode?: ProgramPaymentMode;
  feeType?: ProgramFeeType;
  earlyBirdDiscount?: string;
  taxApplicable?: boolean;
  taxPercent?: string;
  paymentNotes?: string;
  allowWaitlist?: boolean;
  allowTrialSession?: boolean;
  autoEnrollNextBatch?: boolean;
  sendNotifications?: boolean;
  visibleInBooking?: boolean;
}

/**
 * The seed for a copy of `p`. Left out on purpose: the image, the start date (a copy starts today), the early-bird end date and the
 * enrollment deadline (both are dates that have usually passed by now), and the program's students (they stay on the original).
 */
export function programSeedFromDetail(p: ProgramDetail): ProgramSeed {
  const minutes = p.defaultDurationMinutes;
  const presetMinutes = SESSION_DURATIONS.some((d) => d.value === String(minutes));
  const weeks = p.sessionCount && p.sessionsPerWeek ? Math.round(p.sessionCount / p.sessionsPerWeek) : 0;
  const presetWeeks = PROGRAM_DURATIONS.some((d) => d.value === String(weeks));
  const activeBatches = p.batches.filter((b) => b.status === "ACTIVE");
  return {
    name: p.name,
    description: p.description ?? "",
    facilitySportId: p.facilitySportId ?? "",
    programType: p.programType,
    ageGroup: p.ageGroup,
    level: p.level,
    highlights: [...p.programStructure],
    ...(minutes > 0 ? (presetMinutes ? { sessionDuration: String(minutes) } : { sessionDuration: "custom", sessionDurationCustomMinutes: String(minutes) }) : {}),
    ...(p.sessionsPerWeek ? { sessionsPerWeek: p.sessionsPerWeek } : {}),
    ...(weeks > 0 ? (presetWeeks ? { durationWeeks: String(weeks) } : { durationWeeks: "custom", customWeeks: String(weeks) }) : {}),
    maxCapacity: p.defaultCapacity > 0 ? String(p.defaultCapacity) : undefined,
    minCapacity: p.minCapacity ? String(p.minCapacity) : "",
    sessionFormat: p.sessionFormat ?? "",
    batches: activeBatches.map((b) => ({
      name: b.name,
      daysOfWeek: [...b.daysOfWeek].sort((a, c) => a - c),
      startTime: b.startTime.slice(0, 5),
      endTime: b.endTime.slice(0, 5),
      courtId: b.courtId,
      coachId: b.coachId ?? "",
    })),
    programFee: p.defaultPriceMinor ? String(Math.round(p.defaultPriceMinor / 100)) : "",
    paymentMode: p.paymentMode,
    feeType: p.feeType,
    earlyBirdDiscount: p.earlyBirdDiscountMinor ? String(Math.round(p.earlyBirdDiscountMinor / 100)) : "",
    taxApplicable: (p.taxPercent ?? 0) > 0,
    ...((p.taxPercent ?? 0) > 0 ? { taxPercent: String(p.taxPercent) } : {}),
    paymentNotes: p.paymentNotes ?? "",
    allowWaitlist: p.allowWaitlist,
    allowTrialSession: p.allowTrialSession,
    autoEnrollNextBatch: p.autoEnrollNextBatch,
    sendNotifications: p.sendNotifications,
    visibleInBooking: p.visibleInBooking,
  };
}

/** Everything a batch needs before the program can be created. */
export function isBatchComplete(b: BatchDraft): boolean {
  return b.name.trim() !== "" && b.daysOfWeek.length > 0 && Boolean(b.courtId) && b.endTime > b.startTime;
}

/**
 * A batch's Coaching Days Per Week must match the program's Sessions Per Week exactly: 3 sessions a week means exactly 3 days
 * (not 2, not 4). Null when they match, or when there is no Sessions Per Week to compare with.
 */
export function daysPerWeekError(days: number[], sessionsPerWeek: number | null | undefined): string | null {
  if (!sessionsPerWeek || days.length === sessionsPerWeek) return null;
  const n = sessionsPerWeek;
  return `Select exactly ${n} ${n === 1 ? "day" : "days"} to match ${n} ${n === 1 ? "session" : "sessions"} per week. You have selected ${days.length}.`;
}

/**
 * What is wrong with batch \`index\`, or null: the number of days doesn't match Sessions Per Week, a bad time, or a clash with an earlier
 * batch (the same court on a shared day at an overlapping time, or the same name).
 */
export function batchDraftError(batches: BatchDraft[], index: number, sessionsPerWeek?: number | null): string | null {
  const b = batches[index];
  if (!b) return null;
  const days = daysPerWeekError(b.daysOfWeek, sessionsPerWeek);
  if (days) return days;
  if (b.endTime <= b.startTime) return "The end time must be after the start time.";
  if (b.daysOfWeek.length === 0) return null;
  return findBatchConflict(batches.slice(0, index), b);
}

type BatchSlot = { name: string; daysOfWeek: number[]; startTime: string; endTime: string; courtId?: string };

/**
 * A new batch clashes with one already in the list when it uses the SAME COURT on a shared day at an overlapping time (touching is
 * fine). Different courts at the same time are fine — a venue with two courts can run two batches side by side. A repeated batch name
 * also clashes. Until a court is chosen there is nothing to compare, so only the name is checked.
 */
export function findBatchConflict(existing: BatchSlot[], candidate: BatchSlot): string | null {
  const name = candidate.name.trim().toLowerCase();
  for (const b of existing) {
    if (name && b.name.trim().toLowerCase() === name) return `A batch named "${b.name}" already exists.`;
    if (!candidate.courtId || b.courtId !== candidate.courtId) continue;
    const sharedDay = b.daysOfWeek.some((d) => candidate.daysOfWeek.includes(d));
    const overlap = b.startTime.slice(0, 5) < candidate.endTime.slice(0, 5) && candidate.startTime.slice(0, 5) < b.endTime.slice(0, 5);
    if (sharedDay && overlap) {
      const days = b.daysOfWeek.filter((d) => candidate.daysOfWeek.includes(d)).map((d) => DAY_LABELS_SHORT[d]).join(", ");
      return `"${b.name}" already uses this court on ${days} at ${b.startTime.slice(0, 5)}–${b.endTime.slice(0, 5)}. Choose another court, day or time.`;
    }
  }
  return null;
}

function todayIso(): string {
  const d = new Date();
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
}

/** Adds `weeks` weeks to an ISO date, returning an ISO date — pure, no Date-object leakage. */
export function addWeeksIso(iso: string, weeks: number): string {
  const [y, m, d] = iso.split("-").map(Number);
  const date = new Date(y!, (m ?? 1) - 1, d ?? 1);
  date.setDate(date.getDate() + weeks * 7);
  return `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, "0")}-${String(date.getDate()).padStart(2, "0")}`;
}

/**
 * All Create Coaching Program wizard state and submit logic — one hook, so the single wizard
 * component just renders fields off it rather than each step owning its own state (this program
 * is a single atomic create, unlike Add Coach's page-vs-sheet reuse need).
 */
export function useProgramWizardForm(facilityId: string | null, seed?: ProgramSeed) {
  const [step, setStep] = useState<ProgramStep>("Basic Information");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  // Step 1 — Basic Information
  const [name, setName] = useState(seed?.name ?? "");
  const [description, setDescription] = useState(seed?.description ?? "");
  const [facilitySportId, setFacilitySportId] = useState(seed?.facilitySportId ?? "");
  const [programType, setProgramType] = useState<ProgramType>(seed?.programType ?? "GROUP");
  const [ageGroup, setAgeGroup] = useState(seed?.ageGroup ?? "11-14");
  const [level, setLevel] = useState(seed?.level ?? "Beginner");
  const [highlights, setHighlights] = useState<string[]>(seed?.highlights ?? []);
  const [imageFile, setImageFile] = useState<File | null>(null);
  const [imagePreview, setImagePreview] = useState<string | null>(null);
  const [imageError, setImageError] = useState<string | null>(null);
  const [uploadingImage, setUploadingImage] = useState(false);

  // Step 2 — Program Details
  const [sessionDuration, setSessionDuration] = useState(seed?.sessionDuration ?? "60");
  const [sessionDurationCustomMinutes, setSessionDurationCustomMinutes] = useState(seed?.sessionDurationCustomMinutes ?? "");
  const [sessionsPerWeek, setSessionsPerWeek] = useState(seed?.sessionsPerWeek ?? 3);
  const [durationWeeks, setDurationWeeks] = useState(seed?.durationWeeks ?? "12");
  const [startDate, setStartDate] = useState(todayIso());
  const [customWeeks, setCustomWeeks] = useState(seed?.customWeeks ?? "");
  const [maxCapacity, setMaxCapacity] = useState(seed?.maxCapacity ?? "20");
  const [minCapacity, setMinCapacity] = useState(seed?.minCapacity ?? "");
  const [sessionFormat, setSessionFormat] = useState(seed?.sessionFormat ?? "");

  // Step 3 — Batches: a default batch is always there; "Add Another Batch" adds more (each can be removed, the default can't).
  const [batches, setBatches] = useState<BatchDraft[]>(() => (seed?.batches && seed.batches.length > 0 ? seed.batches : [emptyBatchDraft()]));

  // Step 4 — Pricing & Settings
  const [feeStructure, setFeeStructure] = useState<"SINGLE" | "PER_SESSION">("SINGLE");
  const [programFee, setProgramFee] = useState(seed?.programFee ?? "");
  const [paymentMode, setPaymentMode] = useState<ProgramPaymentMode>(seed?.paymentMode ?? "BOTH");
  const [feeType, setFeeTypeState] = useState<ProgramFeeType>(seed?.feeType ?? "ONE_TIME");
  // A monthly fee is one flat amount per month, so "Per Session Fee" does not apply to it.
  function setFeeType(next: ProgramFeeType) {
    setFeeTypeState(next);
    if (next === "MONTHLY") setFeeStructure("SINGLE");
  }
  const [earlyBirdDiscount, setEarlyBirdDiscount] = useState(seed?.earlyBirdDiscount ?? "");
  const [discountValidTill, setDiscountValidTill] = useState("");
  const [taxApplicable, setTaxApplicable] = useState(seed?.taxApplicable ?? false);
  const [taxPercent, setTaxPercent] = useState(seed?.taxPercent ?? "18");
  const [paymentNotes, setPaymentNotes] = useState(seed?.paymentNotes ?? "");
  const [allowWaitlist, setAllowWaitlist] = useState(seed?.allowWaitlist ?? true);
  const [allowTrialSession, setAllowTrialSession] = useState(seed?.allowTrialSession ?? true);
  const [autoEnrollNextBatch, setAutoEnrollNextBatch] = useState(seed?.autoEnrollNextBatch ?? false);
  const [sendNotifications, setSendNotifications] = useState(seed?.sendNotifications ?? true);
  const [visibleInBooking, setVisibleInBooking] = useState(seed?.visibleInBooking ?? false);
  const [enrollmentDeadlineEnabled, setEnrollmentDeadlineEnabled] = useState(false);
  const [enrollmentDeadline, setEnrollmentDeadline] = useState("");

  // The start date is optional (Start fills it in). A program has no end date: each STUDENT gets their own when they join.
  const endDate = "";

  function toggleHighlight(list: string[], setList: (v: string[]) => void, value: string) {
    setList(list.includes(value) ? list.filter((v) => v !== value) : [...list, value]);
  }

  function pickImage(file: File | undefined) {
    if (!file) return;
    setImageError(null);
    if (!IMAGE_ACCEPT.includes(file.type)) {
      setImageError("Please choose a JPG, PNG or WEBP image.");
      return;
    }
    if (file.size > IMAGE_MAX_BYTES) {
      setImageError("That image is larger than 5MB.");
      return;
    }
    setImageFile(file);
    setImagePreview((prev) => {
      if (prev) URL.revokeObjectURL(prev);
      return URL.createObjectURL(file);
    });
  }

  function addBatch() {
    setBatches((b) => [...b, emptyBatchDraft()]);
  }
  /** A copy of batch `index` right after it (see duplicateBatchDraft). */
  function duplicateBatch(index: number) {
    setBatches((b) => {
      const src = b[index];
      return src ? [...b.slice(0, index + 1), duplicateBatchDraft(src), ...b.slice(index + 1)] : b;
    });
  }
  function updateBatch(index: number, patch: Partial<BatchDraft>) {
    setBatches((b) => b.map((x, i) => (i === index ? { ...x, ...patch } : x)));
  }
  /** The default (first) batch can't be removed. */
  function removeBatch(index: number) {
    if (index === 0) return;
    setBatches((b) => b.filter((_, i) => i !== index));
  }

  const priceInr = programFee.trim() ? Number(programFee) : 0;
  const discountInr = earlyBirdDiscount.trim() ? Number(earlyBirdDiscount) : 0;
  const effectiveSessionDuration = sessionDuration === "custom" ? Number(sessionDurationCustomMinutes) || 0 : Number(sessionDuration);

  // How many weeks the program actually runs — from the chosen preset, or from the custom
  // start/end dates when "Custom" duration is picked (0 until both dates make sense).
  const weeksInProgram = durationWeeks === "custom" ? Math.max(0, Math.floor(Number(customWeeks) || 0)) : Number(durationWeeks) || 0;
  const totalSessionsInProgram = sessionsPerWeek * weeksInProgram;
  // A "Per Session Fee" is charged per session actually held over the program's run, so a
  // student's real total is that rate times every session — not the raw number typed in.
  const perStudentBaseFeeInr = feeStructure === "PER_SESSION" ? priceInr * totalSessionsInProgram : priceInr;
  const taxInr = taxApplicable ? Math.round(((perStudentBaseFeeInr - discountInr) * Number(taxPercent || 0)) / 100) : 0;
  const totalFeeInr = Math.max(0, perStudentBaseFeeInr - discountInr) + taxInr;

  const step1Valid = Boolean(name.trim() && description.trim() && facilitySportId && ageGroup && level);
  const step2Valid =
    effectiveSessionDuration > 0 &&
    Number(maxCapacity) > 0 &&
    (!minCapacity.trim() || Number(minCapacity) <= Number(maxCapacity)) &&
    (durationWeeks !== "custom" || weeksInProgram >= 1);
  // Every batch is filled in, and no two share a day at the same time (see batchDraftError).
  const step3Valid = batches.length >= 1 && batches.every((b, i) => isBatchComplete(b) && batchDraftError(batches, i, sessionsPerWeek) === null);
  const draftBatches: DraftProgramBatch[] = batches.filter(isBatchComplete).map((b) => ({
    name: b.name.trim(),
    daysOfWeek: [...b.daysOfWeek].sort(),
    startTime: b.startTime,
    endTime: b.endTime,
    capacity: Number(maxCapacity) || 1,
    courtId: b.courtId,
    coachId: b.coachId || null,
  }));
  const step4Valid =
    priceInr >= 0 &&
    (feeType === "ONE_TIME" || priceInr > 0) &&
    discountInr <= perStudentBaseFeeInr &&
    (!enrollmentDeadlineEnabled || Boolean(enrollmentDeadline));
  const canSubmit = step1Valid && step2Valid && step3Valid && step4Valid;

  function goTo(target: ProgramStep) {
    setStep(target);
  }
  function next() {
    const i = PROGRAM_STEPS.indexOf(step);
    if (i < PROGRAM_STEPS.length - 1) setStep(PROGRAM_STEPS[i + 1]!);
  }
  function back() {
    const i = PROGRAM_STEPS.indexOf(step);
    if (i > 0) setStep(PROGRAM_STEPS[i - 1]!);
  }

  function buildInput(status: "DRAFT" | "ACTIVE"): CreateProgramInput {
    if (!facilityId) throw new Error("No facility");
    return {
      facilityId,
      name: name.trim(),
      description: description.trim(),
      facilitySportId,
      programType,
      ageGroup,
      level,
      programStructure: highlights,
      imageUrl: null, // filled in after upload, see submit()
      defaultDurationMinutes: effectiveSessionDuration,
      sessionsPerWeek,
      defaultCapacity: Number(maxCapacity),
      minCapacity: minCapacity.trim() ? Number(minCapacity) : null,
      startDate: startDate || null,
      endDate: endDate || null,
      sessionCount: totalSessionsInProgram > 0 ? totalSessionsInProgram : null,
      sessionFormat: sessionFormat.trim() || null,
      // Stored as the base per-student fee (before discount/tax) regardless of how it was entered
      // — a Per Session Fee is already multiplied out to the program's real total sessions here.
      defaultPriceMinor: perStudentBaseFeeInr > 0 ? Math.round(perStudentBaseFeeInr * 100) : null,
      paymentMode,
      feeType,
      earlyBirdDiscountMinor: discountInr > 0 ? Math.round(discountInr * 100) : null,
      discountValidTill: discountValidTill.trim() || null,
      taxPercent: taxApplicable ? Number(taxPercent) : null,
      paymentNotes: paymentNotes.trim() || null,
      allowWaitlist,
      allowTrialSession,
      autoEnrollNextBatch,
      sendNotifications,
      visibleInBooking,
      enrollmentDeadline: enrollmentDeadlineEnabled && enrollmentDeadline.trim() ? enrollmentDeadline : null,
      status,
      batches: draftBatches,
    };
  }

  async function submit(status: "DRAFT" | "ACTIVE" = "ACTIVE"): Promise<string> {
    if (status === "ACTIVE" && !canSubmit) throw new Error("Form is incomplete");
    setBusy(true);
    setError(null);
    try {
      let imageUrl: string | null = null;
      if (imageFile) {
        setUploadingImage(true);
        try {
          imageUrl = await getCoachingService().uploadProgramImage(imageFile);
        } finally {
          setUploadingImage(false);
        }
      }
      const programId = await getCoachingService().createProgramFull({ ...buildInput(status), imageUrl });
      return programId;
    } catch (e) {
      setError(e instanceof ServiceError ? e.message : "Could not create the program.");
      throw e;
    } finally {
      setBusy(false);
    }
  }

  return {
    step,
    setStep: goTo,
    next,
    back,
    busy,
    uploadingImage,
    error,
    name,
    setName,
    description,
    setDescription,
    facilitySportId,
    setFacilitySportId,
    programType,
    setProgramType,
    ageGroup,
    setAgeGroup,
    level,
    setLevel,
    highlights,
    setHighlights,
    toggleHighlight,
    imagePreview,
    imageError,
    pickImage,
    sessionDuration,
    setSessionDuration,
    sessionDurationCustomMinutes,
    setSessionDurationCustomMinutes,
    effectiveSessionDuration,
    sessionsPerWeek,
    setSessionsPerWeek,
    durationWeeks,
    setDurationWeeks,
    startDate,
    setStartDate,
    customWeeks,
    setCustomWeeks,
    endDate,
    maxCapacity,
    setMaxCapacity,
    minCapacity,
    setMinCapacity,
    sessionFormat,
    setSessionFormat,
    batches,
    draftBatches,
    addBatch,
    duplicateBatch,
    updateBatch,
    removeBatch,
    feeStructure,
    setFeeStructure,
    programFee,
    setProgramFee,
    paymentMode,
    setPaymentMode,
    feeType,
    setFeeType,
    earlyBirdDiscount,
    setEarlyBirdDiscount,
    discountValidTill,
    setDiscountValidTill,
    taxApplicable,
    setTaxApplicable,
    taxPercent,
    setTaxPercent,
    paymentNotes,
    setPaymentNotes,
    allowWaitlist,
    setAllowWaitlist,
    allowTrialSession,
    setAllowTrialSession,
    autoEnrollNextBatch,
    setAutoEnrollNextBatch,
    sendNotifications,
    setSendNotifications,
    visibleInBooking,
    setVisibleInBooking,
    enrollmentDeadlineEnabled,
    setEnrollmentDeadlineEnabled,
    enrollmentDeadline,
    setEnrollmentDeadline,
    priceInr,
    discountInr,
    taxInr,
    totalFeeInr,
    weeksInProgram,
    totalSessionsInProgram,
    perStudentBaseFeeInr,
    step1Valid,
    step2Valid,
    step3Valid,
    step4Valid,
    canSubmit,
    submit,
  };
}

export type ProgramWizardFormState = ReturnType<typeof useProgramWizardForm>;
