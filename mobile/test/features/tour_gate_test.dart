import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gameall_club_mobile/core/routing/app_router.dart';
import 'package:gameall_club_mobile/core/routing/app_routes.dart';
import 'package:gameall_club_mobile/data/models/app_user.dart';
import 'package:gameall_club_mobile/data/models/facility.dart';
import 'package:gameall_club_mobile/features/authentication/session_controller.dart';
import 'package:gameall_club_mobile/features/tour/tour_gate.dart';
import 'package:gameall_club_mobile/features/tour/tour_models.dart';
import 'package:gameall_club_mobile/features/tour/tour_repository.dart';

Facility _facility() => Facility(
      id: 'facility-1',
      ownerId: 'owner-1',
      name: 'Test Arena',
      type: FacilityType.multiSport,
      businessEmail: 'o@x.com',
      businessPhone: '900',
      address: const FacilityAddress(line1: 'a', area: 'b', city: 'c', state: 'd', country: 'India', pinCode: '600001'),
      status: 'ACTIVE',
      onboardingStep: OnboardingStep.completed,
    );

class _FakeSession extends SessionController {
  @override
  SessionState build() => SessionState(
        user: const AppUser(id: 'u1', fullName: 'Asha Rao', email: 'asha@example.com', role: 'admin', onboardingCompleted: true),
        facility: _facility(),
        baseRole: 'owner',
        isLoading: false,
      );
}

class _FakeTours implements TourRepository {
  _FakeTours(this.initial);
  final TourState initial;
  final seen = <String>[];
  int dismissed = 0;

  @override
  Future<TourState> getState() async => initial;
  @override
  Future<void> markSeen(String key) async => seen.add(key);
  @override
  Future<void> dismissAll() async => dismissed++;
}

Future<_FakeTours> _open(WidgetTester tester, TourState state, {String path = AppRoutes.dashboard}) async {
  tester.view.physicalSize = const Size(780, 1688);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final tours = _FakeTours(state);
  final router = GoRouter(initialLocation: path, routes: [
    GoRoute(path: AppRoutes.dashboard, builder: (_, _) => const Scaffold(body: Center(child: Text('home page')))),
    GoRoute(path: AppRoutes.signIn, builder: (_, _) => const Scaffold(body: Center(child: Text('sign-in page')))),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sessionControllerProvider.overrideWith(_FakeSession.new),
      appRouterProvider.overrideWithValue(router),
      tourRepositoryProvider.overrideWithValue(tours),
    ],
    child: MaterialApp.router(
      routerConfig: router,
      builder: (context, child) => TourGate(child: child ?? const SizedBox.shrink()),
    ),
  ));
  // The tour waits a moment for the page to draw.
  await tester.pump(const Duration(milliseconds: 1500));
  await tester.pumpAndSettle();
  return tours;
}

void main() {
  testWidgets('a new email gets the welcome tour on its first page, and it is recorded once closed', (tester) async {
    final tours = await _open(tester, const TourState(active: true, seen: {}));
    expect(find.text('Welcome to GameAll Venue'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tour-close')));
    await tester.pumpAndSettle();
    expect(find.text('Welcome to GameAll Venue'), findsNothing);
    expect(tours.seen, ['welcome']);
  });

  testWidgets('shows nothing to an email that already knows the application', (tester) async {
    final tours = await _open(tester, const TourState(active: false, seen: {}));
    expect(find.byKey(const ValueKey('tour-next')), findsNothing);
    expect(tours.seen, isEmpty);
  });

  testWidgets('does not repeat a tour that was already seen', (tester) async {
    await _open(tester, const TourState(active: true, seen: {'welcome', 'page:home'}));
    expect(find.byKey(const ValueKey('tour-next')), findsNothing);
  });

  testWidgets("'Skip all tours' turns the rest off for this email", (tester) async {
    final tours = await _open(tester, const TourState(active: true, seen: {}));
    await tester.tap(find.byKey(const ValueKey('tour-skip-all')));
    await tester.pumpAndSettle();
    expect(tours.dismissed, 1);
    expect(tours.seen, isEmpty);
    expect(find.byKey(const ValueKey('tour-next')), findsNothing);
  });

  testWidgets('never opens on a sign-in screen', (tester) async {
    await _open(tester, const TourState(active: true, seen: {}), path: AppRoutes.signIn);
    expect(find.byKey(const ValueKey('tour-next')), findsNothing);
  });

  testWidgets('finishing the welcome tour moves straight on to nothing more until the next page', (tester) async {
    final tours = await _open(tester, const TourState(active: true, seen: {}));
    // hello -> nav (no bottom bar here: dropped) -> bell (dropped) -> more: two steps remain
    for (var i = 0; i < 5 && find.byKey(const ValueKey('tour-next')).evaluate().isNotEmpty; i++) {
      final done = find.text('Done');
      if (done.evaluate().isNotEmpty) {
        await tester.tap(done);
        await tester.pumpAndSettle();
        break;
      }
      await tester.tap(find.byKey(const ValueKey('tour-next')));
      await tester.pumpAndSettle();
    }
    expect(tours.seen, contains('welcome'));
  });
}
