// ═══════════════════════════════════════════════════════════════════════════
// Coaching Management — the shapes the UI works with.
//
// Coaching is an integration module: a coach is an existing staff member, a
// student is an existing member, a session reserves a real court through the
// existing availability engine, and a coaching fee is an obligation settled
// through the one payment path. Every authorization decision is the
// database's (has_permission + RLS). Money is in minor units (paise).
// ═══════════════════════════════════════════════════════════════════════════

export type CoachStatus = "ACTIVE" | "INACTIVE" | "ON_LEAVE";
export type ProgramStatus = "DRAFT" | "ACTIVE" | "PAUSED" | "COMPLETED" | "ARCHIVED" | "INACTIVE";
export type ProgramType = "GROUP" | "ONE_ON_ONE" | "TRIAL";
export type ProgramPaymentMode = "OFFLINE" | "ONLINE" | "BOTH";
/** ONE_TIME → one Razorpay payment link; MONTHLY → a Razorpay subscription charged monthly until the program ends.
 *  For MONTHLY, the program's price is the fee PER MONTH. */
export type ProgramFeeType = "ONE_TIME" | "MONTHLY";
export type SessionStatus = "SCHEDULED" | "CONFIRMED" | "IN_PROGRESS" | "COMPLETED" | "CANCELLED" | "SKIPPED";
/** PENDING_PAYMENT = a Player-app enrolment waiting for its payment: no seat, not on the roster (shown as "Payment Incomplete"). */
export type EnrollmentStatus = "ACTIVE" | "PAUSED" | "COMPLETED" | "CANCELLED" | "PENDING_PAYMENT";
export type EnrollmentPaymentStatus = "INCLUDED" | "PAID" | "PARTIAL" | "PENDING";
export type PricingType = "STANDARD" | "CUSTOM" | "MEMBERSHIP_INCLUDED";
export type ProgressStatus = "ON_TRACK" | "NEEDS_WORK" | "EXCELLING" | "AT_RISK";

// ── Overview ───────────────────────────────────────────────────────────────
export interface CoachingOverview {
  kpis: {
    activeStudents: number;
    activePrograms: number;
    activeCoaches: number;
    coachesOnLeave: number;
    sessionsThisMonth: number;
    /** Today's scheduled sessions that are in an active status. */
    activeSessions: number;
    upcomingSessions: number;
    revenueThisMonthMinor: number;
    /** Everything ever collected for coaching (migration 0115); missing until that is applied. */
    revenueTotalMinor?: number;
    /** All coaches, any status (migration 0121); missing until that is applied. */
    totalCoaches?: number;
    /** This month's recorded expenses in the "Coaching" category (migration 0121). */
    coachingExpenseMinor?: number;
  };
  upcomingSessions: {
    id: string;
    startAt: string;
    endAt: string;
    programName: string;
    coachName: string;
    courtName: string;
    enrolled: number;
    capacity: number;
    status: SessionStatus;
  }[];
  activePrograms: {
    id: string;
    name: string;
    level: string;
    studentCount: number;
    sessionCount: number;
    status: ProgramStatus;
  }[];
  studentsByProgram: { programId: string; programName: string; students: number }[];
  studentGrowth: { month: string; monthKey: string; students: number }[];
  recentEnrollments: {
    id: string;
    studentName: string;
    programName: string;
    enrolledAt: string;
    status: EnrollmentStatus;
  }[];
}

/** A coach's teachable sport, from `coach_sports` joined to `facility_sports`. */
export interface CoachSport {
  id: string; // facility_sport_id
  name: string;
}

/** The fixed expertise-level vocabulary — same list `program-wizard-page.tsx`'s LEVELS uses. */
export const COACH_EXPERTISE_LEVELS = ["Beginner", "Intermediate", "Advanced", "All Levels"] as const;
export type CoachExpertiseLevel = (typeof COACH_EXPERTISE_LEVELS)[number];

// ── Coaches ────────────────────────────────────────────────────────────────
export interface CoachRow {
  id: string;
  userId: string;
  fullName: string;
  email: string | null;
  phone: string | null;
  avatarUrl: string | null;
  specialization: string | null;
  experienceYears: number | null;
  status: CoachStatus;
  expertiseLevels: string[];
  /** A manual, facility-set rating out of 5 — null until staff sets one on the Coach Profile. */
  rating: number | null;
  sports: CoachSport[];
  programCount: number;
  sessionCount: number;
  studentCount: number;
}

