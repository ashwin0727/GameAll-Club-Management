import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:gameall_club_mobile/core/theme/app_theme.dart';
import 'package:gameall_club_mobile/data/models/coaching.dart';
import 'package:gameall_club_mobile/data/models/facility.dart';
import 'package:gameall_club_mobile/data/repositories/coaching_repository.dart';
import 'package:gameall_club_mobile/data/repositories/repository_providers.dart';
import 'package:gameall_club_mobile/features/authentication/session_controller.dart';
import 'package:gameall_club_mobile/features/coaching/coaching_sessions_screen.dart';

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

SessionBatch _batch(String id, String name, List<int> days, String start, String end) => SessionBatch.fromJson({
      'batch_id': id,
      'batch_name': name,
      'program_id': 'p1',
      'program_name': 'Junior Badminton',
      'days_of_week': days,
      'start_time': start,
      'end_time': end,
      'court_name': 'Court 1',
      'coach_name': 'Ravi',
      'program_start_date': '2026-11-01',
      'program_end_date': '2027-02-01',
      'program_status': 'ACTIVE',
      'upcoming_count': 3,
      'total_count': 9,
    });

class _FakeCoaching implements CoachingRepository {
  final batches = [
    _batch('b1', 'Evening Batch', [1, 3, 5], '16:00:00', '17:00:00'),
    _batch('b2', 'Weekend Batch', [6, 0], '08:00:00', '09:30:00'),
  ];
  final asked = <String?>[];

  @override
  Future<List<SessionBatch>> listSessionBatches(String facilityId) async => batches;

  @override
  Future<SessionPage> listBatchSessions({required String facilityId, String? batchId, SessionStatus? status, int limit = 200, int offset = 0}) async {
    asked.add(batchId);
    if (batchId == null) return const SessionPage(sessions: [], totalCount: 0);
    return SessionPage.fromRows([
      {
        'id': 's1',
        'program_id': 'p1',
        'program_name': 'Junior Badminton',
        'coach_id': 'c1',
        'coach_name': 'Ravi',
        'court_id': 'ct1',
        'court_name': 'Court 1',
        'start_at': '2026-12-01T10:30:00Z',
        'end_at': '2026-12-01T11:30:00Z',
        'capacity': 10,
        'enrolled_count': 4,
        'status': 'SCHEDULED',
        'total_count': 1,
      },
    ]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<_FakeCoaching> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _FakeCoaching();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionControllerProvider.overrideWith(_FakeSession.new),
        coachingRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp(theme: AppTheme.light(), home: const CoachingSessionsScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  testWidgets('sessions are listed by batch, each with its name and timings', (tester) async {
    await _pump(tester);
    expect(find.text('Evening Batch'), findsOneWidget);
    expect(find.text('Mon, Wed, Fri · 4:00 PM – 5:00 PM'), findsOneWidget);
    expect(find.text('Weekend Batch'), findsOneWidget);
    expect(find.text('Sun, Sat · 8:00 AM – 9:30 AM'), findsOneWidget);
    // no session rows on the first screen
    expect(find.text('Scheduled'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opening a batch shows that batch sessions, and Back returns to the batches', (tester) async {
    final repo = await _pump(tester);
    await tester.tap(find.text('Evening Batch'));
    await tester.pumpAndSettle();
    expect(repo.asked, contains('b1'));
    expect(find.text('Scheduled'), findsOneWidget); // the session's status badge
    expect(find.text('Weekend Batch'), findsNothing);

    await tester.binding.handlePopRoute(); // the system Back button
    await tester.pumpAndSettle();
    expect(find.text('Weekend Batch'), findsOneWidget);
  });
}
