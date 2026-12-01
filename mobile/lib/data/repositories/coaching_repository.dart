import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors/app_exception.dart';
import 'dart:typed_data';

import '../../features/coaching/coaching_hub.dart' show CoachStudentStats, ProgramCardStats, StudentCardStats, todaysActiveCount;
import '../models/coaching.dart';

/// Coaching Management — mirrors src/services/coaching/supabase-coaching.service.ts.
///
/// A read/write layer over the RPCs in migrations 0082-0086. Every RPC
/// self-enforces the caller's permission (has_permission), the slot-conflict
/// gate (_validate_coaching_slot) and capacity — this class only maps rows
/// and errors. Money is in integer minor units (paise).
class CoachingRepository {
  CoachingRepository(this._client);

  final SupabaseClient _client;

  AppException _map(Object e) {
    if (e is AppException) return e;
    final msg = e is PostgrestException ? e.message : e.toString();
    final code = e is PostgrestException ? e.code : null;
    if (code == '42501' || msg.contains('permission')) {
      return AppException(AppErrorCode.unauthorized, msg);
    }
    if (e is PostgrestException) return AppException(AppErrorCode.databaseError, msg);
    return AppException(AppErrorCode.network);
  }

  List<Map<String, dynamic>> _rows(dynamic data) =>
      (data as List<dynamic>? ?? const []).map((r) => (r as Map).cast<String, dynamic>()).toList();
  Map<String, dynamic> _obj(dynamic data) => (data as Map).cast<String, dynamic>();

  // ── Overview / reports ──────────────────────────────────────────────────
  /// Programs tab cards (migration 0122). Null when the function is not there yet — the tab shows dashes.
  Future<ProgramCardStats?> getProgramCardStats(String facilityId) async {
    try {
      return ProgramCardStats.fromJson(_obj(await _client.rpc('get_program_card_stats', params: {'p_facility_id': facilityId})));
    } catch (_) {
      return null;
    }
  }

  /// Students tab cards (migration 0123). Null when the function is not there yet — the tab shows dashes.
  Future<StudentCardStats?> getStudentCardStats(String facilityId) async {
    try {
      return StudentCardStats.fromJson(_obj(await _client.rpc('get_student_card_stats', params: {'p_facility_id': facilityId})));
    } catch (_) {
      return null;
    }
  }

  /// A coach login's Students-page numbers (migration 0215); null when the function is not there yet.
  Future<CoachStudentStats?> getCoachStudentStats(String facilityId) async {
    try {
      return CoachStudentStats.fromJson(_obj(await _client.rpc('get_coach_student_stats', params: {'p_facility_id': facilityId})));
    } catch (_) {
      return null;
    }
  }

  Future<CoachingOverview> getOverview(String facilityId) async {
    try {
      final data = await _client.rpc('get_coaching_overview', params: {'p_facility_id': facilityId});
      final json = _obj(data);
      var overview = CoachingOverview.fromJson(json);

      // Active Sessions is the current day's session count, taken from the session list so it follows the
      // same rules as the Sessions page.
      try {
        final now = DateTime.now();
        final start = DateTime(now.year, now.month, now.day);
        final today = await listSessions(facilityId: facilityId, from: start, to: start.add(const Duration(days: 1)), limit: 500);
        overview = overview.withActiveSessions(todaysActiveCount(today.sessions));
      } catch (_) {
        overview = overview.withActiveSessions(0);
      }

      // Overall revenue (migration 0115). Missing leaves it null, shown as a dash — never this month's
      // figure passed off as the total.
      try {
        final total = await _client.rpc('get_coaching_total_revenue', params: {'p_facility_id': facilityId});
        if (total is num) overview = overview.withRevenueTotal(total.toInt());
      } catch (_) {
        // leave it null
      }
      // Total Coaches + this month's Coaching Expense (migration 0121). Missing leaves both null (a dash).
      try {
        final stats = _obj(await _client.rpc('get_coaching_card_stats', params: {'p_facility_id': facilityId}));
        overview = overview.withCardStats(
          totalCoaches: (stats['totalCoaches'] as num?)?.toInt(),
          coachingExpenseMinor: (stats['coachingExpenseMinor'] as num?)?.toInt(),
        );
      } catch (_) {
        // leave both null
      }
      return overview;
    } catch (e) {
      throw _map(e);
    }
  }

  Future<CoachingReports> getReports(String facilityId, {String? preset}) async {
    try {
      final data = await _client.rpc('get_coaching_reports', params: {
        'p_facility_id': facilityId,
        'p_preset': preset ?? 'THIS_MONTH',
        'p_start_date': null,
        'p_end_date': null,
      });
      return CoachingReports.fromJson(_obj(data));
    } catch (e) {
      throw _map(e);
    }
  }

