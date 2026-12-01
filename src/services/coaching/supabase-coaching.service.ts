"use client";

import type { SupabaseClient } from "@supabase/supabase-js";
import { createClient } from "@/lib/supabase/client";
import { todaysActiveCount } from "@/features/coaching/active-sessions";
import { ServiceError } from "@/services/shared/service-error";
import { validateCertificateFile } from "@/features/coaching/coach-onboarding-validation";
import type { Database } from "@/types/database.types";
import type {
  ActiveBatchWithStudents,
  CoachAvailabilityWindow,
  CoachCandidate,
  CoachDetail,
  CoachFilters,
  CoachInput,
  CoachLegalAgreements,
  CoachOnboarding,
  CoachOnboardingData,
  CoachOnboardingDraft,
  CoachOption,
  CoachStudentStats,
  CoachPage,
  CoachSort,
  CoachingEvent,
  CoachingInsights,
  CoachingOverview,
  StudentCardStats,
  CoachingReports,
  CreateEnrollmentInput,
  CreateProgramInput,
  CreateSessionInput,
  EnrollmentBilling,
  EnrollmentBillingLink,
  EnrollmentDetail,
  EnrollmentFilters,
  EnrollmentPage,
  ProgramBatch,
  ProgramDetail,
  ProgramInsights,
  ProgramOption,
  ProgramPage,
  ProgramRow,
  RescheduleSessionInput,
  SessionDetail,
  SessionFilters,
  PendingSession,
  ProgramStatus,
  ProgramType,
  SessionBatch,
  SessionPage,
  SessionStatus,
  UpdateEnrollmentInput,
  UpdateProgramInput,
} from "@/features/coaching/types";

function mapError(error: unknown): ServiceError {
  console.error("[coaching-service] request failed", error);
  const message = (error as { message?: string } | null)?.message ?? "";
  const code = (error as { code?: string } | null)?.code ?? "";
  if (code === "42501" || /permission/i.test(message)) {
    return new ServiceError("COACHING_ACCESS_DENIED", message || undefined);
  }
  if (code === "23505" || /already (exists|has|enrolled)/i.test(message)) {
    return new ServiceError("COACHING_DUPLICATE", message || undefined);
  }
  if (code === "P0002" || /not found/i.test(message)) {
    return new ServiceError("COACHING_NOT_FOUND", message || undefined);
  }
  // Slot conflicts / capacity / availability — the RPC raises a plain,
  // user-safe message. Surface it verbatim.
  if (
    /already (booked|has a session|uses this court)|not available|under maintenance|reserved for|is full|operating hours/i.test(
      message,
    )
  ) {
    return new ServiceError("COACHING_CONFLICT", message);
  }
  if (message) return new ServiceError("COACHING_RULE_ERROR", message);
  return new ServiceError("COACHING_DATA_ERROR");
}

/** An Edge Function's non-2xx body is { error: "<user-safe message>" } — surface it rather than a generic failure. */
async function functionErrorMessage(error: unknown, fallback: string): Promise<string> {
  try {
    const res = (error as { context?: Response } | null)?.context;
    if (res && typeof res.json === "function") {
      const body = (await res.json()) as { error?: string };
      if (body?.error) return body.error;
    }
  } catch {
    // body already consumed / not JSON — fall through to the fallback
  }
  return fallback;
}

/** The sports list the database functions take: null (All Sports) unless a real subset is given. */
const sportArg = (ids?: string[] | null): string[] | null => (ids && ids.length > 0 ? ids : null);

export class SupabaseCoachingService {
  private readonly supabase: SupabaseClient<Database>;

  constructor(client?: SupabaseClient<Database>) {
    this.supabase = client ?? createClient();
  }

  // ── Overview / reports ───────────────────────────────────────────────────
  async getOverview(facilityId: string, sportIds?: string[] | null): Promise<CoachingOverview> {
    const { data, error } = await this.supabase.rpc("get_coaching_overview", { p_facility_id: facilityId, p_facility_sport_ids: sportArg(sportIds) } as never);
    if (error || !data) throw mapError(error);
    const overview = data as unknown as CoachingOverview;

    // Active Sessions is the current day's session count, taken from the session list so it follows the
    // same rules as the Sessions page.
    try {
      const start = new Date();
      start.setHours(0, 0, 0, 0);
      const end = new Date(start);
      end.setDate(end.getDate() + 1);
      const today = await this.listSessions({ facilityId, filters: { from: start.toISOString(), to: end.toISOString(), sportIds }, limit: 500 });
      overview.kpis.activeSessions = todaysActiveCount(today.sessions);
    } catch {
      overview.kpis.activeSessions = 0;
    }

    // Overall revenue (migration 0115). A missing function leaves it undefined — the page shows a dash
    // rather than passing off this month's figure as the total.
    try {
      const { data: total, error: totalError } = await this.supabase.rpc("get_coaching_total_revenue", { p_facility_id: facilityId, p_facility_sport_ids: sportArg(sportIds) } as never);
      if (!totalError && total !== null && total !== undefined) overview.kpis.revenueTotalMinor = Number(total);
    } catch {
      // leave it undefined
    }
    // Total Coaches + this month's Coaching Expense (migration 0121). Missing leaves both undefined (a dash).
    try {
      const { data: stats, error: statsError } = await this.supabase.rpc("get_coaching_card_stats" as never, { p_facility_id: facilityId, p_facility_sport_ids: sportArg(sportIds) } as never);
      if (!statsError && stats) {
        const j = stats as unknown as { totalCoaches?: number; coachingExpenseMinor?: number };
        overview.kpis.totalCoaches = Number(j.totalCoaches ?? 0);
        overview.kpis.coachingExpenseMinor = Number(j.coachingExpenseMinor ?? 0);
      }
    } catch {
      // leave both undefined
    }
    return overview;
  }

  /** The Coaching Insights panel's own Last 30/60/90 Days figures — independent of the KPI row's
   *  fixed calendar-month numbers above it. */
  async getInsights(facilityId: string, days: 30 | 60 | 90, sportIds?: string[] | null): Promise<CoachingInsights> {
    const { data, error } = await this.supabase.rpc("get_coaching_insights", { p_facility_id: facilityId, p_days: days, p_facility_sport_ids: sportArg(sportIds) } as never);
    if (error || !data) throw mapError(error);
    return data as unknown as CoachingInsights;
  }