export interface CoachPage {
  coaches: CoachRow[];
  totalCount: number;
}

export type CoachSort = "name_asc" | "name_desc" | "experience_desc" | "sessions_desc";

export interface CoachFilters {
  search?: string | null;
  status?: CoachStatus | null;
  specialization?: string | null;
  sportId?: string | null;
  /** The sports in view (the top bar's selection); null/omitted = All Sports. */
  sportIds?: string[] | null;
}

export interface CoachAvailabilityWindow {
  id?: string;
  dayOfWeek: number; // 0 = Sun … 6 = Sat
  startTime: string; // "HH:MM" or "HH:MM:SS"
  endTime: string;
}

export interface CoachAvailabilityException {
  id: string;
  date: string;
  isAvailable: boolean;
  startTime: string | null;
  endTime: string | null;
  reason: string | null;
}

export interface CoachDetail {
  id: string;
  userId: string;
  fullName: string;
  email: string | null;
  phone: string | null;
  avatarUrl: string | null;
  specialization: string | null;
  experienceYears: number | null;
  certifications: string | null;
  bio: string | null;
  hourlyRateMinor: number | null;
  status: CoachStatus;
  joinedOn: string | null;
  title: string | null;
  expertiseLevels: string[];
  sports: CoachSport[];
  defaultSessionDurationMinutes: number | null;
  dateOfBirth: string | null;
  rating: number | null;
  stats: { sessionsThisMonth: number; activeStudents: number; programs: number };
  todaySchedule: {
    id: string;
    startAt: string;
    endAt: string;
    programName: string;
    courtName: string;
    status: SessionStatus;
  }[];
  programs: { id: string; name: string; level: string }[];
  students: { enrollmentId: string; memberId: string; name: string; programName: string; status: EnrollmentStatus }[];
  availability: CoachAvailabilityWindow[];
  availabilityExceptions: CoachAvailabilityException[];
}

export interface CoachInput {
  specialization?: string | null;
  experienceYears?: number | null;
  certifications?: string | null;
  bio?: string | null;
  hourlyRateMinor?: number | null;
  status?: CoachStatus | null;
  joinedOn?: string | null;
  /** `undefined` = don't touch; an array (possibly empty) replaces the coach's whole set. */
  sportIds?: string[];
  expertiseLevels?: string[];
  defaultSessionDurationMinutes?: number | null;
  dateOfBirth?: string | null;
  /** Manual, facility-set rating out of 5 — set from the Coach Profile, never during onboarding. */
  rating?: number | null;
}

// ── Coach onboarding (5-step Add Coach) ──────────────────────────────────────
export const COACH_ONBOARDING_STEPS = [
  "Identity & Basic Profile",
  "Expertise & Credentials",
  "Sessions & Pricing",
  "Payments, Payouts & KYC",
  "Review & Agreements",
] as const;

export type CoachSessionFormat = "ONE_TO_ONE" | "GROUP" | "ASYNC";
export type CoachPayoutMethod = "BANK_TRANSFER" | "UPI";
export type CoachPayoutFrequency = "WEEKLY" | "BIWEEKLY" | "MONTHLY";

export interface CoachCertificate {
  name: string;
  issuer: string;
  year: number | null;
  /** Storage path in the private coach-credentials bucket; empty until a file is uploaded. */
  path: string;
}

export interface CoachOnboardingData {
  displayName: string;
  location: string;
  timezone: string;
  languages: string[];
  shortBio: string;
  dateOfBirth: string | null;
  niche: string;
  subSpecialties: string[];
  experienceYears: number | null;
  targetAudience: string[];
  methodology: string;
  certificates: CoachCertificate[];
  sportIds: string[];
  expertiseLevels: string[];
  sessionFormats: CoachSessionFormat[];
  sessionDurations: number[];
  defaultSessionDurationMinutes: number | null;
  perSessionRateMinor: number | null;
  weeklyRateMinor: number | null;
  monthlyRateMinor: number | null;
  availability: CoachAvailabilityWindow[];
}

/** What the owner types into Step 4. A blank accountNumber / ifsc / upiId / taxId means "keep what is saved". */
export interface CoachPayoutInput {
  entityType: "INDIVIDUAL" | "BUSINESS";
  legalName: string;
  businessAddress: string;
  taxId: string;
  payoutMethod: CoachPayoutMethod;
  accountHolderName: string;
  accountNumber: string;
  ifsc: string;
  upiId: string;
  payoutFrequency: CoachPayoutFrequency;
  cancellationPolicy: string;
}

