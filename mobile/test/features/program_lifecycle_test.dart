import 'package:flutter_test/flutter_test.dart';
import 'package:gameall_club_mobile/data/models/coaching.dart';
import 'package:gameall_club_mobile/features/coaching/program_lifecycle.dart';

void main() {
  final today = DateTime(2026, 11, 28);

  group('programLifecycleAction', () {
    test('offers Start before a program has begun and End while it runs', () {
      expect(programLifecycleAction(status: ProgramStatus.draft, startDate: null, now: today), ProgramLifecycleAction.start);
      expect(programLifecycleAction(status: ProgramStatus.inactive, startDate: '2026-01-01', now: today), ProgramLifecycleAction.start);
      expect(programLifecycleAction(status: ProgramStatus.active, startDate: '2026-12-05', now: today), ProgramLifecycleAction.start);
      expect(programLifecycleAction(status: ProgramStatus.active, startDate: '2026-11-28', now: today), ProgramLifecycleAction.end);
      expect(programLifecycleAction(status: ProgramStatus.active, startDate: '2026-10-01', now: today), ProgramLifecycleAction.end);
      expect(programLifecycleAction(status: ProgramStatus.active, startDate: null, now: today), ProgramLifecycleAction.end);
    });

    test('offers nothing once a program has ended', () {
      expect(programLifecycleAction(status: ProgramStatus.completed, startDate: '2026-01-01', now: today), isNull);
      expect(programLifecycleAction(status: ProgramStatus.archived, startDate: null, now: today), isNull);
    });
  });

  group('ProgramStatus', () {
    test('every server status round-trips (a draft or finished program is no longer read as active)', () {
      for (final s in ['DRAFT', 'ACTIVE', 'PAUSED', 'COMPLETED', 'ARCHIVED', 'INACTIVE']) {
        expect(ProgramStatus.fromJson(s).toJson(), s);
      }
      expect(ProgramStatus.fromJson('COMPLETED').label, 'Completed');
    });
  });

  group('batch timing', () {
    test('formats clock times and orders the days', () {
      expect(clockLabel('16:00:00'), '4:00 PM');
      expect(clockLabel('00:30'), '12:30 AM');
      expect(clockLabel('12:00'), '12:00 PM');
      expect(batchTimingLabel([5, 1, 3], '16:00:00', '17:30:00'), 'Mon, Wed, Fri · 4:00 PM – 5:30 PM');
    });

    test('a session batch row is read from the database shape', () {
      final b = SessionBatch.fromJson({
        'batch_id': 'b1',
        'batch_name': 'Evening',
        'program_id': 'p1',
        'program_name': 'Junior Badminton',
        'days_of_week': [1, 3],
        'start_time': '16:00:00',
        'end_time': '17:00:00',
        'court_name': 'Court 1',
        'coach_name': 'Ravi',
        'program_start_date': '2026-11-01',
        'program_end_date': '2027-02-01',
        'program_status': 'ACTIVE',
        'upcoming_count': 12,
        'total_count': 20,
      });
      expect(b.timingLabel, 'Mon, Wed · 4:00 PM – 5:00 PM');
      expect(b.upcomingCount, 12);
      expect(b.totalCount, 20);
    });
  });
}