  // ── Coaches ─────────────────────────────────────────────────────────────
  Future<CoachPage> listCoaches({
    required String facilityId,
    String? search,
    CoachStatus? status,
    int limit = 20,
    int offset = 0,
  }) async {
    try {
      final rows = await _client.rpc('list_coaches', params: {
        'p_facility_id': facilityId,
        'p_search': (search != null && search.trim().isNotEmpty) ? search.trim() : null,
        'p_status': status?.toJson(),
        'p_specialization': null,
        'p_limit': limit,
        'p_offset': offset,
        // The full argument list, like the web sends: with only the first six, Postgres can match both
        // this and an older six-argument copy of the function and refuse to pick one.
        'p_sport_id': null,
        'p_sort': 'name_asc',
      });
      return CoachPage.fromRows(_rows(rows));
    } catch (e) {
      throw _map(e);
    }
  }

  Future<CoachDetail> getCoach(String coachId) async {
    try {
      final data = await _client.rpc('get_coach', params: {'p_coach_id': coachId});
      return CoachDetail.fromJson(_obj(data));
    } catch (e) {
      throw _map(e);
    }
  }

  Future<List<CoachCandidate>> listCoachCandidates(String facilityId) async {
    try {
      final rows = await _client.rpc('list_coach_candidates', params: {'p_facility_id': facilityId});
      return _rows(rows).map(CoachCandidate.fromJson).toList();
    } catch (e) {
      throw _map(e);
    }
  }

  Future<List<CoachOption>> listCoachOptions(String facilityId) async {
    try {
      final rows = await _client.rpc('list_coach_options', params: {'p_facility_id': facilityId});
      return _rows(rows).map(CoachOption.fromJson).toList();
    } catch (e) {
      throw _map(e);
    }
  }

  Future<String> addCoach({
    required String facilityId,
    required String userId,
    String? specialization,
    double? experienceYears,
    String? certifications,
    String? bio,
    int? hourlyRateMinor,
    CoachStatus status = CoachStatus.active,
    List<String>? sportIds,
    List<String>? expertiseLevels,
    int? defaultSessionDurationMinutes,
    String? dateOfBirth,
  }) async {
    try {
      // Every parameter is sent (like the web does), so the call can only ever match the one add_coach.
      final row = await _client.rpc('add_coach', params: {
        'p_facility_id': facilityId,
        'p_user_id': userId,
        'p_specialization': specialization,
        'p_experience_years': experienceYears,
        'p_certifications': certifications,
        'p_bio': bio,
        'p_hourly_rate_minor': hourlyRateMinor,
        'p_status': status.toJson(),
        'p_joined_on': null,
        'p_sport_ids': sportIds,
        'p_expertise_levels': expertiseLevels,
        'p_default_session_duration_minutes': defaultSessionDurationMinutes,
        'p_date_of_birth': dateOfBirth,
      });
      return _obj(row)['id'] as String;
    } catch (e) {
      throw _map(e);
    }
  }

  // ── Coach onboarding (5-step Add Coach, migration 0211) ───────────────────────────────────────────────────────────

  /// Step 1: creates the coach (INACTIVE) + its DRAFT profile; a second call for the same person returns the same id.
  Future<String> startCoachOnboarding({
    required String facilityId,
    required String userId,
    required String displayName,
    required String location,
    required String timezone,
    required List<String> languages,
    required String shortBio,
    String? dateOfBirth,
  }) async {
    try {
      final id = await _client.rpc('start_coach_onboarding', params: {
        'p_facility_id': facilityId,
        'p_user_id': userId,
        'p_data': {
          'displayName': displayName,
          'location': location,
          'timezone': timezone,
          'languages': languages,
          'shortBio': shortBio,
          'dateOfBirth': dateOfBirth,
        },
      });
      return id as String;
    } catch (e) {
      throw _map(e);
    }
  }

  /// Saves steps 1-4 (the payload shape per step is documented in the migration).
  Future<void> saveCoachOnboardingStep(String coachId, int step, Map<String, dynamic> data) async {
    try {
      await _client.rpc('save_coach_onboarding_step', params: {'p_coach_id': coachId, 'p_step': step, 'p_data': data});
    } catch (e) {
      throw _map(e);
    }
  }

  Future<CoachOnboarding> getCoachOnboarding(String coachId) async {
    try {
      return CoachOnboarding.fromJson(_obj(await _client.rpc('get_coach_onboarding', params: {'p_coach_id': coachId})));
    } catch (e) {
      throw _map(e);
    }
  }