  async getReports(input: {
    facilityId: string;
    preset?: string | null;
    startDate?: string | null;
    endDate?: string | null;
    sportIds?: string[] | null;
  }): Promise<CoachingReports> {
    const { data, error } = await this.supabase.rpc("get_coaching_reports", {
      p_facility_id: input.facilityId,
      p_preset: input.preset ?? null,
      p_start_date: input.startDate ?? null,
      p_end_date: input.endDate ?? null,
      p_facility_sport_ids: sportArg(input.sportIds),
    } as never);
    if (error || !data) throw mapError(error);
    return data as unknown as CoachingReports;
  }

  async listEvents(input: { facilityId: string; event?: string | null; limit?: number; offset?: number }): Promise<{
    events: CoachingEvent[];
    totalCount: number;
  }> {
    const { data, error } = await this.supabase.rpc("list_coaching_events", {
      p_facility_id: input.facilityId,
      p_event: input.event ?? null,
      p_limit: input.limit ?? 30,
      p_offset: input.offset ?? 0,
    });
    if (error) throw mapError(error);
    return {
      events: (data ?? []).map((e) => ({
        id: e.id,
        event: e.event,
        summary: e.summary,
        actorName: e.actor_name,
        detail: e.detail,
        createdAt: e.created_at,
      })),
      totalCount: data?.[0]?.total_count ?? 0,
    };
  }

  // ── Coaches ──────────────────────────────────────────────────────────────
  async listCoaches(input: {
    facilityId: string;
    filters?: CoachFilters;
    sort?: CoachSort;
    limit?: number;
    offset?: number;
  }): Promise<CoachPage> {
    const f = input.filters ?? {};
    const { data, error } = await this.supabase.rpc("list_coaches", {
      p_facility_id: input.facilityId,
      p_search: f.search?.trim() || null,
      p_status: f.status ?? null,
      p_specialization: f.specialization?.trim() || null,
      p_limit: input.limit ?? 20,
      p_offset: input.offset ?? 0,
      p_sport_id: f.sportId ?? null,
      p_sort: input.sort ?? "name_asc",
      p_facility_sport_ids: sportArg(f.sportIds),
    } as never);
    if (error) throw mapError(error);
    return {
      coaches: (data ?? []).map((r) => ({
        id: r.id,
        userId: r.user_id,
        fullName: r.full_name,
        email: r.email,
        phone: r.phone,
        avatarUrl: r.avatar_url,
        specialization: r.specialization,
        experienceYears: r.experience_years,
        status: r.status,
        expertiseLevels: r.expertise_levels ?? [],
        rating: r.rating,
        sports: (r.sports as { id: string; name: string }[] | null) ?? [],
        programCount: r.program_count,
        sessionCount: r.session_count,
        studentCount: r.student_count,
      })),
      totalCount: data?.[0]?.total_count ?? 0,
    };
  }

  async getCoach(coachId: string): Promise<CoachDetail> {
    const { data, error } = await this.supabase.rpc("get_coach", { p_coach_id: coachId });
    if (error || !data) throw mapError(error);
    return data as unknown as CoachDetail;
  }

  async listCoachCandidates(facilityId: string): Promise<CoachCandidate[]> {
    const { data, error } = await this.supabase.rpc("list_coach_candidates", { p_facility_id: facilityId });
    if (error) throw mapError(error);
    return (data ?? []).map((r) => ({
      userId: r.user_id,
      fullName: r.full_name,
      email: r.email,
      phone: r.phone,
      avatarUrl: r.avatar_url,
      title: r.title,
    }));
  }

  async listCoachOptions(facilityId: string): Promise<CoachOption[]> {
    const { data, error } = await this.supabase.rpc("list_coach_options", { p_facility_id: facilityId });
    if (error) throw mapError(error);
    return (data ?? []).map((r) => ({ id: r.id, name: r.name, specialization: r.specialization }));
  }

  async addCoach(facilityId: string, userId: string, input: CoachInput): Promise<string> {
    const { data, error } = await this.supabase.rpc("add_coach", {
      p_facility_id: facilityId,
      p_user_id: userId,
      p_specialization: input.specialization ?? null,
      p_experience_years: input.experienceYears ?? null,
      p_certifications: input.certifications ?? null,
      p_bio: input.bio ?? null,
      p_hourly_rate_minor: input.hourlyRateMinor ?? null,
      p_status: input.status ?? "ACTIVE",
      p_joined_on: input.joinedOn ?? null,
      p_sport_ids: input.sportIds ?? null,
      p_expertise_levels: input.expertiseLevels ?? null,
      p_default_session_duration_minutes: input.defaultSessionDurationMinutes ?? null,
      p_date_of_birth: input.dateOfBirth ?? null,
    });
    if (error || !data) throw mapError(error);
    return data.id;
  }

  // ── Coach onboarding (5-step Add Coach) ───────────────────────────────────
  async startCoachOnboarding(
    facilityId: string,
    userId: string,
    identity: Pick<CoachOnboardingData, "displayName" | "location" | "timezone" | "languages" | "shortBio"> & { dateOfBirth: string | null },
  ): Promise<string> {
    const { data, error } = await this.supabase.rpc("start_coach_onboarding", {
      p_facility_id: facilityId,
      p_user_id: userId,
      p_data: identity,
    });
    if (error || !data) throw mapError(error);
    return data as string;
  }

  async saveCoachOnboardingStep(coachId: string, step: 1 | 2 | 3 | 4, data: Record<string, unknown>): Promise<void> {
    const { error } = await this.supabase.rpc("save_coach_onboarding_step", { p_coach_id: coachId, p_step: step, p_data: data });
    if (error) throw mapError(error);
  }

