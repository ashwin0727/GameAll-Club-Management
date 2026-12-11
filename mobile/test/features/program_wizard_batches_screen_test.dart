import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:gameall_club_mobile/core/theme/app_theme.dart';
import 'package:gameall_club_mobile/data/models/coaching.dart';
import 'package:gameall_club_mobile/data/models/facility.dart';
import 'package:gameall_club_mobile/data/models/playing_area.dart';
import 'package:gameall_club_mobile/data/models/sport.dart';
import 'package:gameall_club_mobile/data/repositories/coaching_repository.dart';
import 'package:gameall_club_mobile/data/repositories/playing_area_repository.dart';
import 'package:gameall_club_mobile/data/repositories/repository_providers.dart';
import 'package:gameall_club_mobile/data/repositories/sports_repository.dart';
import 'package:gameall_club_mobile/features/authentication/session_controller.dart';
import 'package:gameall_club_mobile/features/coaching/coaching_program_wizard_screen.dart';

/// The Create Program wizard's Batches step: a default batch is always there, "Add Another Batch" adds a full section, and only the
/// added ones can be deleted.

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
  SessionState build() => SessionState(facility: _facility(), baseRole: 'owner', isLoading: false);
}

class _FakeAreas implements PlayingAreaRepository {
  @override
  Future<List<PlayingArea>> getPlayingAreas(String facilityId) async => const [
        PlayingArea(
          id: 'court-1',
          facilityId: 'facility-1',
          facilitySportId: 'fs-1',
          sportId: 'sport-1',
          name: 'Court 1',
          areaType: 'INDOOR',
          status: 'ACTIVE',
          bookingEnabled: true,
          archived: false,
          displayOrder: 0,
        ),
      ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSports implements SportsRepository {
  @override
  Future<List<Sport>> getActiveSports() async => const [Sport(id: 'sport-1', name: 'Badminton', code: 'BADMINTON', icon: '🏸', description: '', isActive: true)];

  @override
  Future<List<FacilitySport>> getFacilitySports(String facilityId) async => const [FacilitySport(id: 'fs-1', facilityId: 'facility-1', sportId: 'sport-1', enabled: true)];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCoaching implements CoachingRepository {
  @override
  Future<List<CoachOption>> listCoachOptions(String facilityId) async => const [CoachOption(id: 'coach-1', name: 'Ravi')];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _openBatchesStep(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionControllerProvider.overrideWith(_FakeSession.new),
        playingAreaRepositoryProvider.overrideWithValue(_FakeAreas()),
        sportsRepositoryProvider.overrideWithValue(_FakeSports()),
        coachingRepositoryProvider.overrideWithValue(_FakeCoaching()),
      ],
      child: MaterialApp(theme: AppTheme.light(), home: const CoachingProgramWizardScreen()),
    ),
  );
  await tester.pumpAndSettle();

  // Step 1: a name, a description and a sport.
  await tester.enterText(find.widgetWithText(TextField, 'Program Name *'), 'Junior Badminton');
  await tester.enterText(find.byType(TextField).at(1), 'Weekly training for juniors');
  await tester.tap(find.text('Sport *'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Badminton').last);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Next'));
  await tester.pumpAndSettle();
  // Step 2: the defaults are valid.
  await tester.tap(find.text('Next'));
  await tester.pumpAndSettle();
}

void main() {
  _batchShortcutTests();
  testWidgets('the Batches step starts with one default batch that has no delete, and an Add Another Batch button', (tester) async {
    await _openBatchesStep(tester);
    expect(find.text('Batch 1'), findsOneWidget);
    expect(find.text('Batch 2'), findsNothing);
    expect(find.text('Batch Name *'), findsOneWidget);
    expect(find.textContaining('Coaching Days Per Week', findRichText: true), findsOneWidget);
    expect(find.text('Start Time *'), findsOneWidget);
    expect(find.text('End Time *'), findsOneWidget);
    expect(find.text('Court *'), findsOneWidget);
    expect(find.text('Coach'), findsOneWidget);
    expect(find.text('Add Another Batch'), findsOneWidget);
    expect(find.text('Delete'), findsNothing); // never on the default batch
    expect(tester.takeException(), isNull);
  });

  testWidgets('Add Another Batch adds a whole section with a Delete; deleting it leaves the default batch alone', (tester) async {
    await _openBatchesStep(tester);
    await tester.ensureVisible(find.text('Add Another Batch'));
    await tester.tap(find.text('Add Another Batch'));
    await tester.pumpAndSettle();

    expect(find.text('Batch 1'), findsOneWidget);
    expect(find.text('Batch 2'), findsOneWidget);
    expect(find.text('Batch Name *'), findsNWidgets(2));
    expect(find.text('Delete'), findsOneWidget); // only on the second batch

    await tester.ensureVisible(find.text('Delete'));
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Batch 2'), findsNothing);
    expect(find.text('Batch 1'), findsOneWidget);
    expect(find.text('Delete'), findsNothing);
  });
}

Future<void> _openCopy(WidgetTester tester, ProgramDetail source) async {
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionControllerProvider.overrideWith(_FakeSession.new),
        playingAreaRepositoryProvider.overrideWithValue(_FakeAreas()),
        sportsRepositoryProvider.overrideWithValue(_FakeSports()),
        coachingRepositoryProvider.overrideWithValue(_FakeCoaching()),
      ],
      child: MaterialApp(theme: AppTheme.light(), home: CoachingProgramWizardScreen(copyFrom: source)),
    ),
  );
  await tester.pumpAndSettle();
}

