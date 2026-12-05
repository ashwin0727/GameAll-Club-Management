import 'package:flutter_test/flutter_test.dart';
import 'package:gameall_club_mobile/core/access/access.dart';
import 'package:gameall_club_mobile/core/routing/app_routes.dart';
import 'package:gameall_club_mobile/features/authentication/session_controller.dart';

/// What a staff login can open and do, decided only by the role's permissions — the same rules the router, the bottom bar
/// and the menus read.
SessionState _staff(Set<String> keys) => SessionState(baseRole: 'staff', permissions: keys, isLoading: false);

Set<String> _level(String pageKey, AccessLevel level) => withPageLevel(<String>{}, accessPageFor(pageKey)!, level);

void main() {
  test('a role with only Calendar (View) opens the Calendar, lands there, and nothing else', () {
    final s = _staff(_level(accessPageCalendar, AccessLevel.view));
    expect(s.canAccessPath(AppRoutes.bookings), isTrue);
    expect(s.canAccessPath(AppRoutes.dashboard), isFalse);
    expect(s.canAccessPath(AppRoutes.finance), isFalse);
    expect(s.canAccessPath(AppRoutes.usersRoles), isFalse);
    expect(s.canAccessPath(AppRoutes.refunds), isFalse);
    expect(s.landingRoute, AppRoutes.bookings, reason: 'no Today, so the first page they can open');
  });

  test('View never opens a create / edit / record screen; Edit does', () {
    final view = _staff(_level(accessPageFinanceExpenses, AccessLevel.view));
    final edit = _staff(_level(accessPageFinanceExpenses, AccessLevel.edit));
    expect(view.canAccessPath(AppRoutes.financeExpenses), isTrue);
    expect(view.canEditPage(accessPageFinanceExpenses), isFalse);
    expect(edit.canEditPage(accessPageFinanceExpenses), isTrue);
    expect(view.canAccessPath('${AppRoutes.financeExpenses}/new'), isFalse);
    expect(edit.canAccessPath('${AppRoutes.financeExpenses}/new'), isTrue);

    final payView = _staff(_level(accessPageFinancePayments, AccessLevel.view));
    expect(payView.canAccessPath('/finance/pending-payments/abc/record'), isFalse);
    expect(_staff(_level(accessPageFinancePayments, AccessLevel.edit)).canAccessPath('/finance/pending-payments/abc/record'), isTrue);
  });

  test('a role with nothing granted lands on Profile and opens no guarded page', () {
    final s = _staff(<String>{});
    expect(s.landingRoute, AppRoutes.profile);
    for (final p in [AppRoutes.dashboard, AppRoutes.bookings, AppRoutes.guestBookings, AppRoutes.finance, AppRoutes.reports, AppRoutes.refunds, AppRoutes.maintenance, AppRoutes.coaching, AppRoutes.memberships]) {
      expect(s.canAccessPath(p), isFalse, reason: p);
    }
  });

  test('inventory needs its own View key, whatever else the role holds', () {
    final all = <String>{for (final p in accessPages) ...withPageLevel(<String>{}, p, AccessLevel.edit)};
    expect(_staff(all).canAccessPath(AppRoutes.inventory), isFalse);
    expect(_staff(all).canAccessPath(AppRoutes.inventoryItems), isFalse);
    expect(_staff({...all, 'INVENTORY_VIEW'}).canAccessPath(AppRoutes.inventoryVendors), isTrue);
    expect(SessionState(baseRole: 'owner', isLoading: false).canAccessPath(AppRoutes.inventory), isTrue);
  });

  test('the coach switch gives the small coach app whatever else the role holds', () {
    final s = _staff({...withPageLevel(<String>{}, accessPageFor(accessPageCalendar)!, AccessLevel.edit), coachingOwnOnly});
    expect(s.coachLogin, isTrue);
    expect(s.landingRoute, AppRoutes.coaching);
    expect(s.canAccessPath(AppRoutes.bookings), isFalse, reason: 'a coach login ignores other pages');
    expect(s.canAccessPath(AppRoutes.coachingPrograms), isTrue);
  });
}