  async getCoachOnboarding(coachId: string): Promise<CoachOnboarding> {
    const { data, error } = await this.supabase.rpc("get_coach_onboarding", { p_coach_id: coachId });
    if (error || !data) throw mapError(error);
    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    const g = data as any;
    const id = g.identity ?? {};
    const ex = g.expertise ?? {};
    const sv = g.services ?? {};
    return {
      coachId: g.coachId,
      userId: g.userId,
      currentStep: g.currentStep,
      stepsDone: g.stepsDone ?? [],
      onboardingStatus: g.onboardingStatus,
      payoutStatus: g.payoutStatus,
      canManagePayouts: Boolean(g.canManagePayouts),
      data: {
        displayName: id.displayName ?? "",
        location: id.location ?? "",
        timezone: id.timezone ?? "Asia/Kolkata",
        languages: id.languages ?? [],
        shortBio: id.shortBio ?? "",
        dateOfBirth: id.dateOfBirth ?? null,
        niche: ex.niche ?? "",
        subSpecialties: ex.subSpecialties ?? [],
        experienceYears: ex.experienceYears ?? null,
        targetAudience: ex.targetAudience ?? [],
        methodology: ex.methodology ?? "",
        certificates: ex.certificates ?? [],
        sportIds: ex.sportIds ?? [],
        expertiseLevels: ex.expertiseLevels ?? [],
        sessionFormats: sv.sessionFormats ?? [],
        sessionDurations: sv.sessionDurations ?? [],
        defaultSessionDurationMinutes: sv.defaultSessionDurationMinutes ?? null,
        perSessionRateMinor: sv.perSessionRateMinor ?? null,
        weeklyRateMinor: sv.weeklyRateMinor ?? null,
        monthlyRateMinor: sv.monthlyRateMinor ?? null,
        availability: sv.availability ?? [],
      },
      payout: g.payout ?? null,
    };
  }

  async completeCoachOnboarding(coachId: string, legal: CoachLegalAgreements): Promise<void> {
    const { error } = await this.supabase.rpc("complete_coach_onboarding", { p_coach_id: coachId, p_legal: legal });
    if (error) throw mapError(error);
  }

  async listCoachOnboardingDrafts(facilityId: string): Promise<CoachOnboardingDraft[]> {
    const { data, error } = await this.supabase.rpc("list_coach_onboarding_drafts", { p_facility_id: facilityId });
    if (error) throw mapError(error);
    return (data ?? []).map((r) => ({ coachId: r.coach_id, fullName: r.full_name, currentStep: r.current_step }));
  }

  /** Uploads a certificate into the private coach-credentials bucket and returns its storage path. */
  async uploadCoachCertificate(facilityId: string, coachId: string, file: File): Promise<string> {
    const problem = validateCertificateFile(file);
    if (problem) throw new ServiceError("COACHING_DATA_ERROR", problem);
    const path = `${facilityId}/${coachId}/${crypto.randomUUID()}-${file.name.replace(/[^A-Za-z0-9._-]/g, "_")}`;
    const { error } = await this.supabase.storage.from("coach-credentials").upload(path, file, { contentType: file.type });
    if (error) throw new ServiceError("COACHING_DATA_ERROR", "Could not upload this certificate. Please try again.");
    return path;
  }

  async updateCoach(coachId: string, input: CoachInput): Promise<void> {
    const { error } = await this.supabase.rpc("update_coach", {
      p_coach_id: coachId,
      p_specialization: input.specialization ?? null,
      p_experience_years: input.experienceYears ?? null,
      p_certifications: input.certifications ?? null,
      p_bio: input.bio ?? null,
      p_hourly_rate_minor: input.hourlyRateMinor ?? null,
      p_status: input.status ?? null,
      p_joined_on: input.joinedOn ?? null,
      p_sport_ids: input.sportIds ?? null,
      p_expertise_levels: input.expertiseLevels ?? null,
      p_default_session_duration_minutes: input.defaultSessionDurationMinutes ?? null,
      p_date_of_birth: input.dateOfBirth ?? null,
      p_rating: input.rating ?? null,
    });
    if (error) throw mapError(error);
  }

  async setCoachAvailability(coachId: string, windows: CoachAvailabilityWindow[]): Promise<void> {
    const { error } = await this.supabase.rpc("set_coach_availability", {
      p_coach_id: coachId,
      p_windows: windows.map((w) => ({ dayOfWeek: w.dayOfWeek, startTime: w.startTime, endTime: w.endTime })),
    });
    if (error) throw mapError(error);
  }

  async setCoachAvailabilityException(input: {
    coachId: string;
    date: string;
    isAvailable: boolean;
    startTime?: string | null;
    endTime?: string | null;
    reason?: string | null;
  }): Promise<void> {
    const { error } = await this.supabase.rpc("set_coach_availability_exception", {
      p_coach_id: input.coachId,
      p_exception_date: input.date,
      p_is_available: input.isAvailable,
      p_start_time: input.startTime ?? null,
      p_end_time: input.endTime ?? null,
      p_reason: input.reason ?? null,
    });
    if (error) throw mapError(error);
  }

  async deleteCoachAvailabilityException(exceptionId: string): Promise<void> {
    const { error } = await this.supabase.rpc("delete_coach_availability_exception", { p_exception_id: exceptionId });
    if (error) throw mapError(error);
  }

  // ── Programs ─────────────────────────────────────────────────────────────
  async listPrograms(input: {
    facilityId: string;
    filters?: {
      search?: string | null;
      status?: ProgramPage["programs"][number]["status"] | null;
      facilitySportId?: string | null;
      programType?: ProgramRow["programType"] | null;
      level?: string | null;
      /** The sports in view (the top bar's selection); null/omitted = All Sports. */
      sportIds?: string[] | null;
    };
    limit?: number;
    offset?: number;
  }): Promise<ProgramPage> {
    const f = input.filters ?? {};
    const { data, error } = await this.supabase.rpc("list_coaching_programs", {
      p_facility_id: input.facilityId,
      p_search: f.search?.trim() || null,
      p_status: f.status ?? null,
      p_limit: input.limit ?? 20,
      p_offset: input.offset ?? 0,
      p_facility_sport_id: f.facilitySportId ?? null,
      p_program_type: f.programType ?? null,
      p_level: f.level ?? null,
      p_facility_sport_ids: sportArg(f.sportIds),
    } as never);
    if (error) throw mapError(error);
    return {
      programs: (data ?? []).map((r) => ({
        id: r.id,
        name: r.name,
        level: r.level,
        ageGroup: r.age_group,
        category: r.category,
        defaultDurationMinutes: r.default_duration_minutes,
        defaultCapacity: r.default_capacity,
        sessionCount: r.session_count,
        defaultPriceMinor: r.default_price_minor,
        isMembershipIncluded: r.is_membership_included,
        status: r.status,
        imageUrl: r.image_url,
        programType: r.program_type,
        sessionsPerWeek: r.sports_per_week,
        studentCount: r.student_count,
        scheduledSessionCount: r.scheduled_session_count,
        batchCount: r.batch_count,
        facilitySportId: r.facility_sport_id,
        startDate: r.start_date,
        endDate: r.end_date,
      })),
      totalCount: data?.[0]?.total_count ?? 0,
    };
  }

