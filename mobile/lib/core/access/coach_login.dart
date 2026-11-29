import '../routing/app_routes.dart';

/// A "coach login" is a signed-in staff member whose role carries COACHING_OWN_ONLY. They are given a small app: Coaching (only
/// Programs and Students) and Profile. This is the one list of screens they may open; the router, the bottom bar and the menus
/// all read it, so they can never disagree. Mirrors src/features/access/coach-login.ts on the web.
///
/// The database scopes the data itself (migration 0215): a coach only ever receives their own programs and the students in their
/// batches, and never any payment figures.
const _coachLoginPaths = <String>[
  AppRoutes.coaching, // the hub, whose tabs are Programs and Students
  AppRoutes.coachingPrograms,
  AppRoutes.coachingStudents,
  AppRoutes.coachingEnrollments,
  AppRoutes.profile, // the Profile screen itself
  AppRoutes.profilePersonal,
  AppRoutes.profileSupport,
  AppRoutes.profileSettings,
  AppRoutes.notifications,
];

/// Screens that create or change a program or a student: a coach only views.
final _writeSegment = RegExp(r'/(new|add|edit|record|bulk-success)(/|$)');

bool _under(String path, String prefix) => path == prefix || path.startsWith('$prefix/');

/// `/coaching` and `/profile` match only themselves: anything under them that is not listed (the coaching overview's sessions,
/// schedule and reports; the facility and payment settings) stays closed.
bool coachLoginMayOpen(String path) {
  if (_writeSegment.hasMatch(path)) return false;
  for (final allowed in _coachLoginPaths) {
    if (allowed == AppRoutes.coaching || allowed == AppRoutes.profile) {
      if (path == allowed) return true;
    } else if (_under(path, allowed)) {
      return true;
    }
  }
  return false;
}

/// Where a coach login lands: the Coaching hub, which for them opens on Programs.
const coachLoginHome = AppRoutes.coaching;