  /// Step 5: records the four agreements and activates the coach.
  Future<void> completeCoachOnboarding(String coachId, {required bool terms, required bool ethics, required bool privacy, required bool commission}) async {
    try {
      await _client.rpc('complete_coach_onboarding', params: {
        'p_coach_id': coachId,
        'p_legal': {'terms': terms, 'ethics': ethics, 'privacy': privacy, 'commission': commission},
      });
    } catch (e) {
      throw _map(e);
    }
  }

  Future<List<CoachOnboardingDraft>> listCoachOnboardingDrafts(String facilityId) async {
    try {
      return _rows(await _client.rpc('list_coach_onboarding_drafts', params: {'p_facility_id': facilityId})).map(CoachOnboardingDraft.fromJson).toList();
    } catch (e) {
      throw _map(e);
    }
  }

  /// Uploads a certificate into the private coach-credentials bucket and returns its storage path.
  Future<String> uploadCoachCertificate({
    required String facilityId,
    required String coachId,
    required List<int> bytes,
    required String fileName,
    required String contentType,
  }) async {
    try {
      final safe = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      final path = '$facilityId/$coachId/${DateTime.now().microsecondsSinceEpoch}-$safe';
      await _client.storage.from('coach-credentials').uploadBinary(path, Uint8List.fromList(bytes), fileOptions: FileOptions(contentType: contentType));
      return path;
    } catch (_) {
      throw AppException(AppErrorCode.databaseError, 'Could not upload this certificate. Please try again.');
    }
  }

  /// Removes a student's enrollment while no payment has been received on it (migration 0127).
  Future<void> deleteEnrollment(String enrollmentId) async {
    try {
      await _client.rpc('delete_coaching_enrollment', params: {'p_enrollment_id': enrollmentId});
    } catch (e) {
      throw _map(e);
    }
  }

  /// Removes a program nobody has joined (migration 0126); the database refuses one with any enrollment.
  Future<void> deleteProgram(String programId) async {
    try {
      await _client.rpc('delete_coaching_program', params: {'p_program_id': programId});
    } catch (e) {
      throw _map(e);
    }
  }

  Future<void> updateCoach({
    required String coachId,
    String? specialization,
    double? experienceYears,
    String? certifications,
    String? bio,
    int? hourlyRateMinor,
    CoachStatus? status,
  }) async {
    try {
      await _client.rpc('update_coach', params: {
        'p_coach_id': coachId,
        'p_specialization': specialization,
        'p_experience_years': experienceYears,
        'p_certifications': certifications,
        'p_bio': bio,
        'p_hourly_rate_minor': hourlyRateMinor,
        'p_status': status?.toJson(),
        'p_joined_on': null,
      });
    } catch (e) {
      throw _map(e);
    }
  }

  Future<void> setCoachAvailability(String coachId, List<AvailabilityWindow> windows) async {
    try {
      await _client.rpc('set_coach_availability', params: {
        'p_coach_id': coachId,
        'p_windows': windows.map((w) => w.toPayload()).toList(),
      });
    } catch (e) {
      throw _map(e);
    }
  }

  // ── Programs ────────────────────────────────────────────────────────────
  Future<ProgramPage> listPrograms({
    required String facilityId,
    String? search,
    ProgramStatus? status,
    int limit = 20,
    int offset = 0,
  }) async {
    try {
      final rows = await _client.rpc('list_coaching_programs', params: {
        'p_facility_id': facilityId,
        'p_search': (search != null && search.trim().isNotEmpty) ? search.trim() : null,
        'p_status': status?.toJson(),
        'p_limit': limit,
        'p_offset': offset,
      });
      return ProgramPage.fromRows(_rows(rows));
    } catch (e) {
      throw _map(e);
    }
  }

  Future<ProgramDetail> getProgram(String programId) async {
    try {
      final data = await _client.rpc('get_coaching_program', params: {'p_program_id': programId});
      // get_coaching_program predates fee_type (0110) — read it straight from the row.
      final fee = await _client.from('coaching_programs').select('fee_type').eq('id', programId).maybeSingle();
      return ProgramDetail.fromJson({..._obj(data), 'feeType': fee?['fee_type'] ?? 'ONE_TIME'});
    } catch (e) {
      throw _map(e);
    }
  }