  /** Students page cards (migration 0123). Throws when the function is missing so the page can show dashes. */
  async getStudentCardStats(facilityId: string, sportIds?: string[] | null): Promise<StudentCardStats> {
    const { data, error } = await this.supabase.rpc("get_student_card_stats" as never, { p_facility_id: facilityId, p_facility_sport_ids: sportArg(sportIds) } as never);
    if (error || !data) throw mapError(error);
    const j = data as unknown as StudentCardStats;
    return {
      totalStudents: Number(j.totalStudents ?? 0),
      enrolledStudents: Number(j.enrolledStudents ?? 0),
      revenueMinor: Number(j.revenueMinor ?? 0),
      pendingMinor: Number(j.pendingMinor ?? 0),
    };
  }

  /** A coach login's Students-page numbers (migration 0215). */
  async getCoachStudentStats(facilityId: string): Promise<CoachStudentStats> {
    const { data, error } = await this.supabase.rpc("get_coach_student_stats" as never, { p_facility_id: facilityId } as never);
    if (error || !data) throw mapError(error);
    const j = data as unknown as CoachStudentStats;
    return {
      totalStudents: Number(j.totalStudents ?? 0),
      activeStudents: Number(j.activeStudents ?? 0),
      activeBatches: Number(j.activeBatches ?? 0),
      completedBatches: Number(j.completedBatches ?? 0),
    };
  }

  async getProgramInsights(facilityId: string, sportIds?: string[] | null): Promise<ProgramInsights> {
    const { data, error } = await this.supabase.rpc("get_program_insights", { p_facility_id: facilityId, p_facility_sport_ids: sportArg(sportIds) } as never);
    if (error || !data) throw mapError(error);
    const insights = data as unknown as ProgramInsights;
    // Active Programs + Available Seats (migration 0122). A missing function leaves both undefined (a dash).
    try {
      const { data: stats, error: statsError } = await this.supabase.rpc("get_program_card_stats" as never, { p_facility_id: facilityId, p_facility_sport_ids: sportArg(sportIds) } as never);
      if (!statsError && stats) {
        const j = stats as unknown as { activePrograms?: number; availableSeats?: number };
        insights.activePrograms = Number(j.activePrograms ?? 0);
        insights.availableSeats = Number(j.availableSeats ?? 0);
      }
    } catch {
      // leave both undefined
    }
    return insights;
  }

  async getProgram(programId: string): Promise<ProgramDetail> {
    const { data, error } = await this.supabase.rpc("get_coaching_program", { p_program_id: programId });
    if (error || !data) throw mapError(error);
    // get_coaching_program predates fee_type (0110) — read it straight from the row so that RPC's
    // many-field payload does not have to be re-declared.
    const { data: fee } = await this.supabase.from("coaching_programs").select("fee_type").eq("id", programId).maybeSingle();
    return { ...(data as unknown as ProgramDetail), feeType: fee?.fee_type ?? "ONE_TIME" };
  }

  /** Monthly charges between an enrollment start and a program end — computed by the database so the
   *  total shown here always equals what the enrollment trigger stores (see coaching_billing_cycles). */
  async getBillingCycles(startDate: string, endDate: string | null): Promise<number> {
    const { data, error } = await this.supabase.rpc("coaching_billing_cycles", { p_start: startDate, p_end: endDate });
    if (error || typeof data !== "number") throw mapError(error);
    return data;
  }

  async setProgramFeeType(programId: string, feeType: "ONE_TIME" | "MONTHLY"): Promise<void> {
    const { error } = await this.supabase.rpc("set_coaching_program_fee_type", { p_program_id: programId, p_fee_type: feeType });
    if (error) throw mapError(error);
  }

  async listProgramOptions(facilityId: string): Promise<ProgramOption[]> {
    const { data, error } = await this.supabase.rpc("list_coaching_program_options", { p_facility_id: facilityId });
    if (error) throw mapError(error);
    return (data ?? []).map((r) => ({
      id: r.id,
      name: r.name,
      defaultCapacity: r.default_capacity,
      defaultDurationMinutes: r.default_duration_minutes,
      defaultPriceMinor: r.default_price_minor,
      isMembershipIncluded: r.is_membership_included,
      sessionCount: r.session_count,
    }));
  }

  private programCreateArgs(input: CreateProgramInput) {
    return {
      p_facility_id: input.facilityId,
      p_name: input.name,
      p_level: input.level ?? "All Levels",
      p_age_group: input.ageGroup ?? "All Ages",
      p_category: input.category ?? "General",
      p_description: input.description ?? null,
      p_facility_sport_id: input.facilitySportId ?? null,
      p_default_duration_minutes: input.defaultDurationMinutes ?? 60,
      p_default_capacity: input.defaultCapacity ?? 1,
      p_session_count: input.sessionCount ?? null,
      p_default_price_minor: input.defaultPriceMinor ?? null,
      p_is_membership_included: input.isMembershipIncluded ?? false,
      p_image_url: input.imageUrl ?? null,
      p_program_type: input.programType ?? "GROUP",
      p_min_capacity: input.minCapacity ?? null,
      p_program_structure: input.programStructure ?? [],
      p_session_format: input.sessionFormat ?? null,
      p_sessions_per_week: input.sessionsPerWeek ?? null,
      p_start_date: input.startDate ?? null,
      p_end_date: input.endDate ?? null,
      p_payment_mode: input.paymentMode ?? "OFFLINE",
      p_early_bird_discount_minor: input.earlyBirdDiscountMinor ?? null,
      p_discount_valid_till: input.discountValidTill ?? null,
      p_tax_percent: input.taxPercent ?? null,
      p_payment_notes: input.paymentNotes ?? null,
      p_allow_waitlist: input.allowWaitlist ?? true,
      p_allow_trial_session: input.allowTrialSession ?? false,
      p_auto_enroll_next_batch: input.autoEnrollNextBatch ?? false,
      p_send_notifications: input.sendNotifications ?? true,
      p_visible_in_booking: input.visibleInBooking ?? false,
      p_enrollment_deadline: input.enrollmentDeadline ?? null,
      p_status: input.status ?? "ACTIVE",
    };
  }

