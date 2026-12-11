// One-tap day sets for the places an owner picks weekdays (plan time slots, coaching batches), so the common weeks are one tap
// instead of five. Days are 0 = Sunday … 6 = Saturday (the database's numbering).

class DayPreset {
  const DayPreset(this.label, this.days);
  final String label;
  final List<int> days;
}

const _allPresets = <DayPreset>[
  DayPreset('Mon–Fri', [1, 2, 3, 4, 5]),
  DayPreset('Weekends', [6, 0]),
  DayPreset('Every day', [0, 1, 2, 3, 4, 5, 6]),
  DayPreset('Mon · Wed · Fri', [1, 3, 5]),
  DayPreset('Tue · Thu', [2, 4]),
  DayPreset('Tue · Thu · Sat', [2, 4, 6]),
  DayPreset('Mon · Wed', [1, 3]),
];

/// The shortcuts worth offering. With [exactly] set (a coaching program takes exactly that many days a week) only the sets of that
/// size are offered, so a tap can never produce a selection the form then rejects.
List<DayPreset> dayPresetsFor({int? exactly}) {
  if (exactly == null) return _allPresets.take(4).toList();
  return [for (final p in _allPresets) if (p.days.length == exactly) p];
}

/// Whether [selected] is exactly this preset (order does not matter).
bool dayPresetMatches(DayPreset preset, Iterable<int> selected) {
  final a = preset.days.toSet();
  final b = selected.toSet();
  return a.length == b.length && a.containsAll(b);
}
