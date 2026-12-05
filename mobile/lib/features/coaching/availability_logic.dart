import '../../data/models/coaching.dart';

/// Pure helpers behind the coach's weekly-availability editor, kept apart from the widget so they can be tested.
/// Days follow the database: 0 = Sunday … 6 = Saturday. The editor lists them Monday first.
const weekOrder = [1, 2, 3, 4, 5, 6, 0];
const weekdaysOnly = [1, 2, 3, 4, 5];

const _defaultStart = '16:00';
const _defaultEnd = '20:00';

int _mins(String hhmm) => int.parse(hhmm.substring(0, 2)) * 60 + int.parse(hhmm.substring(3, 5));

String _hhmm(int minutes) {
  final m = minutes.clamp(0, 23 * 60 + 59);
  return '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
}

/// Day order (Monday first), then earliest start first.
List<AvailabilityWindow> sortedWindows(Iterable<AvailabilityWindow> windows) {
  final out = windows.toList();
  out.sort((a, b) {
    final d = weekOrder.indexOf(a.dayOfWeek).compareTo(weekOrder.indexOf(b.dayOfWeek));
    return d != 0 ? d : a.startTime.compareTo(b.startTime);
  });
  return out;
}

List<AvailabilityWindow> windowsOn(Iterable<AvailabilityWindow> windows, int day) => sortedWindows(windows.where((w) => w.dayOfWeek == day));

/// Gives every day in [days] exactly one window, [start]–[end], replacing whatever those days had. Other days are untouched.
List<AvailabilityWindow> applyTimeToDays(Iterable<AvailabilityWindow> windows, Iterable<int> days, String start, String end) {
  final target = days.toSet();
  return sortedWindows([
    ...windows.where((w) => !target.contains(w.dayOfWeek)),
    for (final d in target) AvailabilityWindow(dayOfWeek: d, startTime: start, endTime: end),
  ]);
}

/// Copies [fromDay]'s windows onto every other day (replacing theirs).
List<AvailabilityWindow> copyDayToAllDays(Iterable<AvailabilityWindow> windows, int fromDay) {
  final source = windowsOn(windows, fromDay);
  return sortedWindows([
    ...source,
    for (final d in weekOrder)
      if (d != fromDay)
        for (final w in source) AvailabilityWindow(dayOfWeek: d, startTime: w.startTime, endTime: w.endTime),
  ]);
}

/// A new window on [day]: the default evening slot when the day is empty, otherwise two hours after its last window
/// (or null when that would run past midnight — the day is full).
AvailabilityWindow? nextWindowFor(Iterable<AvailabilityWindow> windows, int day) {
  final existing = windowsOn(windows, day);
  if (existing.isEmpty) return AvailabilityWindow(dayOfWeek: day, startTime: _defaultStart, endTime: _defaultEnd);
  final lastEnd = existing.map((w) => _mins(w.endTime)).reduce((a, b) => a > b ? a : b);
  final start = lastEnd + 60;
  final end = start + 120;
  if (end > 23 * 60 + 59) return null;
  return AvailabilityWindow(dayOfWeek: day, startTime: _hhmm(start), endTime: _hhmm(end));
}

/// True when every day of the week has the same set of windows (so the editor can say "same every day").
bool isSameEveryDay(Iterable<AvailabilityWindow> windows) {
  String key(int d) => windowsOn(windows, d).map((w) => '${w.startTime}-${w.endTime}').join(',');
  final first = key(weekOrder.first);
  return first.isNotEmpty && weekOrder.every((d) => key(d) == first);
}
