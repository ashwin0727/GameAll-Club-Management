import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gameall_club_mobile/core/theme/app_theme.dart';
import 'package:gameall_club_mobile/data/models/coaching.dart';
import 'package:gameall_club_mobile/features/coaching/availability_logic.dart';
import 'package:gameall_club_mobile/features/coaching/coach_availability_editor.dart';

AvailabilityWindow _w(int d, String s, String e) => AvailabilityWindow(dayOfWeek: d, startTime: s, endTime: e);

void main() {
  group('availability logic', () {
    test('applyTimeToDays gives each chosen day exactly one window and leaves the others alone', () {
      final out = applyTimeToDays([_w(1, '09:00', '10:00'), _w(1, '17:00', '18:00'), _w(0, '08:00', '09:00')], weekdaysOnly, '16:00', '20:00');
      expect(out.where((w) => weekdaysOnly.contains(w.dayOfWeek)).length, 5);
      expect(windowsOn(out, 1).single.startTime, '16:00');
      expect(windowsOn(out, 0).single.startTime, '08:00'); // Sunday untouched
    });

    test('copyDayToAllDays repeats a day\'s windows on every other day', () {
      final out = copyDayToAllDays([_w(2, '06:00', '08:00'), _w(2, '17:00', '19:00'), _w(4, '10:00', '11:00')], 2);
      for (final d in weekOrder) {
        expect(windowsOn(out, d).map((w) => w.startTime), ['06:00', '17:00'], reason: 'day $d');
      }
      expect(isSameEveryDay(out), isTrue);
    });

    test('nextWindowFor starts with the evening default, then follows the last window, and stops at midnight', () {
      expect(nextWindowFor([], 3)!.startTime, '16:00');
      final next = nextWindowFor([_w(3, '16:00', '18:00')], 3)!;
      expect(next.startTime, '19:00');
      expect(next.endTime, '21:00');
      expect(nextWindowFor([_w(3, '21:00', '23:00')], 3), isNull);
    });

    test('sortedWindows lists Monday first and Sunday last', () {
      final out = sortedWindows([_w(0, '09:00', '10:00'), _w(1, '09:00', '10:00'), _w(6, '09:00', '10:00')]);
      expect(out.map((w) => w.dayOfWeek), [1, 6, 0]);
    });
  });

  Future<void> show(WidgetTester tester, List<AvailabilityWindow> initial, {Size size = const Size(390, 844)}) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: CoachAvailabilityEditor(coachId: 'c1', initial: initial, canManage: true, onSaved: () {}),
          ),
        ),
      ),
    ));
  }

  testWidgets('same time for the weekdays: pick Mon–Fri, apply, and every weekday shows it', (tester) async {
    await show(tester, const []);
    expect(find.text('Not available'), findsNWidgets(7));
    await tester.tap(find.byKey(const ValueKey('bulk-weekdays')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const ValueKey('bulk-apply')));
    expect(find.text('Apply to 5 days'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('bulk-apply')));
    await tester.pump();
    expect(find.text('Not available'), findsNWidgets(2)); // Sat + Sun
    expect(find.text('16:00'), findsNWidgets(5 + 1)); // five rows + the "From" box of the panel
    expect(find.text('Pick the days first'), findsOneWidget); // selection cleared after applying
  });

  testWidgets('"Every day" then apply fills all seven days', (tester) async {
    await show(tester, const []);
    await tester.tap(find.byKey(const ValueKey('bulk-all')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const ValueKey('bulk-apply')));
    await tester.tap(find.byKey(const ValueKey('bulk-apply')));
    await tester.pump();
    expect(find.text('Not available'), findsNothing);
  });

  testWidgets('a day can be copied to every other day, and a window can be added or removed', (tester) async {
    await show(tester, [_w(1, '07:00', '09:00')]);
    expect(find.text('Not available'), findsNWidgets(6));
    await tester.ensureVisible(find.byKey(const ValueKey('day-1-copy')));
    await tester.tap(find.byKey(const ValueKey('day-1-copy')));
    await tester.pump();
    expect(find.text('Not available'), findsNothing);

    await tester.ensureVisible(find.byKey(const ValueKey('day-2-add')));
    await tester.tap(find.byKey(const ValueKey('day-2-add')));
    await tester.pump();
    expect(find.byKey(const ValueKey('win-2-10:00-start')), findsOneWidget); // after 09:00 + 1 h

    await tester.ensureVisible(find.byKey(const ValueKey('win-2-10:00-remove')));
    await tester.tap(find.byKey(const ValueKey('win-2-10:00-remove')));
    await tester.pump();
    expect(find.byKey(const ValueKey('win-2-10:00-start')), findsNothing);
  });

  testWidgets('fits a 320 px phone at large text without overflow', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await show(tester, [_w(1, '06:00', '08:00'), _w(1, '17:00', '19:00'), _w(5, '16:00', '20:00')], size: const Size(320, 640));
    expect(tester.takeException(), isNull);
  });
}