/** What the server returns for Step 4 — secrets are only ever the last 4 characters. */
export interface CoachPayoutMasked {
  entityType: "INDIVIDUAL" | "BUSINESS";
  legalName: string | null;
  businessAddress: string | null;
  taxIdMasked: string | null;
  payoutMethod: CoachPayoutMethod;
  accountHolderName: string | null;
  accountNumberMasked: string | null;
  ifsc: string | null;
  upiId: string | null;
  currency: string;
  payoutFrequency: CoachPayoutFrequency;
  cancellationPolicy: string | null;
}

export interface CoachOnboarding {
  coachId: string;
  userId: string;
  currentStep: number;
  stepsDone: number[];
  onboardingStatus: "DRAFT" | "COMPLETE";
  payoutStatus: "PENDING" | "COMPLETE";
  canManagePayouts: boolean;
  data: CoachOnboardingData;
  payout: CoachPayoutMasked | null;
}

export interface CoachOnboardingDraft {
  coachId: string;
  fullName: string;
  currentStep: number;
}

export interface CoachLegalAgreements {
  terms: boolean;
  ethics: boolean;
  privacy: boolean;
  commission: boolean;
}

/** The Coaching landing page's "Coaching Insights" panel, for the Last 30/60/90 Days dropdown. */
export interface CoachingInsights {
  windowDays: 30 | 60 | 90;
  totalStudents: number;
  coachingRevenueMinor: number;
  /** Average of every active coach's manual `rating`; null until at least one is set. */
  averageRating: number | null;
}

export interface CoachCandidate {
  userId: string;
  fullName: string;
  email: string | null;
  phone: string | null;
  avatarUrl: string | null;
  title: string | null;
}

export interface CoachOption {
  id: string;
  name: string;
  specialization: string | null;
}

// ── Programs ───────────────────────────────────────────────────────────────
export interface ProgramRow {
  id: string;
  name: string;
  level: string;
  ageGroup: string;
  category: string;
  defaultDurationMinutes: number;
  defaultCapacity: number;
  sessionCount: number | null;
  defaultPriceMinor: number | null;
  isMembershipIncluded: boolean;
  status: ProgramStatus;
  imageUrl: string | null;
  programType: ProgramType;
  sessionsPerWeek: number | null;
  studentCount: number;
  scheduledSessionCount: number;
  batchCount: number;
  facilitySportId: string | null;
  startDate: string | null;
  endDate: string | null;
}

export interface ProgramPage {
  programs: ProgramRow[];
  totalCount: number;
}

/** The Coaching Programs list page's KPI row, Featured Program card and Program Insights panel. */
export interface ProgramInsights {
  totalPrograms: number;
  /** Programs currently running (migration 0122); missing until that is applied. */
  activePrograms?: number;
  /** Open seats across every active program's batches (migration 0122). */
  availableSeats?: number;
  newProgramsThisMonth: number;
  enrolledStudents: number;
  /** Null when there were no enrollments in the prior 30-day period to compare against. */
  enrolledStudentsPctChange: number | null;
  /** Average (active enrollments / capacity) across active programs, as a percentage. */
  avgCompletionPct: number | null;
  averageRating: number | null;
  activeBatches: number;
  featuredProgram: {
    id: string;
    name: string;
    imageUrl: string | null;
    level: string;
    ageGroup: string;
    defaultCapacity: number;
    studentCount: number;
    defaultPriceMinor: number | null;
    isMembershipIncluded: boolean;
    durationWeeks: number | null;
  } | null;
}

/** One recurring weekly time slot under a program — court/coach/days/time/capacity, its own
 *  independent schedule (a program can have several). */
export interface ProgramBatch {
  id: string;
  name: string;
  daysOfWeek: number[];
  startTime: string;
  endTime: string;
  capacity: number;
  status: "ACTIVE" | "INACTIVE";
  courtId: string;
  courtName: string;
  coachId: string | null;
  coachName: string | null;
  /** Only populated by list_coaching_program_batches; get_coaching_program's embedded batches
   *  don't carry this (it's the program-wide count, not per-batch). */
  enrolledCount?: number;
}

/** A facility-wide, active batch that has at least one enrolled student — the raw material for
 *  Manage Students' "Upcoming Coaching Sessions" card, which projects each one's next weekly
 *  occurrence client-side (there's no per-occurrence session row for the ordinary recurring
 *  schedule, only for the separate Coach Scheduler ad-hoc flow). */
