import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthChangeEvent;
import '../../data/models/app_user.dart';
import '../../data/models/facility.dart';
import '../../data/models/plan.dart';
import '../../data/repositories/repository_providers.dart';
import '../../data/services/supabase_provider.dart';
import '../../core/access/access.dart';
import '../../core/access/coach_login.dart';
import '../../core/routing/app_routes.dart';

class SessionState {
  const SessionState({
    this.user,
    this.facility,
    this.baseRole,
    this.permissions = const <String>{},
    this.plan,
    this.isLoading = true,
  });

  final AppUser? user;
  final Facility? facility;

  /// The signed-in user's facility_users.role for [facility] — owner / manager
  /// / staff. Null while unresolved or when the user has no assignment.
  final String? baseRole;

  /// The permission keys the user holds for [facility] (my_facility_permissions).
  final Set<String> permissions;

  /// The club's GameAll plan (Basic / Advanced). Null = none chosen yet, which leaves every page and feature open.
  final PlanSnapshot? plan;
  final bool isLoading;

  bool get isAuthenticated => user != null;

  /// UX gate only — the database (has_permission + RLS) is the real boundary.
  /// A facility owner implicitly holds everything, mirroring has_permission.
  bool can(String key) => baseRole == 'owner' || permissions.contains(key);
  bool canAny(Iterable<String> keys) => keys.any(can);

  // ── Page access matrix (None / View / Edit per page) ──

  /// None / View / Edit on a page. Owners have Edit everywhere.
  AccessLevel pageLevel(String pageKey) {
    final page = accessPageFor(pageKey);
    if (page == null) return AccessLevel.none;
    // Plan first: a page outside the club's plan does not exist for anyone there, owner included.
    if (!pageInPlan(pageKey)) return AccessLevel.none;
    // A coach login always has Programs and Students (view only), whatever role they were created with.
    if (coachLogin && (pageKey == accessPageCoachingPrograms || pageKey == accessPageCoachingStudents)) return AccessLevel.view;
    return accessLevelFor(page, permissions, isOwner: baseRole == 'owner');
  }

  /// Whether the club's plan includes the page — separate from the person's own access.
  bool pageInPlan(String pageKey) => plan == null || plan!.includesPage(pageKey);

  /// Whether the club's plan includes a feature switch such as Auto Pay.
  bool planHasFeature(String feature) => plan == null || plan!.hasFeature(feature);

  bool canViewPage(String pageKey) => pageLevel(pageKey) != AccessLevel.none;

  /// Edit on the page: may create, change, cancel, record and export there.
  bool canEditPage(String pageKey) => pageLevel(pageKey) == AccessLevel.edit;

  /// Whether the person may open this screen (Edit for create / edit sub-screens). Unguarded screens are open.
  bool canAccessPath(String path) {
    // A coach login opens only its own small set of screens, whatever else the role was given.
    if (coachLogin && !coachLoginMayOpen(path)) return false;
    // Inventory is not one of the matrix pages: it has its own keys, and the whole area needs View.
    if ((path == '/inventory' || path.startsWith('/inventory/')) && !can('INVENTORY_VIEW')) return false;
    final hit = accessPageForPath(path);
    if (hit == null) return true;
    final level = pageLevel(hit.page);
    return hit.needsEdit ? level == AccessLevel.edit : level != AccessLevel.none;
  }

  /// Coach-style role: Coaching shows only their own coach profile, sessions, programs and students.
  bool get limitCoachingToOwn => baseRole != 'owner' && permissions.contains(coachingOwnOnly);

  /// A coach login: only Coaching (Programs and Students) and Profile, with their own data and no payment information.
  bool get coachLogin => limitCoachingToOwn;

  /// Where to land when Today isn't available to this person: the first thing they can open.
  String get landingRoute {
    if (coachLogin) return coachLoginHome;
    const order = <(String, String)>[
      (accessPageHome, AppRoutes.dashboard),
      (accessPageCalendar, AppRoutes.bookings),
      (accessPageCoachingOverview, AppRoutes.coaching),
      (accessPageMembershipDashboard, AppRoutes.memberships),
      (accessPageGuestBookings, AppRoutes.guestBookings),
      (accessPageFinanceOverview, AppRoutes.finance),
      (accessPageReportOverview, AppRoutes.reports),
      (accessPageMaintenance, AppRoutes.maintenance),
      (accessPageStaff, AppRoutes.usersRoles),
    ];
    for (final (page, route) in order) {
      if (canViewPage(page)) return route;
    }
    return AppRoutes.profile;
  }