  async createProgram(input: CreateProgramInput): Promise<string> {
    const { data, error } = await this.supabase.rpc("create_coaching_program", this.programCreateArgs(input));
    if (error || !data) throw mapError(error);
    return data.id;
  }

  /** Program + its initial batches, atomically — the wizard's "Create Program" submit. */
  async createProgramFull(input: CreateProgramInput): Promise<string> {
    const { data, error } = await this.supabase.rpc("create_coaching_program_full", {
      ...this.programCreateArgs(input),
      p_batches: (input.batches ?? []).map((b) => ({
        courtId: b.courtId,
        coachId: b.coachId ?? null,
        name: b.name,
        daysOfWeek: b.daysOfWeek,
        startTime: b.startTime,
        endTime: b.endTime,
        capacity: b.capacity,
      })),
    });
    if (error || !data) throw mapError(error);
    if (input.feeType && input.feeType !== "ONE_TIME") await this.setProgramFeeType(data.id, input.feeType);
    return data.id;
  }

  async updateProgram(input: UpdateProgramInput): Promise<void> {
    const { error } = await this.supabase.rpc("update_coaching_program", {
      p_program_id: input.programId,
      p_name: input.name ?? null,
      p_level: input.level ?? null,
      p_age_group: input.ageGroup ?? null,
      p_category: input.category ?? null,
      p_description: input.description ?? null,
      p_facility_sport_id: input.facilitySportId ?? null,
      p_default_duration_minutes: input.defaultDurationMinutes ?? null,
      p_default_capacity: input.defaultCapacity ?? null,
      p_session_count: input.sessionCount ?? null,
      p_default_price_minor: input.defaultPriceMinor ?? null,
      p_is_membership_included: input.isMembershipIncluded ?? null,
      p_status: input.status ?? null,
      p_image_url: input.imageUrl ?? null,
      p_program_type: input.programType ?? null,
      p_min_capacity: input.minCapacity ?? null,
      p_program_structure: input.programStructure ?? null,
      p_session_format: input.sessionFormat ?? null,
      p_sessions_per_week: input.sessionsPerWeek ?? null,
      p_start_date: input.startDate ?? null,
      p_end_date: input.endDate ?? null,
      p_payment_mode: input.paymentMode ?? null,
      p_early_bird_discount_minor: input.earlyBirdDiscountMinor ?? null,
      p_discount_valid_till: input.discountValidTill ?? null,
      p_tax_percent: input.taxPercent ?? null,
      p_payment_notes: input.paymentNotes ?? null,
      p_allow_waitlist: input.allowWaitlist ?? null,
      p_allow_trial_session: input.allowTrialSession ?? null,
      p_auto_enroll_next_batch: input.autoEnrollNextBatch ?? null,
      p_send_notifications: input.sendNotifications ?? null,
      p_visible_in_booking: input.visibleInBooking ?? null,
      p_enrollment_deadline: input.enrollmentDeadline ?? null,
    });
    if (error) throw mapError(error);
    if (input.feeType) await this.setProgramFeeType(input.programId, input.feeType);
  }

  async uploadProgramImage(file: File): Promise<string> {
    const { data: auth } = await this.supabase.auth.getUser();
    const uid = auth.user?.id;
    if (!uid) throw new ServiceError("COACHING_ACCESS_DENIED", "You must be signed in to upload a photo.");
    const path = `${uid}/${crypto.randomUUID()}-${file.name}`;
    const { error } = await this.supabase.storage.from("program-images").upload(path, file, { contentType: file.type });
    if (error) throw new ServiceError("COACHING_DATA_ERROR", "Could not upload this image. Please try again.");
    return this.supabase.storage.from("program-images").getPublicUrl(path).data.publicUrl;
  }

  // ── Program batches ──────────────────────────────────────────────────────
  async listProgramBatches(programId: string): Promise<ProgramBatch[]> {
    const { data, error } = await this.supabase.rpc("list_coaching_program_batches", { p_program_id: programId });
    if (error) throw mapError(error);
    return (data ?? []).map((r) => ({
      id: r.id,
      name: r.name,
      daysOfWeek: r.days_of_week,
      startTime: r.start_time,
      endTime: r.end_time,
      capacity: r.capacity,
      status: r.status as "ACTIVE" | "INACTIVE",
      courtId: r.court_id,
      courtName: r.court_name,
      coachId: r.coach_id,
      coachName: r.coach_name,
      enrolledCount: Number(r.enrolled_count),
    }));
  }

  async listActiveBatchesWithStudents(facilityId: string, sportIds?: string[] | null): Promise<ActiveBatchWithStudents[]> {
    const { data, error } = await this.supabase.rpc("list_active_coaching_batches_with_students", { p_facility_id: facilityId, p_facility_sport_ids: sportArg(sportIds) } as never);
    if (error) throw mapError(error);
    return (data ?? []).map((r) => ({
      id: r.id,
      programId: r.program_id,
      programName: r.program_name,
      batchName: r.batch_name,
      daysOfWeek: r.days_of_week,
      startTime: r.start_time,
      endTime: r.end_time,
      courtName: r.court_name,
      coachName: r.coach_name,
      enrolledCount: Number(r.enrolled_count),
      capacity: r.capacity,
    }));
  }

  async createProgramBatch(input: {
    programId: string;
    courtId: string;
    coachId?: string | null;
    name: string;
    daysOfWeek: number[];
    startTime: string;
    endTime: string;
    capacity: number;
  }): Promise<string> {
    const { data, error } = await this.supabase.rpc("create_coaching_program_batch", {
      p_program_id: input.programId,
      p_court_id: input.courtId,
      p_name: input.name,
      p_days_of_week: input.daysOfWeek,
      p_start_time: input.startTime,
      p_end_time: input.endTime,
      p_capacity: input.capacity,
      p_coach_id: input.coachId ?? null,
    });
    if (error || !data) throw mapError(error);
    return data.id;
  }

  async updateProgramBatch(input: {
    batchId: string;
    name?: string;
    courtId?: string;
    coachId?: string | null;
    daysOfWeek?: number[];
    startTime?: string;
    endTime?: string;
    capacity?: number;
    status?: "ACTIVE" | "INACTIVE";
  }): Promise<void> {
    const { error } = await this.supabase.rpc("update_coaching_program_batch", {
      p_batch_id: input.batchId,
      p_name: input.name ?? null,
      p_court_id: input.courtId ?? null,
      p_coach_id: input.coachId ?? null,
      p_days_of_week: input.daysOfWeek ?? null,
      p_start_time: input.startTime ?? null,
      p_end_time: input.endTime ?? null,
      p_capacity: input.capacity ?? null,
      p_status: input.status ?? null,
    });
    if (error) throw mapError(error);
  }

