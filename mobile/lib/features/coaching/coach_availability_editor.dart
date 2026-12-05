import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../data/models/coaching.dart';
import '../../data/repositories/repository_providers.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_card.dart';
import 'add_coach_validation.dart' show findAvailabilityConflict;
import 'availability_logic.dart';
import 'coaching_common.dart';

/// A coach's recurring weekly availability.
///
/// Two ways to set it, so the common case is quick: pick days + one time and apply it to all of them ("same time every
/// weekday"), and below it a day-by-day list where each day can hold several windows, be copied to every other day, or
/// stay empty (not available).
class CoachAvailabilityEditor extends ConsumerStatefulWidget {
  const CoachAvailabilityEditor({
    super.key,
    required this.coachId,
    required this.initial,
    required this.canManage,
    required this.onSaved,
  });

  final String coachId;
  final List<AvailabilityWindow> initial;
  final bool canManage;
  final VoidCallback onSaved;

  @override
  ConsumerState<CoachAvailabilityEditor> createState() => _CoachAvailabilityEditorState();
}

class _CoachAvailabilityEditorState extends ConsumerState<CoachAvailabilityEditor> {
  late List<AvailabilityWindow> _windows = sortedWindows(widget.initial);
  final Set<int> _picked = {};
  String _bulkStart = '16:00';
  String _bulkEnd = '20:00';
  bool _dirty = false;
  bool _saving = false;
  String? _error;

  bool get _bulkValid => _bulkEnd.compareTo(_bulkStart) > 0;

  void _edit(List<AvailabilityWindow> next) => setState(() {
        _windows = sortedWindows(next);
        _dirty = true;
        _error = null;
      });