  Future<List<ProgramOption>> listProgramOptions(String facilityId) async {
    try {
      final rows = await _client.rpc('list_coaching_program_options', params: {'p_facility_id': facilityId});
      // list_coaching_program_options predates fee_type / end_date (0110) — merge them in from the table.
      final extra = _rows(await _client.from('coaching_programs').select('id, fee_type, start_date, end_date, payment_mode, early_bird_discount_minor, tax_percent').eq('facility_id', facilityId));
      final byId = {for (final r in extra) r['id'] as String: r};
      return _rows(rows).map((r) => ProgramOption.fromJson({...r, ...?byId[r['id']]})).toList();
    } catch (e) {
      throw _map(e);
    }
  }

  Future<List<ProgramBatch>> listProgramBatches(String programId) async {
    try {
      final rows = await _client.rpc('list_coaching_program_batches', params: {'p_program_id': programId});
      return _rows(rows).map(ProgramBatch.fromJson).toList();
    } catch (e) {
      throw _map(e);
    }
  }

  /// Begins a program (migration 0212). When its start date is not today, [useToday] moves the start to today: the end date and
  /// the sessions are then worked out again from today.
  Future<void> startProgram(String programId, {bool useToday = false}) async {
    try {
      await _client.rpc('start_coaching_program', params: {'p_program_id': programId, 'p_use_today': useToday});
    } catch (e) {
      throw _map(e);
    }
  }

  /// Ends a program today; its upcoming unrun sessions are cancelled (migration 0212).
  Future<void> endProgram(String programId) async {
    try {
      await _client.rpc('end_coaching_program', params: {'p_program_id': programId});
    } catch (e) {
      throw _map(e);
    }
  }

  /// The Sessions screen's entries: one per batch that has started (migration 0212).
  Future<List<SessionBatch>> listSessionBatches(String facilityId) async {
    try {
      final rows = await _client.rpc('list_coaching_session_batches', params: {'p_facility_id': facilityId});
      return _rows(rows).map(SessionBatch.fromJson).toList();
    } catch (e) {
      throw _map(e);
    }
  }

  /// One batch's sessions; with no [batchId], the individual (program-less) Coach Scheduler sessions.
  Future<SessionPage> listBatchSessions({
    required String facilityId,
    String? batchId,
    SessionStatus? status,
    int limit = 200,
    int offset = 0,
  }) async {
    try {
      final rows = await _client.rpc('list_coaching_batch_sessions', params: {
        'p_facility_id': facilityId,
        'p_batch_id': batchId,
        'p_status': status?.toJson(),
        'p_limit': limit,
        'p_offset': offset,
      });
      return SessionPage.fromRows(_rows(rows));
    } catch (e) {
      throw _map(e);
    }
  }

  Future<void> createProgramBatch({
    required String programId,
    required String courtId,
    String? coachId,
    required String name,
    required List<int> daysOfWeek,
    required String startTime,
    required String endTime,
    required int capacity,
  }) async {
    try {
      await _client.rpc('create_coaching_program_batch', params: {
        'p_program_id': programId,
        'p_court_id': courtId,
        'p_name': name,
        'p_days_of_week': daysOfWeek,
        'p_start_time': startTime,
        'p_end_time': endTime,
        'p_capacity': capacity,
        'p_coach_id': coachId,
      });
    } catch (e) {
      throw _map(e);
    }
  }

  /// The coach of an existing batch is not editable, so it is never sent.
  Future<void> updateProgramBatch({
    required String batchId,
    String? name,
    String? courtId,
    List<int>? daysOfWeek,
    String? startTime,
    String? endTime,
    int? capacity,
  }) async {
    try {
      await _client.rpc('update_coaching_program_batch', params: {
        'p_batch_id': batchId,
        'p_name': name,
        'p_court_id': courtId,
        'p_coach_id': null,
        'p_days_of_week': daysOfWeek,
        'p_start_time': startTime,
        'p_end_time': endTime,
        'p_capacity': capacity,
        'p_status': null,
      });
    } catch (e) {
      throw _map(e);
    }
  }

  Future<void> deleteProgramBatch(String batchId) async {
    try {
      await _client.rpc('delete_coaching_program_batch', params: {'p_batch_id': batchId});
    } catch (e) {
      throw _map(e);
    }
  }

  /// ONE_TIME or MONTHLY. A monthly program needs a start and end date (the database enforces it).
  Future<void> setProgramFeeType(String programId, String feeType) async {
    try {
      await _client.rpc('set_coaching_program_fee_type', params: {'p_program_id': programId, 'p_fee_type': feeType});
    } catch (e) {
      throw _map(e);
    }
  }