  /** Removes a student's enrollment while no payment has been received on it (migration 0127). */
  async deleteEnrollment(enrollmentId: string): Promise<void> {
    const { error } = await this.supabase.rpc("delete_coaching_enrollment", { p_enrollment_id: enrollmentId });
    if (error) throw mapError(error);
  }

  /** Removes a program nobody has joined (migration 0126); the database refuses one with any enrollment. */
  async deleteProgram(programId: string): Promise<void> {
    const { error } = await this.supabase.rpc("delete_coaching_program", { p_program_id: programId });
    if (error) throw mapError(error);
  }

  /**
   * Begins a program (migration 0212). When its start date is not today, pass useToday to move the start to today:
   * the end date and the sessions are then worked out again from today.
   */
  async startProgram(programId: string, useToday = false): Promise<void> {
    const { error } = await this.supabase.rpc("start_coaching_program" as never, { p_program_id: programId, p_use_today: useToday } as never);
    if (error) throw mapError(error);
  }

  /** Ends a program today: upcoming unrun sessions are cancelled (migration 0212). */
  async endProgram(programId: string): Promise<void> {
    const { error } = await this.supabase.rpc("end_coaching_program" as never, { p_program_id: programId } as never);
    if (error) throw mapError(error);
  }

  /** The Sessions page's entries: one per batch that has started (migration 0212). */
  async listSessionBatches(facilityId: string, sportIds?: string[] | null): Promise<SessionBatch[]> {
    const { data, error } = await this.supabase.rpc("list_coaching_session_batches" as never, { p_facility_id: facilityId, p_facility_sport_ids: sportArg(sportIds) } as never);
    if (error) throw mapError(error);
    return ((data ?? []) as unknown as Record<string, unknown>[]).map((r) => ({
      batchId: r.batch_id as string,
      batchName: r.batch_name as string,
      programId: r.program_id as string,
      programName: r.program_name as string,
      daysOfWeek: (r.days_of_week as number[]) ?? [],
      startTime: r.start_time as string,
      endTime: r.end_time as string,
      courtId: r.court_id as string,
      courtName: r.court_name as string,
      coachId: (r.coach_id as string | null) ?? null,
      coachName: (r.coach_name as string | null) ?? null,
      programStartDate: (r.program_start_date as string | null) ?? null,
      programEndDate: (r.program_end_date as string | null) ?? null,
      programStatus: r.program_status as ProgramStatus,
      upcomingCount: Number(r.upcoming_count ?? 0),
      totalCount: Number(r.total_count ?? 0),
    }));
  }

  /** One batch's sessions; with no batchId, the individual (program-less) Coach Scheduler sessions. */
  async listBatchSessions(input: { facilityId: string; batchId: string | null; status?: SessionStatus | null; sportIds?: string[] | null; limit?: number; offset?: number }): Promise<SessionPage> {
    const { data, error } = await this.supabase.rpc("list_coaching_batch_sessions" as never, {
      p_facility_id: input.facilityId,
      p_batch_id: input.batchId,
      p_status: input.status ?? null,
      p_limit: input.limit ?? 200,
      p_offset: input.offset ?? 0,
      p_facility_sport_ids: sportArg(input.sportIds),
    } as never);
    if (error) throw mapError(error);
    const rows = (data ?? []) as unknown as Record<string, unknown>[];
    return {
      sessions: rows.map((r) => ({
        id: r.id as string,
        programId: (r.program_id as string | null) ?? null,
        programName: r.program_name as string,
        coachId: r.coach_id as string,
        coachName: r.coach_name as string,
        courtId: r.court_id as string,
        courtName: r.court_name as string,
        startAt: r.start_at as string,
        endAt: r.end_at as string,
        capacity: Number(r.capacity),
        enrolledCount: Number(r.enrolled_count ?? 0),
        status: r.status as SessionStatus,
        sessionType: r.session_type as ProgramType,
      })),
      totalCount: Number(rows[0]?.total_count ?? 0),
    };
  }

  /** Marks a session that has started as Completed or Skipped (migration 0217). A skipped session gives every student on it one more session. */
  async markSession(sessionId: string, outcome: "COMPLETED" | "SKIPPED", note?: string | null): Promise<void> {
    const { error } = await this.supabase.rpc("mark_coaching_session" as never, { p_session_id: sessionId, p_outcome: outcome, p_note: note ?? null } as never);
    if (error) throw mapError(error);
  }

  /** The student did not come to that session: they are marked Not Joined and given one more session (their end date moves out). */
  async markStudentNotJoined(enrollmentId: string, sessionId: string): Promise<{ endDate: string | null }> {
    const { data, error } = await this.supabase.rpc("mark_student_not_joined" as never, { p_enrollment_id: enrollmentId, p_session_id: sessionId } as never);
    if (error) throw mapError(error);
    return { endDate: ((data as unknown as { endDate?: string | null } | null)?.endDate ?? null) as string | null };
  }

  /** The signed-in coach's started sessions that are still neither Completed nor Skipped. */
  async listCoachPendingSessions(facilityId: string): Promise<PendingSession[]> {
    const { data, error } = await this.supabase.rpc("list_coach_pending_sessions" as never, { p_facility_id: facilityId } as never);
    if (error) throw mapError(error);
    return ((data ?? []) as unknown as Record<string, unknown>[]).map((r) => ({
      id: r.id as string,
      programId: (r.program_id as string | null) ?? null,
      programName: (r.program_name as string | null) ?? "Coaching Session",
      batchId: (r.batch_id as string | null) ?? null,
      batchName: (r.batch_name as string | null) ?? null,
      startAt: r.start_at as string,
      endAt: r.end_at as string,
      enrolledCount: Number(r.enrolled_count ?? 0),
      status: r.status as SessionStatus,
    }));
  }

  async deleteProgramBatch(batchId: string): Promise<void> {
    const { error } = await this.supabase.rpc("delete_coaching_program_batch", { p_batch_id: batchId });
    if (error) throw mapError(error);
  }

