import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gameall_club_mobile/features/tour/tour_models.dart';
import 'package:gameall_club_mobile/features/tour/tour_overlay.dart';
import 'package:gameall_club_mobile/features/tour/tour_targets.dart';

const _steps = [
  TourStep(id: 'a', title: 'First', body: 'First body'),
  TourStep(id: 'b', title: 'Second', body: 'Second body'),
  TourStep(id: 'c', title: 'Third', body: 'Third body'),
];

Future<List<TourCloseReason>> _open(WidgetTester tester, {List<TourStep> steps = _steps, Widget? behind, Size size = const Size(390, 844)}) async {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final closed = <TourCloseReason>[];
  // The overlay listens for the system Back button through the app's Router, so it is shown inside one, as in the app.
  final router = GoRouter(routes: [
    GoRoute(
      path: '/',
      builder: (_, _) => Scaffold(
        body: Stack(children: [
          behind ?? const SizedBox.expand(),
          Positioned.fill(child: TourOverlay(steps: steps, onClose: closed.add)),
        ]),
      ),
    ),
  ]);
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  await tester.pumpAndSettle();
  return closed;
}

void main() {
  testWidgets('walks the steps with Next and Back and ends with Done', (tester) async {
    final closed = await _open(tester);
    expect(find.text('STEP 1 OF 3'), findsOneWidget);
    expect(find.text('First'), findsOneWidget);
    expect(find.byKey(const ValueKey('tour-back')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('tour-next')));
    await tester.pumpAndSettle();
    expect(find.text('Second'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tour-back')));
    await tester.pumpAndSettle();
    expect(find.text('First'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tour-next')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tour-next')));
    await tester.pumpAndSettle();
    expect(find.text('Third'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tour-next')));
    await tester.pumpAndSettle();
    expect(closed, [TourCloseReason.done]);
  });

  testWidgets('the close button and the Back key close it, and Skip all says so', (tester) async {
    var closed = await _open(tester);
    await tester.tap(find.byKey(const ValueKey('tour-close')));
    await tester.pumpAndSettle();
    expect(closed, [TourCloseReason.closed]);

    closed = await _open(tester);
    await tester.tap(find.byKey(const ValueKey('tour-skip-all')));
    await tester.pumpAndSettle();
    expect(closed, [TourCloseReason.skipAll]);

    closed = await _open(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(closed, [TourCloseReason.closed]);
  });

  testWidgets('a single step reads as a tip with a Got it button', (tester) async {
    await _open(tester, steps: const [TourStep(id: 'x', title: 'Only', body: 'One thing')]);
    expect(find.text('TIP'), findsOneWidget);
    expect(find.text('Got it'), findsOneWidget);
    expect(find.text('Skip all tours'), findsOneWidget);
  });

  testWidgets('the card never covers the section it explains, and stays on screen', (tester) async {
    const target = Rect.fromLTWH(24, 300, 342, 120);
    final behind = Stack(children: [
      Positioned.fromRect(rect: target, child: const TourTarget(id: 'test.section', child: ColoredBox(color: Colors.blue))),
    ]);
    await _open(tester, steps: const [TourStep(id: 'x', title: 'Section', body: 'This is a section', targetId: 'test.section')], behind: behind);
    final card = tester.getRect(find.byKey(const ValueKey('x')));
    expect(card.overlaps(target), isFalse);
    expect(card.left, greaterThanOrEqualTo(12));
    expect(card.right, lessThanOrEqualTo(390 - 12));
    expect(card.top, greaterThanOrEqualTo(12));
    expect(card.bottom, lessThanOrEqualTo(844 - 12));
  });

  testWidgets('fits a 320 px phone at large text without overflow', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _open(tester, size: const Size(320, 568), steps: const [TourStep(id: 'x', title: 'A fairly long step title here', body: 'A body that runs over a couple of lines so the card has some height to it on a very small phone screen.')]);
    expect(tester.takeException(), isNull);
    final card = tester.getRect(find.byKey(const ValueKey('x')));
    expect(card.left, greaterThanOrEqualTo(12));
    expect(card.right, lessThanOrEqualTo(320 - 12));
    expect(card.bottom, lessThanOrEqualTo(568));
  });
}

