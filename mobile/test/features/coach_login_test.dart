import 'package:flutter_test/flutter_test.dart';

import 'package:gameall_club_mobile/core/access/access.dart';
import 'package:gameall_club_mobile/core/access/coach_login.dart';
import 'package:gameall_club_mobile/core/routing/app_routes.dart';
import 'package:gameall_club_mobile/features/authentication/session_controller.dart';
import 'package:gameall_club_mobile/features/coaching/coaching_hub.dart';

void main() {
  group('coachLoginMayOpen', () {
    test('opens the Coaching hub, Programs, Students, a student, Profile and its common pages', () {
      for (final path in [
        '/coaching',
        '/coaching/programs',
        '/coaching/programs/p1',
        '/coaching/students',
        '/coaching/enrollments/e1',
        '/profile',
        '/profile/hub/personal',
        '/profile/hub/support',
        '/profile/hub/settings',
        '/notifications',
      ]) {
        expect(coachLoginMayOpen(path), isTrue, reason: path);
      }
    });

    test('does not open the overview extras, the club, finance, reports, staff or the profile hub with plan and revenue', () {
      for (final path in [
        '/dashboard',
        '/bookings',
        '/coaching/schedule',
        '/coaching/sessions',
        '/coaching/sessions/s1',
        '/coaching/reports',
        '/coaching/coaches',
        '/memberships',
        '/finance',
        '/finance/pending-payments',
        '/reports',
        '/users-roles',
        '/profile/hub',
        '/profile/hub/facility',
        '/profile/hub/payments',
        '/profile/facility-details',
        '/profile/sports-courts',
      ]) {
        expect(coachLoginMayOpen(path), isFalse, reason: path);
      }
    });

    test('never opens a screen that creates or changes a program or student', () {
      expect(coachLoginMayOpen('/coaching/programs/new'), isFalse);
      expect(coachLoginMayOpen('/coaching/students/new'), isFalse);
    });
  });

  group('a coach login session', () {
    SessionState coach() => SessionState(baseRole: 'staff', permissions: {coachingOwnOnly});

    test('is recognised by the own-only coaching permission, and an owner never is', () {
      expect(coach().coachLogin, isTrue);
      expect(SessionState(baseRole: 'owner', permissions: {coachingOwnOnly}).coachLogin, isFalse);
      expect(SessionState(baseRole: 'staff', permissions: const {}).coachLogin, isFalse);
    });

    test('has Programs and Students (view only) even when the role was given nothing', () {
      final s = coach();
      expect(s.canViewPage(accessPageCoachingPrograms), isTrue);
      expect(s.canViewPage(accessPageCoachingStudents), isTrue);
      expect(s.canEditPage(accessPageCoachingPrograms), isFalse);
    });

    test('lands on Coaching, and may not open anything outside its small set', () {
      final s = coach();
      expect(s.landingRoute, AppRoutes.coaching);
      expect(s.canAccessPath(AppRoutes.dashboard), isFalse);
      expect(s.canAccessPath(AppRoutes.finance), isFalse);
      expect(s.canAccessPath(AppRoutes.coachingSchedule), isFalse);
    });
  });

  test('the coach Students numbers are read from the database shape', () {
    final s = CoachStudentStats.fromJson({'totalStudents': 12, 'activeStudents': 9, 'activeBatches': 3, 'completedBatches': 2});
    expect(s.totalStudents, 12);
    expect(s.activeStudents, 9);
    expect(s.activeBatches, 3);
    expect(s.completedBatches, 2);
  });
}
