import 'package:flutter_test/flutter_test.dart';
import 'package:gameall_club_mobile/features/coaching/student_dates.dart';

// Dec 2026: 1 Dec is a Tuesday. A Tue/Wed/Thu batch.
const tueWedThu = [2, 3, 4];

void main() {
  group("a student's own end date", () {
    test('12 sessions starting Tue 1 Dec ends Thu 24 Dec', () {
      expect(studentEndDate(tueWedThu, '2026-12-01', 12), '2026-12-24');
    });
    test('is later for a student who joins later', () {
      expect(studentEndDate(tueWedThu, '2026-12-03', 12), '2026-12-30');
    });
    test('counts the start day when it is a batch day, else the next batch day', () {
      expect(nthSessionDate(tueWedThu, '2026-12-01', 1), '2026-12-01');
      expect(nthSessionDate(tueWedThu, '2026-12-05', 1), '2026-12-08');
    });
    test('has no end date without batch days or a session count', () {
      expect(studentEndDate(const [], '2026-12-01', 12), isNull);
      expect(studentEndDate(tueWedThu, '2026-12-01', null), isNull);
    });
  });

  group('a missed session adds one more', () {
    test('moves the end date to the batch\'s next day', () {
      expect(extendedEndDate(tueWedThu, '2026-12-24'), '2026-12-29');
      expect(extendedEndDate(tueWedThu, '2026-12-23'), '2026-12-24');
    });
    test('two missed sessions move it two batch days on', () {
      expect(extendedEndDate(tueWedThu, '2026-12-24', extra: 2), '2026-12-30');
    });
  });

  group('sessions per student and program length', () {
    test('uses the program session count', () {
      expect(sessionsPerStudent(sessionCount: 12, sessionsPerWeek: 3), 12);
      expect(programWeeks(sessionCount: 12, sessionsPerWeek: 3), 4);
    });
    test('falls back to sessions a week x weeks for older programs', () {
      expect(sessionsPerStudent(sessionsPerWeek: 3, startDate: '2026-12-01', endDate: '2026-12-29'), 12);
      expect(programWeeks(sessionsPerWeek: 3, startDate: '2026-12-01', endDate: '2026-12-29'), 4);
    });
    test('is unknown without either', () {
      expect(sessionsPerStudent(), isNull);
      expect(programWeeks(sessionsPerWeek: 3), isNull);
    });
  });
}