  /// Uploads a program picture to the program-images bucket (under the signed-in user's folder) and returns its
  /// public URL — the wizard's optional Program Image.
  Future<String> uploadProgramImage(List<int> bytes, String fileName, String contentType) async {
    try {
      final uid = _client.auth.currentUser?.id;
      if (uid == null) throw StateError('not signed in');
      final safe = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      final path = '$uid/${DateTime.now().microsecondsSinceEpoch}-$safe';
      await _client.storage.from('program-images').uploadBinary(path, Uint8List.fromList(bytes), fileOptions: FileOptions(contentType: contentType));
      return _client.storage.from('program-images').getPublicUrl(path);
    } catch (_) {
      throw AppException(AppErrorCode.databaseError, 'Could not upload this image. Please try again.');
    }
  }

  /// A program together with its first batch, atomically — what the web Create Program wizard submits.
  /// [batch] keys: courtId, coachId (nullable), name, daysOfWeek, startTime, endTime, capacity.
  Future<String> createProgramFull({
    required String facilityId,
    required String name,
    String level = 'All Levels',
    String ageGroup = 'All Ages',
    String category = 'General',
    String? description,
    int defaultDurationMinutes = 60,
    int defaultCapacity = 1,
    int? sessionCount,
    int? defaultPriceMinor,
    bool isMembershipIncluded = false,
    int? sessionsPerWeek,
    String? startDate,
    String? endDate,
    String paymentMode = 'BOTH',
    int? earlyBirdDiscountMinor,
    String? discountValidTill,
    double? taxPercent,
    String feeType = 'ONE_TIME',
    List<Map<String, dynamic>> batches = const [],
    // What the web wizard also sets — all optional so the older one-screen form keeps working.
    String? facilitySportId,
    String programType = 'GROUP',
    int? minCapacity,
    List<String> programStructure = const [],
    String? sessionFormat,
    String? imageUrl,
    String? paymentNotes,
    bool allowWaitlist = true,
    bool allowTrialSession = false,
    bool autoEnrollNextBatch = false,
    bool sendNotifications = true,
    bool visibleInBooking = false,
    String? enrollmentDeadline,
    String status = 'ACTIVE',
  }) async {
    try {
      final row = await _client.rpc('create_coaching_program_full', params: {
        'p_facility_id': facilityId,
        'p_name': name,
        'p_level': level,
        'p_age_group': ageGroup,
        'p_category': category,
        'p_description': description,
        'p_facility_sport_id': facilitySportId,
        'p_default_duration_minutes': defaultDurationMinutes,
        'p_default_capacity': defaultCapacity,
        'p_session_count': sessionCount,
        'p_default_price_minor': defaultPriceMinor,
        'p_is_membership_included': isMembershipIncluded,
        'p_image_url': imageUrl,
        'p_program_type': programType,
        'p_min_capacity': minCapacity,
        'p_program_structure': programStructure,
        'p_session_format': sessionFormat,
        'p_sessions_per_week': sessionsPerWeek,
        'p_start_date': startDate,
        'p_end_date': endDate,
        'p_payment_mode': paymentMode,
        'p_early_bird_discount_minor': earlyBirdDiscountMinor,
        'p_discount_valid_till': discountValidTill,
        'p_tax_percent': taxPercent,
        'p_payment_notes': paymentNotes,
        'p_allow_waitlist': allowWaitlist,
        'p_allow_trial_session': allowTrialSession,
        'p_auto_enroll_next_batch': autoEnrollNextBatch,
        'p_send_notifications': sendNotifications,
        'p_visible_in_booking': visibleInBooking,
        'p_enrollment_deadline': enrollmentDeadline,
        'p_status': status,
        'p_batches': batches,
      });
      final id = _obj(row)['id'] as String;
      if (feeType != 'ONE_TIME') await setProgramFeeType(id, feeType);
      return id;
    } catch (e) {
      throw _map(e);
    }
  }

  Future<String> createProgram({
    required String facilityId,
    required String name,
    String level = 'All Levels',
    String ageGroup = 'All Ages',
    String category = 'General',
    String? description,
    int defaultDurationMinutes = 60,
    int defaultCapacity = 1,
    int? sessionCount,
    int? defaultPriceMinor,
    bool isMembershipIncluded = false,
  }) async {
    try {
      final row = await _client.rpc('create_coaching_program', params: {
        'p_facility_id': facilityId,
        'p_name': name,
        'p_level': level,
        'p_age_group': ageGroup,
        'p_category': category,
        'p_description': description,
        'p_facility_sport_id': null,
        'p_default_duration_minutes': defaultDurationMinutes,
        'p_default_capacity': defaultCapacity,
        'p_session_count': sessionCount,
        'p_default_price_minor': defaultPriceMinor,
        'p_is_membership_included': isMembershipIncluded,
      });
      return _obj(row)['id'] as String;
    } catch (e) {
      throw _map(e);
    }
  }

