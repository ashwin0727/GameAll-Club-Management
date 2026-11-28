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
  tester.view.physicalSize = const Size(390, 900);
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