  // ── Sessions ─────────────────────────────────────────────────────────────
  async listSessions(input: {
    facilityId: string;
    filters?: SessionFilters;
    limit?: number;
    offset?: number;
  }): Promise<SessionPage> {
    const f = input.filters ?? {};
    const { data, error } = await this.supabase.rpc("list_coaching_sessions", {
      p_facility_id: input.facilityId,
      p_from: f.from ?? null,
      p_to: f.to ?? null,
      p_coach_id: f.coachId ?? null,
      p_program_id: f.programId ?? null,
      p_court_id: f.courtId ?? null,
      p_status: f.status ?? null,
      p_limit: input.limit ?? 200,
      p_offset: input.offset ?? 0,
      p_facility_sport_ids: sportArg(f.sportIds),
    } as never);
    if (error) throw mapError(error);
    return {
      sessions: (data ?? []).map((r) => ({
        id: r.id,
        programId: r.program_id,
        programName: r.program_name,
        coachId: r.coach_id,
        coachName: r.coach_name,
        courtId: r.court_id,
        courtName: r.court_name,
        startAt: r.start_at,
        endAt: r.end_at,
        capacity: r.capacity,
        enrolledCount: r.enrolled_count,
        status: r.status,
        sessionType: r.session_type,
        batchId: (r as unknown as { batch_id?: string | null }).batch_id ?? null,
        batchName: (r as unknown as { batch_name?: string | null }).batch_name ?? null,
      })),
      totalCount: data?.[0]?.total_count ?? 0,
    };
  }

  async getSession(sessionId: string): Promise<SessionDetail> {
    const { data, error } = await this.supabase.rpc("get_coaching_session", { p_session_id: sessionId });
    if (error || !data) throw mapError(error);
    return data as unknown as SessionDetail;
  }

  async createSession(input: CreateSessionInput): Promise<string> {
    const { data, error } = await this.supabase.rpc("create_coaching_session", {
      p_facility_id: input.facilityId,
      p_program_id: input.programId ?? null,
      p_coach_id: input.coachId,
      p_court_id: input.courtId,
      p_start_at: input.startAt,
      p_end_at: input.endAt,
      p_capacity: input.capacity ?? null,
      p_notes: input.notes ?? null,
      p_objective: input.objective ?? null,
      p_status: input.status ?? "SCHEDULED",
      p_auto_enroll: input.autoEnroll ?? true,
      p_title: input.title ?? null,
      p_description: input.description ?? null,
      p_level: input.level ?? null,
      p_facility_sport_id: input.facilitySportId ?? null,
      p_session_type: input.sessionType ?? "GROUP",
      p_price_per_student_minor: input.pricePerStudentMinor ?? null,
      p_visible_for_booking: input.visibleForBooking ?? true,
      p_send_notification: input.sendNotification ?? true,
      p_allow_waitlist: input.allowWaitlist ?? false,
    });
    if (error || !data) throw mapError(error);
    return data.id;
  }

  async rescheduleSession(input: RescheduleSessionInput): Promise<void> {
    const { error } = await this.supabase.rpc("reschedule_coaching_session", {
      p_session_id: input.sessionId,
      p_coach_id: input.coachId ?? null,
      p_court_id: input.courtId ?? null,
      p_start_at: input.startAt ?? null,
      p_end_at: input.endAt ?? null,
      p_capacity: input.capacity ?? null,
      p_notes: input.notes ?? null,
      p_objective: input.objective ?? null,
    });
    if (error) throw mapError(error);
  }

  async setSessionStatus(sessionId: string, status: "CONFIRMED" | "IN_PROGRESS" | "COMPLETED"): Promise<void> {
    const { error } = await this.supabase.rpc("set_coaching_session_status", { p_session_id: sessionId, p_status: status });
    if (error) throw mapError(error);
  }

  async completeSession(sessionId: string, notes?: string | null, objectiveResult?: string | null): Promise<void> {
    const { error } = await this.supabase.rpc("complete_coaching_session", {
      p_session_id: sessionId,
      p_notes: notes ?? null,
      p_objective_result: objectiveResult ?? null,
    });
    if (error) throw mapError(error);
  }

  async cancelSession(sessionId: string, reason: string): Promise<void> {
    const { error } = await this.supabase.rpc("cancel_coaching_session", { p_session_id: sessionId, p_reason: reason });
    if (error) throw mapError(error);
  }

  async addSessionStudent(sessionId: string, enrollmentId: string): Promise<void> {
    const { error } = await this.supabase.rpc("add_session_student", {
      p_session_id: sessionId,
      p_enrollment_id: enrollmentId,
    });
    if (error) throw mapError(error);
  }

  async removeSessionStudent(sessionId: string, enrollmentId: string): Promise<void> {
    const { error } = await this.supabase.rpc("remove_session_student", {
      p_session_id: sessionId,
      p_enrollment_id: enrollmentId,
    });
    if (error) throw mapError(error);
  }

  // ── Enrollments ──────────────────────────────────────────────────────────
  async listEnrollments(input: {
    facilityId: string;
    filters?: EnrollmentFilters;
    limit?: number;
    offset?: number;
  }): Promise<EnrollmentPage> {
    const f = input.filters ?? {};
    const { data, error } = await this.supabase.rpc("list_coaching_enrollments", {
      p_facility_id: input.facilityId,
      p_search: f.search?.trim() || null,
      p_program_id: f.programId ?? null,
      p_status: f.status ?? null,
      p_limit: input.limit ?? 20,
      p_offset: input.offset ?? 0,
      p_coach_id: f.coachId ?? null,
      p_level: f.level ?? null,
      p_facility_sport_ids: sportArg(f.sportIds),
    } as never);
    if (error) throw mapError(error);
    return {
      enrollments: (data ?? []).map((r) => ({
        id: r.id,
        memberId: r.member_id,
        studentName: r.student_name,
        studentPhone: r.student_phone,
        studentAge: r.student_age,
        programId: r.program_id,
        programName: r.program_name,
        programLevel: r.program_level,
        coachId: r.coach_id,
        coachName: r.coach_name,
        coachAvatarUrl: r.coach_avatar_url,
        startDate: r.start_date,
        endDate: r.end_date,
        sessionsTotal: r.sessions_total,
        priceMinor: r.price_minor,
        paidMinor: r.paid_minor,
        status: r.status,
        paymentStatus: r.payment_status,
        batchId: r.batch_id,
        batchName: r.batch_name,
      })),
      totalCount: data?.[0]?.total_count ?? 0,
    };
  }