  Future<void> updateProgram({
    required String programId,
    String? name,
    String? level,
    String? ageGroup,
    String? category,
    String? description,
    int? defaultDurationMinutes,
    int? defaultCapacity,
    int? sessionCount,
    int? defaultPriceMinor,
    ProgramStatus? status,
    int? sessionsPerWeek,
    String? startDate,
    String? endDate,
    String? paymentMode,
    int? earlyBirdDiscountMinor,
    String? discountValidTill,
    double? taxPercent,
    String? feeType,
  }) async {
    try {
      await _client.rpc('update_coaching_program', params: {
        'p_sessions_per_week': sessionsPerWeek,
        'p_start_date': startDate,
        'p_end_date': endDate,
        'p_payment_mode': paymentMode,
        'p_early_bird_discount_minor': earlyBirdDiscountMinor,
        'p_discount_valid_till': discountValidTill,
        'p_tax_percent': taxPercent,
        'p_program_id': programId,
        'p_name': name,
        'p_level': level,
        'p_age_group': ageGroup,
        'p_category': category,
        'p_description': description,
        'p_facility_sport_id': null,
        'p_default_duration_minutes': defaultDurationMinutes,
        'p_default_capacity': defaultCapacity,
        'p_session_count': sessionCount,
        'p_default_price_minor': defaultPriceMinor,
        'p_is_membership_included': null,
        'p_status': status?.toJson(),
      });
      if (feeType != null) await setProgramFeeType(programId, feeType);
    } catch (e) {
      throw _map(e);
    }
  }

  // ── Sessions ────────────────────────────────────────────────────────────
  Future<SessionPage> listSessions({
    required String facilityId,
    DateTime? from,
    DateTime? to,
    String? coachId,
    String? programId,
    SessionStatus? status,
    int limit = 200,
    int offset = 0,
  }) async {
    try {
      final rows = await _client.rpc('list_coaching_sessions', params: {
        'p_facility_id': facilityId,
        'p_from': from?.toUtc().toIso8601String(),
        'p_to': to?.toUtc().toIso8601String(),
        'p_coach_id': coachId,
        'p_program_id': programId,
        'p_court_id': null,
        'p_status': status?.toJson(),
        'p_limit': limit,
        'p_offset': offset,
      });
      return SessionPage.fromRows(_rows(rows));
    } catch (e) {
      throw _map(e);
    }
  }

  Future<SessionDetail> getSession(String sessionId) async {
    try {
      final data = await _client.rpc('get_coaching_session', params: {'p_session_id': sessionId});
      return SessionDetail.fromJson(_obj(data));
    } catch (e) {
      throw _map(e);
    }
  }

  Future<String> createSession({
    required String facilityId,
    required String programId,
    required String coachId,
    required String courtId,
    required DateTime startAt,
    required DateTime endAt,
    int? capacity,
    String? notes,
    String? objective,
    bool confirmNow = false,
    bool autoEnroll = true,
  }) async {
    try {
      final row = await _client.rpc('create_coaching_session', params: {
        'p_facility_id': facilityId,
        'p_program_id': programId,
        'p_coach_id': coachId,
        'p_court_id': courtId,
        'p_start_at': startAt.toUtc().toIso8601String(),
        'p_end_at': endAt.toUtc().toIso8601String(),
        'p_capacity': capacity,
        'p_notes': notes,
        'p_objective': objective,
        'p_status': confirmNow ? 'CONFIRMED' : 'SCHEDULED',
        'p_auto_enroll': autoEnroll,
      });
      return _obj(row)['id'] as String;
    } catch (e) {
      throw _map(e);
    }
  }

  Future<void> rescheduleSession({
    required String sessionId,
    String? coachId,
    String? courtId,
    DateTime? startAt,
    DateTime? endAt,
    int? capacity,
  }) async {
    try {
      await _client.rpc('reschedule_coaching_session', params: {
        'p_session_id': sessionId,
        'p_coach_id': coachId,
        'p_court_id': courtId,
        'p_start_at': startAt?.toUtc().toIso8601String(),
        'p_end_at': endAt?.toUtc().toIso8601String(),
        'p_capacity': capacity,
        'p_notes': null,
        'p_objective': null,
      });
    } catch (e) {
      throw _map(e);
    }
  }

  Future<void> setSessionStatus(String sessionId, String status) async {
    try {
      await _client.rpc('set_coaching_session_status', params: {'p_session_id': sessionId, 'p_status': status});
    } catch (e) {
      throw _map(e);
    }
  }

