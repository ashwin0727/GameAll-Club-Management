import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gameall_club_mobile/core/access/access.dart';
import 'package:gameall_club_mobile/core/theme/app_theme.dart';
import 'package:gameall_club_mobile/features/staff/page_access_matrix.dart';

Future<Set<String> Function()> _show(WidgetTester tester, {Set<String> start = const {}, Size size = const Size(390, 844), bool Function(String)? canGrant}) async {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  var selected = {...start};
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    home: StatefulBuilder(
      builder: (context, setState) => Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: PageAccessMatrix(selected: selected, canGrant: canGrant ?? (_) => true, onChanged: (n) => setState(() => selected = n)),
        ),
      ),
    ),
  ));
  return () => selected;
}

void main() {
  testWidgets('groups start folded, say what is on inside, and open on tap', (tester) async {
    await _show(tester);
    expect(find.byKey(const ValueKey('group-Finance')), findsOneWidget);
    expect(find.byKey(const ValueKey('level-REFUNDS')), findsNothing, reason: 'folded');
    expect(find.textContaining('0 of ${accessPages.length} pages on'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('group-Finance')));
    await tester.tap(find.byKey(const ValueKey('group-Finance')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('level-REFUNDS')), findsOneWidget);
  });

  testWidgets('picking View then Edit on a page rewrites its keys, and the summary follows', (tester) async {
    final get = await _show(tester);
    await tester.enterText(find.byType(TextField), 'refunds');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('level-REFUNDS-view')));
    await tester.pumpAndSettle();
    final page = accessPageFor('REFUNDS')!;
    expect(get(), containsAll(page.viewKeys));
    expect(accessLevelFor(page, get(), isOwner: false), AccessLevel.view);
    await tester.tap(find.byKey(const ValueKey('level-REFUNDS-edit')));
    await tester.pumpAndSettle();
    expect(accessLevelFor(page, get(), isOwner: false), AccessLevel.edit);
    await tester.tap(find.byKey(const ValueKey('level-REFUNDS-none')));
    await tester.pumpAndSettle();
    expect(accessLevelFor(page, get(), isOwner: false), AccessLevel.none);
  });

  testWidgets('search finds a page by name, opens its group, and says so when nothing matches', (tester) async {
    await _show(tester);
    await tester.enterText(find.byType(TextField), 'refund');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('level-REFUNDS')), findsOneWidget);
    expect(find.byKey(const ValueKey('group-Maintenance')), findsNothing, reason: 'unrelated groups hide');
    await tester.enterText(find.byType(TextField), 'zzzz-nothing');
    await tester.pumpAndSettle();
    expect(find.textContaining('No page matches'), findsOneWidget);
  });

  testWidgets('a level the editor may not grant cannot be picked', (tester) async {
    final get = await _show(tester, canGrant: (k) => k.endsWith('_VIEW') || !k.contains('_'));
    await tester.enterText(find.byType(TextField), 'refund');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('level-REFUNDS-edit')));
    await tester.pumpAndSettle();
    final page = accessPageFor('REFUNDS')!;
    if (!page.editKeys.every((k) => k.endsWith('_VIEW'))) {
      expect(accessLevelFor(page, get(), isOwner: false), isNot(AccessLevel.edit));
    }
  });

  testWidgets('"Set all pages" to View switches every page on at View', (tester) async {
    final get = await _show(tester);
    await tester.tap(find.text('Set all').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('All View'));
    await tester.pumpAndSettle();
    for (final p in accessPages) {
      expect(accessLevelFor(p, get(), isOwner: false), AccessLevel.view, reason: p.key);
    }
  });

  testWidgets('every group opened fits a 320 px phone at large text without overflow', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _show(tester, size: const Size(320, 640));
    await tester.ensureVisible(find.text('Expand all'));
    await tester.tap(find.text('Expand all'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