export interface ActiveBatchWithStudents {
  id: string;
  programId: string;
  programName: string;
  batchName: string;
  daysOfWeek: number[];
  startTime: string;
  endTime: string;
  courtName: string;
  coachName: string | null;
  enrolledCount: number;
  capacity: number;
}

export interface ProgramDetail {
  id: string;
  facilityId: string;
  name: string;
  level: string;
  ageGroup: string;
  category: string;
  description: string | null;
  facilitySportId: string | null;
  defaultDurationMinutes: number;
  defaultCapacity: number;
  sessionCount: number | null;
  defaultPriceMinor: number | null;
  isMembershipIncluded: boolean;
  status: ProgramStatus;
  imageUrl: string | null;
  programType: ProgramType;
  minCapacity: number | null;
  programStructure: string[];
  sessionFormat: string | null;
  sessionsPerWeek: number | null;
  startDate: string | null;
  endDate: string | null;
  paymentMode: ProgramPaymentMode;
  feeType: ProgramFeeType;
  earlyBirdDiscountMinor: number | null;
  discountValidTill: string | null;
  taxPercent: number | null;
  paymentNotes: string | null;
  allowWaitlist: boolean;
  allowTrialSession: boolean;
  autoEnrollNextBatch: boolean;
  sendNotifications: boolean;
  visibleInBooking: boolean;
  enrollmentDeadline: string | null;
  batches: ProgramBatch[];
  createdAt: string;
  stats: {
    activeStudents: number;
    totalEnrollments: number;
    scheduledSessions: number;
    completedSessions: number;
  };
}

/** A batch as drafted client-side, before the program (and therefore a real programId) exists —
 *  sent as part of CreateProgramInput's `batches` and turned into real rows atomically by
 *  create_coaching_program_full. */
export interface DraftProgramBatch {
  name: string;
  daysOfWeek: number[];
  startTime: string;
  endTime: string;
  capacity: number;
  courtId: string;
  coachId?: string | null;
}

export interface CreateProgramInput {
  facilityId: string;
  name: string;
  level?: string;
  ageGroup?: string;
  category?: string;
  description?: string | null;
  facilitySportId?: string | null;
  defaultDurationMinutes?: number;
  defaultCapacity?: number;
  sessionCount?: number | null;
  defaultPriceMinor?: number | null;
  isMembershipIncluded?: boolean;
  imageUrl?: string | null;
  programType?: ProgramType;
  minCapacity?: number | null;
  programStructure?: string[];
  sessionFormat?: string | null;
  sessionsPerWeek?: number | null;
  startDate?: string | null;
  endDate?: string | null;
  paymentMode?: ProgramPaymentMode;
  feeType?: ProgramFeeType;
  earlyBirdDiscountMinor?: number | null;
  discountValidTill?: string | null;
  taxPercent?: number | null;
  paymentNotes?: string | null;
  allowWaitlist?: boolean;
  allowTrialSession?: boolean;
  autoEnrollNextBatch?: boolean;
  sendNotifications?: boolean;
  visibleInBooking?: boolean;
  enrollmentDeadline?: string | null;
  status?: ProgramStatus;
  /** Only accepted by createProgramFull — ignored by plain createProgram. */
  batches?: DraftProgramBatch[];
}

export interface UpdateProgramInput extends Partial<Omit<CreateProgramInput, "facilityId" | "batches" | "status">> {
  programId: string;
  status?: ProgramStatus | null;
}

export interface ProgramOption {
  id: string;
  name: string;
  defaultCapacity: number;
  defaultDurationMinutes: number;
  defaultPriceMinor: number | null;
  isMembershipIncluded: boolean;
  sessionCount: number | null;
}

// ── Sessions ───────────────────────────────────────────────────────────────
export interface SessionRow {
  id: string;
  programId: string | null;
  /** The program's name, or the session's own `title` for a program-less (Coach Scheduler) session. */
  programName: string;
  coachId: string;
  coachName: string;
  courtId: string;
  courtName: string;
  startAt: string;
  endAt: string;
  capacity: number;
  enrolledCount: number;
  status: SessionStatus;
  sessionType: ProgramType;
  /** The batch this session belongs to (null for a one-off session), so a page can name it instead of the program (migration 0214). */
  batchId?: string | null;
  batchName?: string | null;
}