  Future<void> completeSession(String sessionId, {String? notes, String? objectiveResult}) async {
    try {
      await _client.rpc('complete_coaching_session', params: {
        'p_session_id': sessionId,
        'p_notes': notes,
        'p_objective_result': objectiveResult,
      });
    } catch (e) {
      throw _map(e);
    }
  }

  Future<void> cancelSession(String sessionId, String reason) async {
    try {
      await _client.rpc('cancel_coaching_session', params: {'p_session_id': sessionId, 'p_reason': reason});
    } catch (e) {
      throw _map(e);
    }
  }

  /// Marks a session that has started Completed or Skipped (coach, or anyone who may edit sessions). A skipped session gives every
  /// student on it one more session (migration 0217).
  Future<void> markSession(String sessionId, {required bool skipped, String? note}) async {
    try {
      await _client.rpc('mark_coaching_session', params: {
        'p_session_id': sessionId,
        'p_outcome': skipped ? 'SKIPPED' : 'COMPLETED',
        'p_note': note,
      });
    } catch (e) {
      throw _map(e);
    }
  }

  /// The student did not come to this session: it is marked Not Joined and one more session is added for them on the batch's next
  /// day (their end date moves; the program is untouched). Returns the student's new end date.
  Future<String?> markStudentNotJoined(String enrollmentId, String sessionId) async {
    try {
      final data = await _client.rpc('mark_student_not_joined', params: {'p_enrollment_id': enrollmentId, 'p_session_id': sessionId});
      return (_obj(data))['endDate'] as String?;
    } catch (e) {
      throw _map(e);
    }
  }

  /// The coach's sessions that have started and are not marked yet (the mandatory Completed / Skipped prompt).
  Future<List<PendingSession>> listCoachPendingSessions(String facilityId) async {
    try {
      final data = await _client.rpc('list_coach_pending_sessions', params: {'p_facility_id': facilityId});
      return _rows(data).map(PendingSession.fromJson).toList();
    } catch (e) {
      throw _map(e);
    }
  }

  Future<void> addSessionStudent(String sessionId, String enrollmentId) async {
    try {
      await _client.rpc('add_session_student', params: {'p_session_id': sessionId, 'p_enrollment_id': enrollmentId});
    } catch (e) {
      throw _map(e);
    }
  }

  Future<void> removeSessionStudent(String sessionId, String enrollmentId) async {
    try {
      await _client.rpc('remove_session_student', params: {'p_session_id': sessionId, 'p_enrollment_id': enrollmentId});
    } catch (e) {
      throw _map(e);
    }
  }

  // ── Enrollments ─────────────────────────────────────────────────────────
  Future<EnrollmentPage> listEnrollments({
    required String facilityId,
    String? search,
    String? programId,
    EnrollmentStatus? status,
    int limit = 20,
    int offset = 0,
    String? coachId,
    String? level,

    /// Overrides [status] with a raw filter key — 'NOT_ACTIVE' groups every non-ACTIVE enrollment
    /// (the Manage Students "Inactive" tab).
    String? statusKey,
  }) async {
    try {
      final rows = await _client.rpc('list_coaching_enrollments', params: {
        'p_facility_id': facilityId,
        'p_search': (search != null && search.trim().isNotEmpty) ? search.trim() : null,
        'p_program_id': programId,
        'p_status': statusKey ?? status?.toJson(),
        'p_limit': limit,
        'p_offset': offset,
        'p_coach_id': coachId,
        'p_level': level,
      });
      return EnrollmentPage.fromRows(_rows(rows));
    } catch (e) {
      throw _map(e);
    }
  }

  Future<EnrollmentDetail> getEnrollment(String enrollmentId) async {
    try {
      final data = await _client.rpc('get_coaching_enrollment', params: {'p_enrollment_id': enrollmentId});
      return EnrollmentDetail.fromJson(_obj(data));
    } catch (e) {
      throw _map(e);
    }
  }

  Future<String> createEnrollment({
    required String facilityId,
    required String memberId,
    required String programId,
    String? coachId,
    String? startDate,
    String? endDate,
    int? sessionsTotal,
    int? priceMinor,
    String? pricingType,
    String? notes,
    String? batchId,
  }) async {
    try {
      final row = await _client.rpc('create_coaching_enrollment', params: {
        'p_batch_id': batchId,
        'p_facility_id': facilityId,
        'p_member_id': memberId,
        'p_program_id': programId,
        'p_coach_id': coachId,
        'p_start_date': startDate,
        'p_end_date': endDate,
        'p_sessions_total': sessionsTotal,
        'p_price_minor': priceMinor,
        'p_pricing_type': pricingType,
        'p_notes': notes,
      });
      return _obj(row)['id'] as String;
    } catch (e) {
      throw _map(e);
    }
  }

