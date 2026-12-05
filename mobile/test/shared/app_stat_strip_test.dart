import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gameall_club_mobile/core/theme/app_theme.dart';
import 'package:gameall_club_mobile/shared/widgets/app_stat_strip.dart';

Future<void> _show(WidgetTester tester, Widget child, {Size size = const Size(390, 844)}) async {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: SingleChildScrollView(child: child))),
  ));
}

List<AppStatItem> _items(int n) => [for (var i = 0; i < n; i++) AppStatItem(label: 'Label $i', value: '${i + 1}')];

void main() {
  test('columns: up to three in a row, four as 2x2 on a phone, four across when wide', () {
    expect(statStripColumns(2, 358), 2);
    expect(statStripColumns(3, 288), 3);
    expect(statStripColumns(4, 358), 2);
    expect(statStripColumns(4, 288), 2);
    expect(statStripColumns(4, 700), 4);
    expect(statStripColumns(6, 358), 2);
    expect(statStripColumns(6, 700), 3);
  });

  testWidgets('four figures form a 2x2 block of equal cells, each value above its own label', (tester) async {
    await _show(tester, AppStatStrip(items: _items(4)));
    final a = tester.getRect(find.text('Label 0'));
    final b = tester.getRect(find.text('Label 1'));
    final c = tester.getRect(find.text('Label 2'));
    expect(a.left, c.left); // same column
    expect(a.top, b.top); // same row
    expect(c.top, greaterThan(a.top)); // second row below
    // every value sits directly above its label, in the same cell
    for (var i = 0; i < 4; i++) {
      final v = tester.getRect(find.text('${i + 1}'));
      final l = tester.getRect(find.text('Label $i'));
      expect(v.left, l.left);
      expect(v.bottom, lessThanOrEqualTo(l.top));
    }
    // equal widths: the second column starts at half of the card
    final card = tester.getRect(find.byType(AppStatStrip));
    expect((b.left - card.left) > card.width / 2 - 1, isTrue);
  });

  testWidgets('a lone figure is one line, not a box of empty space', (tester) async {
    await _show(tester, AppStatStrip(items: _items(1)));
    expect(tester.getSize(find.byType(AppStatStrip)).height, lessThan(70));
  });

  testWidgets('every count from 1 to 6 fits a 320 px phone at large text without overflow', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (var n = 1; n <= 6; n++) {
      await _show(tester, AppStatStrip(items: [
        for (var i = 0; i < n; i++) AppStatItem(label: 'Total enrollments', value: '₹1,25,000', hint: 'this month'),
      ]), size: const Size(320, 568));
      expect(tester.takeException(), isNull, reason: '$n figures');
    }
  });

  testWidgets('the loading shape builds for each count', (tester) async {
    for (var n = 1; n <= 6; n++) {
      await _show(tester, AppStatStripSkeleton(count: n));
      expect(tester.takeException(), isNull, reason: '$n');
    }
  });
}