  async getEnrollment(enrollmentId: string): Promise<EnrollmentDetail> {
    const { data, error } = await this.supabase.rpc("get_coaching_enrollment", { p_enrollment_id: enrollmentId });
    if (error || !data) throw mapError(error);
    return data as unknown as EnrollmentDetail;
  }

  async createEnrollment(input: CreateEnrollmentInput): Promise<string> {
    const { data, error } = await this.supabase.rpc("create_coaching_enrollment", {
      p_facility_id: input.facilityId,
      p_member_id: input.memberId,
      p_program_id: input.programId,
      p_coach_id: input.coachId ?? null,
      p_start_date: input.startDate ?? null,
      p_end_date: input.endDate ?? null,
      p_sessions_total: input.sessionsTotal ?? null,
      p_price_minor: input.priceMinor ?? null,
      p_pricing_type: input.pricingType ?? null,
      p_notes: input.notes ?? null,
      p_batch_id: input.batchId ?? null,
    });
    if (error || !data) throw mapError(error);
    return data.id;
  }

  async updateEnrollment(input: UpdateEnrollmentInput): Promise<void> {
    const { error } = await this.supabase.rpc("update_coaching_enrollment", {
      p_enrollment_id: input.enrollmentId,
      p_coach_id: input.coachId ?? null,
      p_start_date: input.startDate ?? null,
      p_end_date: input.endDate ?? null,
      p_sessions_total: input.sessionsTotal ?? null,
      p_price_minor: input.priceMinor ?? null,
      p_notes: input.notes ?? null,
    });
    if (error) throw mapError(error);
  }

  async setEnrollmentStatus(
    enrollmentId: string,
    status: "ACTIVE" | "PAUSED" | "COMPLETED" | "CANCELLED",
    reason?: string | null,
  ): Promise<void> {
    const { error } = await this.supabase.rpc("set_coaching_enrollment_status", {
      p_enrollment_id: enrollmentId,
      p_status: status,
      p_reason: reason ?? null,
    });
    if (error) throw mapError(error);
    // A cancelled student must not keep being charged: stop any live Razorpay link/subscription.
    // Best-effort — the status change above already succeeded and billing can be cancelled again
    // from the enrollment page.
    if (status === "CANCELLED") {
      await this.cancelEnrollmentBilling(enrollmentId).catch((e) => console.error("[coaching-service] could not cancel billing", e));
    }
  }

  // ── Online billing (Razorpay payment link / monthly subscription) ───────
  /** Creates (or returns the existing) Razorpay link/subscription for the enrollment. The amount is
   *  decided server-side from the enrollment — nothing money-related is sent from here. */
  async createEnrollmentBilling(enrollmentId: string): Promise<EnrollmentBillingLink> {
    const { data, error } = await this.supabase.functions.invoke<EnrollmentBillingLink | { error: string }>(
      "create-coaching-enrollment-billing",
      { body: { enrollmentId } },
    );
    if (error) throw new ServiceError("PAYMENT_GATEWAY_ERROR", await functionErrorMessage(error, "Could not set up the online payment."));
    if (!data || "error" in data) throw new ServiceError("PAYMENT_GATEWAY_ERROR");
    return data;
  }

  async cancelEnrollmentBilling(enrollmentId: string): Promise<void> {
    const { data, error } = await this.supabase.functions.invoke<{ cancelled: boolean } | { error: string }>(
      "cancel-coaching-enrollment-billing",
      { body: { enrollmentId } },
    );
    if (error) throw new ServiceError("PAYMENT_GATEWAY_ERROR", await functionErrorMessage(error, "Could not cancel the online payment."));
    if (!data || "error" in data) throw new ServiceError("PAYMENT_GATEWAY_ERROR");
  }

  /** Asks Razorpay directly whether the link / subscription has been paid and records it (idempotent with the
   *  webhook). Lets the page reflect a payment immediately instead of waiting on webhook delivery. */
  async reconcileEnrollmentBilling(enrollmentId: string): Promise<void> {
    const { data, error } = await this.supabase.functions.invoke<{ changed: boolean } | { error: string }>(
      "reconcile-coaching-enrollment-billing",
      { body: { enrollmentId } },
    );
    if (error) throw new ServiceError("PAYMENT_GATEWAY_ERROR", await functionErrorMessage(error, "Could not check the payment."));
    if (!data || "error" in data) throw new ServiceError("PAYMENT_GATEWAY_ERROR");
  }

  async getEnrollmentBilling(enrollmentId: string): Promise<EnrollmentBilling | null> {
    const { data, error } = await this.supabase
      .from("coaching_enrollment_billing")
      .select("kind, status, amount_minor, total_cycles, charge_count, short_url, current_end")
      .eq("enrollment_id", enrollmentId)
      .maybeSingle();
    if (error) throw mapError(error);
    if (!data) return null;
    return {
      kind: data.kind,
      status: data.status,
      amountMinor: data.amount_minor,
      totalCycles: data.total_cycles,
      chargeCount: data.charge_count,
      shortUrl: data.short_url,
      currentEnd: data.current_end,
    };
  }

  // ── Progress ─────────────────────────────────────────────────────────────
  async addProgressNote(input: {
    enrollmentId: string;
    note: string;
    skillOrGoal?: string | null;
    progressStatus?: string;
    sessionId?: string | null;
  }): Promise<void> {
    const { error } = await this.supabase.rpc("add_progress_note", {
      p_enrollment_id: input.enrollmentId,
      p_note: input.note,
      p_skill_or_goal: input.skillOrGoal ?? null,
      p_progress_status: input.progressStatus ?? "ON_TRACK",
      p_session_id: input.sessionId ?? null,
    });
    if (error) throw mapError(error);
  }

  async updateProgressNote(input: {
    noteId: string;
    note?: string | null;
    skillOrGoal?: string | null;
    progressStatus?: string | null;
  }): Promise<void> {
    const { error } = await this.supabase.rpc("update_progress_note", {
      p_note_id: input.noteId,
      p_note: input.note ?? null,
      p_skill_or_goal: input.skillOrGoal ?? null,
      p_progress_status: input.progressStatus ?? null,
    });
    if (error) throw mapError(error);
  }

  async deleteProgressNote(noteId: string): Promise<void> {
    const { error } = await this.supabase.rpc("delete_progress_note", { p_note_id: noteId });
    if (error) throw mapError(error);
  }
}
