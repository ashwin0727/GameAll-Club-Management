import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gameall_club_mobile/core/routing/app_routes.dart';
import 'package:gameall_club_mobile/features/setup_progress/setup_progress.dart';
import 'package:gameall_club_mobile/features/setup_progress/setup_progress_popup.dart';
import 'package:gameall_club_mobile/features/setup_progress/setup_prompt_content.dart';

SetupProgress p({int? plans = 1, int? members = 1, int? programs = 1, int? coaches = 1, int? students = 1}) =>
    SetupProgress(plans: plans, members: members, programs: programs, coaches: coaches, students: students);

void main() {
  group('chooseSetupPrompts', () {
    test('gives one popup per module that still has set-up to do, Memberships first', () {
      expect(chooseSetupPrompts(p(plans: 0, programs: 0)), [SetupPrompt.noPlan, SetupPrompt.noProgram]);
      expect(chooseSetupPrompts(p(plans: 0)), [SetupPrompt.noPlan]);
      expect(chooseSetupPrompts(p(programs: 0)), [SetupPrompt.noProgram]);
    });
    test('asks for people once the set-up exists', () {
      expect(chooseSetupPrompts(p(members: 0)), [SetupPrompt.noMembers]);
      expect(chooseSetupPrompts(p(coaches: 0)), [SetupPrompt.noCoach]);
      expect(chooseSetupPrompts(p(students: 0)), [SetupPrompt.noStudents]);
      expect(chooseSetupPrompts(p(members: 0, students: 0)), [SetupPrompt.noMembers, SetupPrompt.noStudents]);
      expect(chooseSetupPrompts(p(coaches: 0, students: 0)), [SetupPrompt.noCoach]);
      expect(chooseSetupPrompts(p(plans: 0, members: 0)), [SetupPrompt.noPlan]);
    });
    test('says nothing when all in place or the module is hidden', () {
      expect(chooseSetupPrompts(p()), isEmpty);
      expect(chooseSetupPrompts(p(plans: null, members: null)), isEmpty);
      expect(chooseSetupPrompts(const SetupProgress(plans: 0, members: 0)), [SetupPrompt.noPlan]);
    });
    test('parses junk as unknown', () {
      final s = SetupProgress.fromJson({'plans': 2, 'members': 0});
      expect((s.plans, s.members, s.programs), (2, 0, null));
      expect(SetupProgress.fromJson('x').plans, isNull);
    });
  });

  Future<void> open(WidgetTester tester, List<SetupPrompt> prompts, void Function(String?) done) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => done(await showDialog<String>(context: context, builder: (_) => SetupPromptDialog(contents: [for (final x in prompts) promptContent(x)]))),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('one popup: no slide controls, a close X, Maybe Later, and the button returns its route', (tester) async {
    String? result = 'unset';
    await open(tester, [SetupPrompt.noPlan], (r) => result = r);
    expect(find.textContaining('Create a Plan for Memberships'), findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);
    expect(find.text('Maybe Later'), findsOneWidget);
    expect(find.byTooltip('Next'), findsNothing);
    await tester.tap(find.byKey(ValueKey('setup-popup-cta-${AppRoutes.membershipPlanNew}')));
    await tester.pumpAndSettle();
    expect(result, AppRoutes.membershipPlanNew);
  });

  testWidgets('two popups are slides: Next shows the coaching one, whose button goes to the program page', (tester) async {
    String? result = 'unset';
    await open(tester, [SetupPrompt.noPlan, SetupPrompt.noProgram], (r) => result = r);
    expect(find.textContaining('Create a Plan for Memberships'), findsOneWidget);
    expect(find.byKey(const ValueKey('setup-popup-dot-1')), findsOneWidget);
    await tester.tap(find.byTooltip('Next'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Start a Coaching Program'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('setup-popup-cta-${AppRoutes.coachingProgramNew}')));
    await tester.pumpAndSettle();
    expect(result, AppRoutes.coachingProgramNew);
  });

  testWidgets('X closes without going anywhere', (tester) async {
    String? result = 'unset';
    await open(tester, [SetupPrompt.noMembers, SetupPrompt.noStudents], (r) => result = r);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(result, isNull);
  });
  testWidgets('fits a small phone (390 x 700) with slides, without overflowing', (tester) async {
    await open(tester, [SetupPrompt.noPlan, SetupPrompt.noProgram], (_) {});
    tester.view.physicalSize = const Size(780, 1400);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Next'), findsOneWidget);
  });
}