/** One entry on the Sessions page: a batch with its timings (migration 0212). */
export interface SessionBatch {
  batchId: string;
  batchName: string;
  programId: string;
  programName: string;
  daysOfWeek: number[];
  startTime: string;
  endTime: string;
  courtId: string;
  courtName: string;
  coachId: string | null;
  coachName: string | null;
  programStartDate: string | null;
  programEndDate: string | null;
  programStatus: ProgramStatus;
  upcomingCount: number;
  totalCount: number;
}

/** A started session the coach still has to mark Completed or Skipped (migration 0217). */
export interface PendingSession {
  id: string;
  programId: string | null;
  programName: string;
  batchId: string | null;
  batchName: string | null;
  startAt: string;
  endAt: string;
  enrolledCount: number;
  status: SessionStatus;
}

export interface SessionPage {
  sessions: SessionRow[];
  totalCount: number;
}

export interface SessionFilters {
  from?: string | null;
  to?: string | null;
  coachId?: string | null;
  programId?: string | null;
  courtId?: string | null;
  status?: SessionStatus | null;
  /** The sports in view (the top bar's selection); null/omitted = All Sports. */
  sportIds?: string[] | null;
}

export interface SessionStudent {
  enrollmentId: string;
  memberId: string;
  name: string;
  phone: string | null;
  status: "ENROLLED" | "REMOVED";
  enrollmentStatus: EnrollmentStatus;
}

export interface SessionDetail {
  id: string;
  facilityId: string;
  programId: string | null;
  programName: string;
  programLevel: string;
  coachId: string;
  coachName: string;
  courtId: string;
  courtName: string;
  startAt: string;
  endAt: string;
  capacity: number;
  status: SessionStatus;
  notes: string | null;
  objective: string | null;
  objectiveResult: string | null;
  completedAt: string | null;
  cancelReason: string | null;
  title: string | null;
  description: string | null;
  sessionType: ProgramType;
  facilitySportId: string | null;
  pricePerStudentMinor: number | null;
  visibleForBooking: boolean;
  sendNotification: boolean;
  allowWaitlist: boolean;
  enrolledCount: number;
  students: SessionStudent[];
  progressNotes:
    | {
        id: string;
        memberName: string;
        skillOrGoal: string | null;
        note: string;
        progressStatus: ProgressStatus;
        createdAt: string;
      }[]
    | null;
  events: { id: string; event: string; summary: string; actorName: string | null; createdAt: string }[];
}

export interface CreateSessionInput {
  facilityId: string;
  /** Omitted for a standalone Coach Scheduler session — no coaching program owns it. */
  programId?: string | null;
  coachId: string;
  courtId: string;
  startAt: string;
  endAt: string;
  capacity?: number | null;
  notes?: string | null;
  objective?: string | null;
  status?: "SCHEDULED" | "CONFIRMED";
  autoEnroll?: boolean;
  title?: string | null;
  description?: string | null;
  level?: string | null;
  facilitySportId?: string | null;
  sessionType?: ProgramType;
  pricePerStudentMinor?: number | null;
  visibleForBooking?: boolean;
  sendNotification?: boolean;
  allowWaitlist?: boolean;
}

export interface RescheduleSessionInput {
  sessionId: string;
  coachId?: string | null;
  courtId?: string | null;
  startAt?: string | null;
  endAt?: string | null;
  capacity?: number | null;
  notes?: string | null;
  objective?: string | null;
}

// ── Enrollments ────────────────────────────────────────────────────────────
export interface EnrollmentRow {
  id: string;
  memberId: string;
  studentName: string;
  studentPhone: string | null;
  studentAge: number | null;
  programId: string;
  programName: string;
  programLevel: string;
  coachId: string | null;
  coachName: string | null;
  coachAvatarUrl: string | null;
  batchId: string | null;
  batchName: string | null;
  startDate: string;
  endDate: string | null;
  sessionsTotal: number | null;
  priceMinor: number;
  paidMinor: number;
  status: EnrollmentStatus;
  paymentStatus: EnrollmentPaymentStatus;
}

export interface EnrollmentPage {
  enrollments: EnrollmentRow[];
  totalCount: number;
}

export interface EnrollmentFilters {
  search?: string | null;
  programId?: string | null;
  /** `"NOT_ACTIVE"` groups every non-ACTIVE status — the "Inactive" tab. */
  status?: EnrollmentStatus | "NOT_ACTIVE" | null;
  coachId?: string | null;
  level?: string | null;
  /** The sports in view (the top bar's selection); null/omitted = All Sports. */
  sportIds?: string[] | null;
}