  Future<void> updateEnrollment({
    required String enrollmentId,
    String? coachId,
    String? startDate,
    String? endDate,
    int? sessionsTotal,
    int? priceMinor,
    String? notes,
  }) async {
    try {
      await _client.rpc('update_coaching_enrollment', params: {
        'p_enrollment_id': enrollmentId,
        'p_coach_id': coachId,
        'p_start_date': startDate,
        'p_end_date': endDate,
        'p_sessions_total': sessionsTotal,
        'p_price_minor': priceMinor,
        'p_notes': notes,
      });
    } catch (e) {
      throw _map(e);
    }
  }

  Future<void> setEnrollmentStatus(String enrollmentId, String status, {String? reason}) async {
    try {
      await _client.rpc('set_coaching_enrollment_status', params: {
        'p_enrollment_id': enrollmentId,
        'p_status': status,
        'p_reason': reason,
      });
    } catch (e) {
      throw _map(e);
    }
    // A cancelled student must not keep being charged: stop any live Razorpay link/subscription.
    // Best-effort — the status change above already succeeded and the billing card can cancel it again.
    if (status == 'CANCELLED') {
      try {
        await cancelEnrollmentBilling(enrollmentId);
      } on AppException {
        // swallowed on purpose, see above
      }
    }
  }

  // ── Online billing (Razorpay payment link / monthly subscription) ──────
  /// Monthly charges between an enrollment start and a program end. Computed by the database
  /// (coaching_billing_cycles) so the total shown here always equals what the enrollment stores.
  Future<int> getBillingCycles(String startDate, String? endDate) async {
    try {
      final data = await _client.rpc('coaching_billing_cycles', params: {'p_start': startDate, 'p_end': endDate});
      return (data as num).toInt();
    } catch (e) {
      throw _map(e);
    }
  }

  Future<EnrollmentBilling?> getEnrollmentBilling(String enrollmentId) async {
    try {
      final row = await _client
          .from('coaching_enrollment_billing')
          .select('kind, status, amount_minor, total_cycles, charge_count, short_url, current_end')
          .eq('enrollment_id', enrollmentId)
          .maybeSingle();
      return row == null ? null : EnrollmentBilling.fromJson(row);
    } catch (e) {
      throw _map(e);
    }
  }

  /// Creates (or returns the existing) Razorpay link / AutoPay subscription for the enrollment. The
  /// amount is decided server-side from the enrollment — nothing money-related is sent from here.
  Future<void> createEnrollmentBilling(String enrollmentId) =>
      _invokeBilling('create-coaching-enrollment-billing', enrollmentId);

  Future<void> cancelEnrollmentBilling(String enrollmentId) =>
      _invokeBilling('cancel-coaching-enrollment-billing', enrollmentId);

  /// Asks Razorpay directly whether the link / subscription has been paid and records it (idempotent
  /// with the webhook), so the screen reflects a payment immediately instead of waiting on the webhook.
  Future<void> reconcileEnrollmentBilling(String enrollmentId) =>
      _invokeBilling('reconcile-coaching-enrollment-billing', enrollmentId);

  Future<void> _invokeBilling(String function, String enrollmentId) async {
    final FunctionResponse response;
    try {
      response = await _client.functions.invoke(function, body: {'enrollmentId': enrollmentId});
    } on FunctionsHttpException catch (e) {
      final details = e.details;
      if (details is Map && details['error'] is String) {
        throw AppException(AppErrorCode.paymentGatewayError, details['error'] as String);
      }
      throw AppException(AppErrorCode.paymentGatewayError);
    } on FunctionException {
      throw AppException(AppErrorCode.paymentGatewayError);
    }
    final data = response.data;
    if (data is! Map || data['error'] != null) throw AppException(AppErrorCode.paymentGatewayError);
  }

  // ── Progress ────────────────────────────────────────────────────────────
  Future<void> addProgressNote({
    required String enrollmentId,
    required String note,
    String? skillOrGoal,
    String progressStatus = 'ON_TRACK',
    String? sessionId,
  }) async {
    try {
      await _client.rpc('add_progress_note', params: {
        'p_enrollment_id': enrollmentId,
        'p_note': note,
        'p_skill_or_goal': skillOrGoal,
        'p_progress_status': progressStatus,
        'p_session_id': sessionId,
      });
    } catch (e) {
      throw _map(e);
    }
  }
}