  Future<String?> _askTime(String current) async {
    final parts = current.split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
    );
    if (picked == null) return null;
    return '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _pickWindowTime(AvailabilityWindow w, bool isStart) async {
    final v = await _askTime(isStart ? w.startTime : w.endTime);
    if (v == null) return;
    final changed = isStart ? w.copyWith(startTime: v) : w.copyWith(endTime: v);
    _edit([for (final x in _windows) if (identical(x, w)) changed else x]);
  }

  Future<void> _save() async {
    for (final w in _windows) {
      if (w.endTime.compareTo(w.startTime) <= 0) {
        setState(() => _error = "Every window's end time must be after its start time.");
        return;
      }
    }
    final clash = findAvailabilityConflict(_windows);
    if (clash != null) {
      setState(() => _error = clash);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(coachingRepositoryProvider).setCoachAvailability(widget.coachId, _windows);
      if (mounted) setState(() => _dirty = false);
      widget.onSaved();
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final manage = widget.canManage;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Weekly availability', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 2),
          Text('Sessions can only be scheduled inside these times, in the facility timezone.', style: AppTypography.caption(context)),
          if (manage) ...[
            const SizedBox(height: AppSpacing.md),
            _bulkPanel(tokens),
          ],
          const SizedBox(height: AppSpacing.md),
          Text('By day', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: AppSpacing.xs),
          for (var n = 0; n < weekOrder.length; n++) ...[
            if (n > 0) Divider(height: 1, color: tokens.borderColor),
            _dayRow(weekOrder[n], tokens),
          ],
          if (manage) ...[
            const SizedBox(height: AppSpacing.md),
            PrimaryButton(label: 'Save availability', loadingLabel: 'Saving…', isLoading: _saving, onPressed: _dirty ? _save : null),
          ],
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(_error!, style: TextStyle(color: tokens.destructive)),
          ],
        ],
      ),
    );
  }

  // ---- "same time on several days" ----------------------------------------------------------------------------------

  Widget _bulkPanel(AppColorTokens tokens) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: tokens.surface2,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tokens.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Same time on several days', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              for (final d in weekOrder)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: d == weekOrder.last ? 0 : 4),
                    child: _DayToggle(
                      key: ValueKey('bulk-day-$d'),
                      label: dayLabels[d],
                      selected: _picked.contains(d),
                      onTap: () => setState(() => _picked.contains(d) ? _picked.remove(d) : _picked.add(d)),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              TextButton(
                key: const ValueKey('bulk-weekdays'),
                style: _linkStyle,
                onPressed: () => setState(() => _picked..clear()..addAll(weekdaysOnly)),
                child: const Text('Mon–Fri'),
              ),
              TextButton(
                key: const ValueKey('bulk-all'),
                style: _linkStyle,
                onPressed: () => setState(() => _picked..clear()..addAll(weekOrder)),
                child: const Text('Every day'),
              ),
              TextButton(
                key: const ValueKey('bulk-clear'),
                style: _linkStyle,
                onPressed: _picked.isEmpty ? null : () => setState(_picked.clear),
                child: const Text('Clear'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(child: _TimeButton(key: const ValueKey('bulk-start'), showIcon: true, label: 'From', value: _bulkStart, onTap: () async {
                final v = await _askTime(_bulkStart);
                if (v != null) setState(() => _bulkStart = v);
              })),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: _TimeButton(key: const ValueKey('bulk-end'), showIcon: true, label: 'To', value: _bulkEnd, onTap: () async {
                final v = await _askTime(_bulkEnd);
                if (v != null) setState(() => _bulkEnd = v);
              })),
            ],
          ),
          if (!_bulkValid) ...[
            const SizedBox(height: 4),
            Text('The end time must be after the start time.', style: TextStyle(fontSize: 12, color: tokens.destructive)),
          ],
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: const ValueKey('bulk-apply'),
              onPressed: _picked.isEmpty || !_bulkValid
                  ? null
                  : () {
                      _edit(applyTimeToDays(_windows, _picked, _bulkStart, _bulkEnd));
                      setState(_picked.clear);
                    },
              child: Text(_picked.isEmpty ? 'Pick the days first' : 'Apply to ${_picked.length} ${_picked.length == 1 ? 'day' : 'days'}'),
            ),
          ),
        ],
      ),
    );
  }

  static final ButtonStyle _linkStyle = TextButton.styleFrom(
    minimumSize: const Size(0, 32),
    padding: const EdgeInsets.symmetric(horizontal: 8),
    visualDensity: VisualDensity.compact,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );

  // ---- day by day ---------------------------------------------------------------------------------------------------

  Widget _dayRow(int day, AppColorTokens tokens) {
    final list = windowsOn(_windows, day);
    final manage = widget.canManage;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 44,
            child: Padding(
              padding: const EdgeInsets.only(top: 11),
              child: Text(dayLabels[day], style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? Padding(
                    padding: const EdgeInsets.only(top: 11),
                    child: Text('Not available', style: TextStyle(fontSize: 13, color: tokens.textSecondary)),
                  )
                : Column(
                    children: [
                      for (final w in list)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              Expanded(child: _TimeButton(key: ValueKey('win-$day-${w.startTime}-start'), value: w.startTime, onTap: manage ? () => _pickWindowTime(w, true) : null)),
                              Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Text('to', style: TextStyle(fontSize: 12, color: tokens.textSecondary))),
                              Expanded(child: _TimeButton(key: ValueKey('win-$day-${w.startTime}-end'), value: w.endTime, onTap: manage ? () => _pickWindowTime(w, false) : null)),
                              if (manage)
                                IconButton(
                                  key: ValueKey('win-$day-${w.startTime}-remove'),
                                  tooltip: 'Remove this time',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.close, size: 18),
                                  onPressed: () => _edit([for (final x in _windows) if (!identical(x, w)) x]),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
          if (manage)
            Column(
              children: [
                IconButton(
                  key: ValueKey('day-$day-add'),
                  tooltip: 'Add a time on ${dayLabels[day]}',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.add_circle_outline, size: 20),
                  onPressed: () {
                    final next = nextWindowFor(_windows, day);
                    if (next == null) {
                      setState(() => _error = '${dayLabels[day]} already runs to the end of the day.');
                      return;
                    }
                    _edit([..._windows, next]);
                  },
                ),
                if (list.isNotEmpty)
                  IconButton(
                    key: ValueKey('day-$day-copy'),
                    tooltip: 'Use ${dayLabels[day]}\'s times on every day',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.copy_all_outlined, size: 20),
                    onPressed: () {
                      _edit(copyDayToAllDays(_windows, day));
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(SnackBar(content: Text('${dayLabels[day]}\'s times applied to every day. Save to keep them.')));
                    },
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// One day's on/off square in the "same time on several days" row — equal width, 4 px corners.
class _DayToggle extends StatelessWidget {
  const _DayToggle({super.key, required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? tokens.primary : tokens.surface0,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: selected ? tokens.primary : tokens.borderColor),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: selected ? tokens.onPrimary : tokens.textPrimary)),
          ),
        ),
      ),
    );
  }
}

/// A time shown in a bordered box; tapping opens the clock. [label] ("From"/"To") sits above when given.
class _TimeButton extends StatelessWidget {
  const _TimeButton({super.key, required this.value, required this.onTap, this.label, this.showIcon = false});

  final String value;
  final String? label;
  final VoidCallback? onTap;
  final bool showIcon;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final box = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: tokens.surface0,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: tokens.borderColor),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (showIcon) ...[Icon(Icons.schedule, size: 16, color: tokens.textSecondary), const SizedBox(width: 6)],
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(value, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: tokens.textPrimary)),
              ),
            ),
          ],
        ),
      ),
    );
    if (label == null) return box;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label!, style: TextStyle(fontSize: 11, color: tokens.textSecondary)),
        const SizedBox(height: 2),
        box,
      ],
    );
  }
}