  SessionState copyWith({
    AppUser? user,
    Facility? facility,
    String? baseRole,
    Set<String>? permissions,
    PlanSnapshot? plan,
    bool? isLoading,
  }) {
    return SessionState(
      user: user ?? this.user,
      facility: facility ?? this.facility,
      baseRole: baseRole ?? this.baseRole,
      permissions: permissions ?? this.permissions,
      plan: plan ?? this.plan,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

/// The single place that resolves "who is signed in, which facility they
/// operate, and what they may do there" — the mobile equivalent of the web's
/// useCurrentUser() + getFacilityContext() pairing.
class SessionController extends Notifier<SessionState> {
  @override
  SessionState build() {
    ref.listen(authStateProvider, (previous, next) {
      // Reloading the whole session costs a request. Skip the events that cannot have changed it: a routine token renewal, and
      // "signed in" for the person who is already loaded (the app coming back to the front re-announces it).
      final event = next.value?.event;
      final userId = next.value?.session?.user.id;
      if (event == AuthChangeEvent.tokenRefreshed) return;
      if (event == AuthChangeEvent.signedIn && userId != null && userId == state.user?.id && !state.isLoading) return;
      refresh();
    });
    Future.microtask(refresh);
    return const SessionState();
  }

  bool _resolvedOnce = false;

  /// Reloads that arrive while one is already running are folded into ONE more run afterwards, instead of each starting its own
  /// set of requests (at start-up the initial load and the auth event used to do the work twice).
  Future<void>? _inFlight;
  bool _refreshAgain = false;
  String? _loginRecordedFor;

  Future<void> refresh() {
    final running = _inFlight;
    if (running != null) {
      _refreshAgain = true;
      return running;
    }
    return _inFlight = _runRefreshes().whenComplete(() => _inFlight = null);
  }

  Future<void> _runRefreshes() async {
    do {
      _refreshAgain = false;
      await _refreshOnce();
    } while (_refreshAgain);
  }

  Future<void> _refreshOnce() async {
    if (!_resolvedOnce) state = state.copyWith(isLoading: true);

    final authRepo = ref.read(authRepositoryProvider);
    // First start of a signed-in person: open at once from what was saved last time, then let the fresh answer below replace it.
    // (Only for the screen routing; every request is still checked by the database itself.)
    if (!_resolvedOnce && ref.read(supabaseClientProvider).auth.currentUser != null) {
      final saved = await ref.read(sessionRepositoryProvider).cached();
      if (saved != null) {
        final quick = await authRepo.getCurrentUser(profileRow: saved.profile);
        if (quick != null && !_resolvedOnce) {
          state = SessionState(user: quick, facility: saved.facility, baseRole: saved.baseRole, permissions: saved.permissions, plan: saved.plan, isLoading: false);
        }
      }
    }
    // One request for profile, facility, role, permissions and plan (null when unavailable: the fallback below does it the long way).
    final signedIn = ref.read(supabaseClientProvider).auth.currentUser != null;
    final bundle = signedIn ? await ref.read(sessionRepositoryProvider).fetch() : null;
    final user = await authRepo.getCurrentUser(profileRow: bundle?.profile);

    Facility? facility;
    String? baseRole;
    var permissions = const <String>{};
    PlanSnapshot? plan;

    if (user != null && bundle != null) {
      facility = bundle.facility;
      baseRole = bundle.baseRole;
      permissions = bundle.permissions;
      plan = bundle.plan;
      // The "last signed in" stamp only needs writing once per person per app start, not on every reload.
      if (facility != null && _loginRecordedFor != user.id) {
        _loginRecordedFor = user.id;
        ref.read(staffRepositoryProvider).recordMyLogin();
      }
    } else if (user != null) {
      facility = await ref.read(facilityRepositoryProvider).getFacility();
      if (facility != null) {
        final client = ref.read(supabaseClientProvider);
        final assignment = await client
            .from('facility_users')
            .select('role')
            .eq('facility_id', facility.id)
            .eq('user_id', user.id)
            .maybeSingle();
        baseRole = (assignment?['role'] as String?) ?? (facility.ownerId == user.id ? 'owner' : null);
        final staff = ref.read(staffRepositoryProvider);
        permissions = (await staff.myFacilityPermissions(facility.id)).toSet();
        await staff.recordMyLogin(); // last-login stamp for the Staff list
        plan = await ref.read(planRepositoryProvider).myPlan(facility.id);
      }
    }

    _resolvedOnce = true;
    state = SessionState(
      user: user,
      facility: facility,
      baseRole: baseRole,
      permissions: permissions,
      plan: plan,
      isLoading: false,
    );
  }

  Future<void> signOut() async {
    _resolvedOnce = true;
    state = const SessionState(isLoading: false);
    ref.read(sessionRepositoryProvider).forget();
    try {
      await ref.read(authRepositoryProvider).logout();
    } catch (_) {}
  }
}

final sessionControllerProvider = NotifierProvider<SessionController, SessionState>(
  SessionController.new,
);
