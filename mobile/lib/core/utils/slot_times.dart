// The time maths behind "Duplicate this slot / batch": the copy is the next slot of the same length, straight after the original, so
// the owner does not have to re-pick two times for the most common reason to duplicate (a second slot the same day).

/// Minutes since midnight of "HH:MM" (a trailing ":SS" is ignored); null when it is not a clock time.
int? clockMinutes(String hhmm) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(hhmm);
  if (m == null) return null;
  final h = int.parse(m.group(1)!);
  final min = int.parse(m.group(2)!);
  if (h > 23 || min > 59) return null;
  return h * 60 + min;
}

String clockText(int minutes) => '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

/// The slot of the same length that starts when [start]–[end] ends, as ("HH:MM", "HH:MM"). When it would run past midnight (or the
/// input is not a valid slot) the same times come back, so the copy is still a valid slot the owner can adjust.
({String start, String end}) followingSlot(String start, String end) {
  final s = clockMinutes(start);
  final e = clockMinutes(end);
  if (s == null || e == null || e <= s) return (start: start, end: end);
  final length = e - s;
  final nextEnd = e + length;
  if (nextEnd > 23 * 60 + 59) return (start: start, end: end);
  return (start: clockText(e), end: clockText(nextEnd));
}

/// The end time for a slot just given this start: one hour later (membership slots are mostly an hour), capped at 23:59.
String oneHourAfter(String start) {
  final s = clockMinutes(start);
  if (s == null) return start;
  final end = s + 60;
  return clockText(end > 23 * 60 + 59 ? 23 * 60 + 59 : end);
}