export interface EnrollmentDetail {
  id: string;
  facilityId: string;
  memberId: string;
  studentName: string;
  studentPhone: string | null;
  studentEmail: string | null;
  programId: string;
  programName: string;
  programLevel: string;
  coachId: string | null;
  coachName: string | null;
  batchId: string | null;
  batchName: string | null;
  startDate: string;
  endDate: string | null;
  sessionsTotal: number | null;
  priceMinor: number;
  paidMinor: number;
  outstandingMinor: number;
  pricingType: PricingType;
  status: EnrollmentStatus;
  notes: string | null;
  cancelReason: string | null;
  createdAt: string;
  sessions: {
    id: string;
    startAt: string;
    endAt: string;
    programName: string;
    courtName: string;
    status: SessionStatus;
    /** Whether the student came: ENROLLED (on the roster) or NOT_JOINED (marked absent; one more session was added). */
    attendance?: "ENROLLED" | "NOT_JOINED";
  }[];
  /** Sessions added to this student because they missed one (or a session was skipped). */
  extraSessions?: number;
  payments: { id: string; amountMinor: number; paidAt: string; method: string | null; reference: string | null }[];
  progressNotes:
    | {
        id: string;
        skillOrGoal: string | null;
        note: string;
        progressStatus: ProgressStatus;
        coachName: string | null;
        sessionId: string | null;
        createdAt: string;
      }[]
    | null;
}

export interface CreateEnrollmentInput {
  facilityId: string;
  memberId: string;
  programId: string;
  coachId?: string | null;
  batchId?: string | null;
  startDate?: string | null;
  endDate?: string | null;
  sessionsTotal?: number | null;
  priceMinor?: number | null;
  pricingType?: PricingType | null;
  notes?: string | null;
}

export interface UpdateEnrollmentInput {
  enrollmentId: string;
  coachId?: string | null;
  startDate?: string | null;
  endDate?: string | null;
  sessionsTotal?: number | null;
  priceMinor?: number | null;
  notes?: string | null;
}

// ── Reports ────────────────────────────────────────────────────────────────
export interface CoachingReports {
  kpis: {
    activeStudents: number;
    activePrograms: number;
    sessionsInRange: number;
    completedSessionsInRange: number;
    coachingRevenueMinor: number;
    avgCapacityUtilization: number;
  };
  programPerformance: {
    programId: string;
    programName: string;
    activeStudents: number;
    sessions: number;
    capacityUtilization: number;
    revenueMinor: number;
  }[];
  coachUtilization: {
    coachId: string;
    coachName: string;
    scheduledHours: number;
    weeklyAvailableHours: number;
    sessions: number;
  }[];
  studentGrowth: { month: string; monthKey: string; students: number }[];
}

export interface CoachingEvent {
  id: string;
  event: string;
  summary: string;
  actorName: string | null;
  detail: Record<string, unknown>;
  createdAt: string;
}

// ── Online billing (Razorpay link / subscription behind an enrollment) ─────
export type BillingKind = "PAYMENT_LINK" | "SUBSCRIPTION";
export type BillingStatus = "CREATED" | "AUTHENTICATED" | "ACTIVE" | "PENDING" | "HALTED" | "PAID" | "CANCELLED" | "COMPLETED" | "EXPIRED";

export interface EnrollmentBilling {
  kind: BillingKind;
  status: BillingStatus;
  /** One charge — the whole fee for a link, the per-month fee for a subscription. */
  amountMinor: number;
  totalCycles: number;
  chargeCount: number;
  shortUrl: string | null;
  currentEnd: string | null;
}

/** What the create-coaching-enrollment-billing function returns. */
export interface EnrollmentBillingLink {
  kind: BillingKind;
  shortUrl: string | null;
  status: BillingStatus;
  amountMinor?: number;
  cycles?: number;
}

/** The Students page's four cards, computed in the database (migration 0123). Money in minor units. */
/** The Students page numbers for a coach login: their own students and batches only (migration 0215). */
export interface CoachStudentStats {
  totalStudents: number;
  activeStudents: number;
  activeBatches: number;
  completedBatches: number;
}

export interface StudentCardStats {
  /** Unique students with any enrollment — not enrollment rows. */
  totalStudents: number;
  /** Unique students with an active enrollment. */
  enrolledStudents: number;
  /** Confirmed coaching payments this month. */
  revenueMinor: number;
  /** Still owed on enrollments (fee minus confirmed payments). */
  pendingMinor: number;
}