void _batchShortcutTests() {
  testWidgets('Create similar starts from the program: name, sport and its batches carry over', (tester) async {
    final source = ProgramDetail(
      id: 'p1',
      name: 'Junior Badminton',
      facilitySportId: 'fs-1',
      level: 'Intermediate',
      ageGroup: '7-10',
      category: 'GROUP',
      description: 'Weekly juniors',
      defaultDurationMinutes: 60,
      defaultCapacity: 12,
      sessionCount: 36,
      defaultPriceMinor: 450000,
      isMembershipIncluded: false,
      status: ProgramStatus.active,
      createdAt: '2026-09-01',
      activeStudents: 3,
      totalEnrollments: 5,
      scheduledSessions: 10,
      completedSessions: 20,
      sessionsPerWeek: 3,
      batches: const [
        ProgramBatch(
          id: 'b1',
          name: 'Morning',
          daysOfWeek: [1, 3, 5],
          startTime: '06:00:00',
          endTime: '07:00:00',
          capacity: 12,
          status: 'ACTIVE',
          courtId: 'court-1',
          courtName: 'Court 1',
          coachId: 'coach-1',
          coachName: 'Ravi',
        ),
      ],
    );
    await _openCopy(tester, source);
    expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Program Name *')).controller!.text, 'Junior Badminton');
    expect(find.textContaining('Starting from'), findsOneWidget);
    expect(find.textContaining('Same name as the program you copied'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Program Name *'), 'Junior Badminton Term 2');
    await tester.pump();
    expect(find.textContaining('Same name as the program you copied'), findsNothing);
    // Step 1 is already complete (name, description, sport), so it can go straight on to the batches.
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Batch Name *')).controller!.text, 'Morning');
    final selected = tester.widgetList<FilterChip>(find.byType(FilterChip)).where((c) => c.selected).map((c) => (c.label as Text).data).toList();
    expect(selected, ['Mon', 'Wed', 'Fri']);
    expect(find.text('Batch 2'), findsNothing); // one batch carried over, not one extra
  });

  testWidgets('a day shortcut fills the batch days, only offering sets that match Sessions Per Week (3)', (tester) async {
    await _openBatchesStep(tester);
    // Sessions Per Week defaults to 3 → only the 3-day shortcuts are offered.
    expect(find.byKey(const ValueKey('day-preset-Mon · Wed · Fri')), findsOneWidget);
    expect(find.byKey(const ValueKey('day-preset-Tue · Thu · Sat')), findsOneWidget);
    expect(find.byKey(const ValueKey('day-preset-Mon–Fri')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('day-preset-Mon · Wed · Fri')));
    await tester.pumpAndSettle();
    final selected = tester.widgetList<FilterChip>(find.byType(FilterChip)).where((c) => c.selected).map((c) => (c.label as Text).data).toList();
    expect(selected, ['Mon', 'Wed', 'Fri']);
    // Tapping it again clears the days.
    await tester.tap(find.byKey(const ValueKey('day-preset-Mon · Wed · Fri')));
    await tester.pumpAndSettle();
    expect(tester.widgetList<FilterChip>(find.byType(FilterChip)).where((c) => c.selected), isEmpty);
  });

  testWidgets('Duplicate adds a second batch after the first, same days and court, in the following hour', (tester) async {
    await _openBatchesStep(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Batch Name *'), 'Evening');
    await tester.tap(find.byKey(const ValueKey('day-preset-Mon · Wed · Fri')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('duplicate-batch-0')));
    await tester.tap(find.byKey(const ValueKey('duplicate-batch-0')));
    await tester.pumpAndSettle();
    expect(find.text('Batch 2'), findsOneWidget);
    // The copy is named after the original and sits in the slot that follows (4:00 PM–5:00 PM → 5:00 PM–6:00 PM).
    expect(find.widgetWithText(TextField, 'Evening 2'), findsOneWidget);
    expect(find.text('5:00 PM'), findsWidgets);
    expect(find.text('6:00 PM'), findsWidgets);
  });
}
