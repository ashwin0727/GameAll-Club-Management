import 'package:flutter_test/flutter_test.dart';
import 'package:gameall_club_mobile/data/models/coaching.dart';

void main() {
  test('a Skipped session round-trips and reads as Skipped', () {
    expect(SessionStatus.fromJson('SKIPPED'), SessionStatus.skipped);
    expect(SessionStatus.skipped.toJson(), 'SKIPPED');
    expect(SessionStatus.skipped.label, 'Skipped');
    // a skipped session is not live: it cannot be confirmed, started or rescheduled
    expect(SessionStatus.skipped.isLive, isFalse);
  });

  test('a session the student missed carries their Not Joined mark', () {
    EnrollmentSessionRef ref(String? attendance) => EnrollmentSessionRef.fromJson({
          'id': 's1',
          'startAt': '2026-12-01T10:00:00Z',
          'programName': 'Badminton',
          'courtName': 'Court 1',
          'status': 'COMPLETED',
          'attendance': attendance,
        });
    expect(ref('NOT_JOINED').notJoined, isTrue);
    expect(ref('ENROLLED').notJoined, isFalse);
    expect(ref(null).notJoined, isFalse);
  });

  test('a pending session for the coach prompt reads the database columns', () {
    final p = PendingSession.fromJson({
      'id': 's1',
      'program_name': 'Badminton',
      'batch_name': 'Batch 1',
      'start_at': '2026-12-01T10:00:00Z',
      'end_at': '2026-12-01T11:00:00Z',
      'enrolled_count': 5,
    });
    expect(p.batchName, 'Batch 1');
    expect(p.enrolledCount, 5);
    expect(p.endAt.isAfter(p.startAt), isTrue);
  });
}
