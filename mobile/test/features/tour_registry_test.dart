import 'package:flutter_test/flutter_test.dart';
import 'package:gameall_club_mobile/core/routing/app_routes.dart';
import 'package:gameall_club_mobile/features/tour/tour_models.dart';
import 'package:gameall_club_mobile/features/tour/tour_registry.dart';

void main() {
  test('has unique tour keys, all in the shape the database and the web share', () {
    final keys = allTours.map((t) => t.key).toList();
    expect(keys.toSet().length, keys.length);
    expect(keys, contains('welcome'));
    expect(keys.where((k) => k != 'welcome').every((k) => k.startsWith('page:')), isTrue);
    // the web registry's keys: a tour seen on one is not shown again on the other
    for (final k in ['page:home', 'page:calendar', 'page:guest-bookings', 'page:memberships', 'page:expenses', 'page:coaching-programs', 'page:coaching-students']) {
      expect(keys, contains(k));
    }
  });

  test('every step is short enough to read in a small card, with unique ids per tour', () {
    for (final t in allTours) {
      expect(t.steps, isNotEmpty, reason: t.key);
      expect(t.steps.length, lessThanOrEqualTo(8), reason: t.key);
      final ids = t.steps.map((s) => s.id).toList();
      expect(ids.toSet().length, ids.length, reason: t.key);
      for (final s in t.steps) {
        expect(s.title.length, lessThanOrEqualTo(40), reason: '${t.key}/${s.id}');
        expect(s.body.length, lessThanOrEqualTo(200), reason: '${t.key}/${s.id}');
      }
    }
  });

  test('the welcome tour opens with a message, so it never starts on a missing element', () {
    expect(welcomeTour.steps.first.targetId, isNull);
  });

  test('finds the tour of a page, and none for sign-in, setup, wizards or detail screens', () {
    expect(tourForPath(AppRoutes.bookings)?.key, 'page:calendar');
    expect(tourForPath('${AppRoutes.financeExpenses}/')?.key, 'page:expenses');
    expect(tourForPath(AppRoutes.reportsRevenue)?.key, 'page:report-detail');
    expect(isTourPage(AppRoutes.dashboard), isTrue);
    for (final p in [AppRoutes.signIn, AppRoutes.splash, AppRoutes.onboardingFacility, AppRoutes.setPassword, AppRoutes.coachingProgramNew, '/coaching/programs/abc']) {
      expect(isTourPage(p), isFalse, reason: p);
    }
  });

  test('the state parser treats anything unexpected as no tour', () {
    expect(TourState.fromJson(null).active, isFalse);
    expect(TourState.fromJson('x').active, isFalse);
    final s = TourState.fromJson({'active': true, 'seen': ['welcome', 3, 'page:home']});
    expect(s.active, isTrue);
    expect(s.seen, {'welcome', 'page:home'});
    expect(s.withSeen('page:calendar').seen, contains('page:calendar'));
    expect(s.inactive.active, isFalse);
  });
}
