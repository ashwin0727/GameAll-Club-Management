import 'package:flutter/material.dart';

import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/day_presets.dart';

/// A row of one-tap weekday shortcuts ("Mon–Fri", "Weekends", "Every day") to sit above a day picker. Tapping the one that is already
/// on clears the days, so it behaves like a switch. Shows nothing when there is no shortcut to offer.
class DayPresetChips extends StatelessWidget {
  const DayPresetChips({super.key, required this.selected, required this.onPick, this.exactly});

  /// The days currently chosen.
  final Iterable<int> selected;

  /// Called with the new day list (empty = cleared).
  final ValueChanged<List<int>> onPick;

  /// Offer only shortcuts with exactly this many days (coaching: sessions per week).
  final int? exactly;

  @override
  Widget build(BuildContext context) {
    final presets = dayPresetsFor(exactly: exactly);
    if (presets.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Wrap(
        spacing: AppSpacing.xs,
        runSpacing: AppSpacing.xs,
        children: [
          for (final p in presets)
            ActionChip(
              key: ValueKey('day-preset-${p.label}'),
              label: Text(p.label, style: const TextStyle(fontSize: 12)),
              visualDensity: VisualDensity.compact,
              side: BorderSide(color: dayPresetMatches(p, selected) ? scheme.primary : scheme.outlineVariant),
              backgroundColor: dayPresetMatches(p, selected) ? scheme.primary.withValues(alpha: 0.12) : null,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.sm)),
              onPressed: () => onPick(dayPresetMatches(p, selected) ? <int>[] : [...p.days]),
            ),
        ],
      ),
    );
  }
}
