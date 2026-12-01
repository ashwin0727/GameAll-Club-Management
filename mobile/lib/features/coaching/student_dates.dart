/// A coaching END DATE belongs to the student, not the program: a program takes its first ten students and ten more later. A student's
/// end date is the day their Nth session falls on, counting the batch's days from the day they start, where N is the number of
/// sessions every student gets (12 sessions = 4 weeks x 3 days). Mirrors _coaching_student_end_date in migration 0217 and the web's
/// student-dates.ts, so the screen and the database agree.
library;

/// How many sessions each student gets: the program's sessions-per-student, or (older programs with only dates) sessions a week x weeks.
int? sessionsPerStudent({int? sessionCount, int? sessionsPerWeek, String? startDate, String? endDate}) {
  if (sessionCount != null && sessionCount > 0) return sessionCount;
  final s = startDate == null ? null : DateTime.tryParse(startDate);
  final e = endDate == null ? null : DateTime.tryParse(endDate);
  if (sessionsPerWeek != null && sessionsPerWeek > 0 && s != null && e != null) {
    final weeks = (e.difference(s).inDays / 7).round();
    return sessionsPerWeek * (weeks < 1 ? 1 : weeks);
  }
  return null;
}

/// The program's length in weeks, for display ("4 Weeks"); null when unknown.
int? programWeeks({int? sessionCount, int? sessionsPerWeek, String? startDate, String? endDate}) {
  final n = sessionsPerStudent(sessionCount: sessionCount, sessionsPerWeek: sessionsPerWeek, startDate: startDate, endDate: endDate);
  if (n == null || sessionsPerWeek == null || sessionsPerWeek <= 0) return null;
  final w = (n / sessionsPerWeek).ceil();
  return w < 1 ? 1 : w;
}

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Weekdays use the database's numbering: 0 = Sunday ... 6 = Saturday.
int _dbWeekday(DateTime d) => d.weekday % 7;

/// The date of the nth session counting the given weekdays from [fromIso] inclusive; null when there is nothing to count.
String? nthSessionDate(List<int> daysOfWeek, String fromIso, int n) {
  final from = DateTime.tryParse(fromIso);
  if (from == null || n <= 0 || daysOfWeek.isEmpty) return null;
  final days = daysOfWeek.toSet();
  var day = DateTime(from.year, from.month, from.day);
  var count = 0;
  for (var i = 0; i <= 1500; i++) {
    if (days.contains(_dbWeekday(day))) {
      count++;
      if (count >= n) return _iso(day);
    }
    day = DateTime(day.year, day.month, day.day + 1);
  }
  return null;
}

/// A student who starts on [startIso] in a batch on [daysOfWeek] gets [sessions] sessions: this is their last day.
String? studentEndDate(List<int> daysOfWeek, String startIso, int? sessions) =>
    sessions == null || sessions <= 0 ? null : nthSessionDate(daysOfWeek, startIso, sessions);

/// A missed (or skipped) session adds one more, on the batch's next day after the current end date.
String? extendedEndDate(List<int> daysOfWeek, String currentEndIso, {int extra = 1}) {
  final cur = DateTime.tryParse(currentEndIso);
  if (cur == null) return null;
  return nthSessionDate(daysOfWeek, _iso(DateTime(cur.year, cur.month, cur.day + 1)), extra);
}
