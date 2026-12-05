import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/errors/app_exception.dart';
import '../../core/routing/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/facility.dart';
import '../../data/models/operating_hours.dart';
import '../../data/models/playing_area.dart';
import '../../data/models/sport.dart';
import '../../data/repositories/repository_providers.dart';
import '../../shared/widgets/app_card.dart';
import '../../shared/widgets/states.dart';
import '../authentication/auth_widgets.dart';
import '../authentication/session_controller.dart';
import 'onboarding_scaffold.dart';
import 'operating_hours_summary.dart';
import 'operating_hours_validation.dart';
import '../../shared/widgets/smooth_switcher.dart';

class _OverrideEntry {
  _OverrideEntry({required this.active, required this.days, this.initiallyActive = false});

  bool active;
  List<OperatingDay> days;
  final bool initiallyActive;
}

class OperatingHoursScreen extends ConsumerStatefulWidget {
  const OperatingHoursScreen({super.key, this.editMode = false});

  /// Opened from Profile to change an already-finished setup: saving goes back instead of on to Payments.
  final bool editMode;

  @override
  ConsumerState<OperatingHoursScreen> createState() => _OperatingHoursScreenState();
}

class _OperatingHoursScreenState extends ConsumerState<OperatingHoursScreen> {
  bool _isLoading = true;
  String? _loadError;
  String? _facilityId;
  List<OperatingDay> _days = OperatingDay.defaultWeek();
  Map<int, String> _dayErrors = {};
  List<FacilitySport> _facilitySports = [];
  List<Sport> _sports = [];
  List<PlayingArea> _areas = [];
  final Map<String, _OverrideEntry> _overrides = {};
  final Map<String, Map<int, String>> _overrideErrors = {};
  bool _isSubmitting = false;
  String? _submitError;
  // Off by default: the facility-hours editor stays folded away and each court's hours are customized below.
  // On = every court uses the facility hours, so per-court customization is hidden (and dropped on save).
  bool _useSameHours = false;
  // Edits since the last save, for the Saved / Unsaved status next to the button.
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final facility = await ref.read(facilityRepositoryProvider).getFacility();
      if (facility == null) {
        if (!mounted) return;
        // Clear the flag before navigating: if the route doesn't change for
        // any reason, the screen shows an actionable error rather than
        // spinning forever.
        setState(() {
          _isLoading = false;
          _loadError = 'Finish your facility details first.';
        });
        context.go(AppRoutes.onboardingFacility);
        return;
      }
      final hoursRepo = ref.read(operatingHoursRepositoryProvider);
      // Independent reads — fetch them together rather than one after another.
      final results = await Future.wait([
        hoursRepo.getFacilitySchedule(facility.id),
        ref.read(sportsRepositoryProvider).getFacilitySports(facility.id),
        ref.read(sportsRepositoryProvider).getActiveSports(),
        ref.read(playingAreaRepositoryProvider).getPlayingAreas(facility.id),
      ]);
      final schedule = results[0] as OperatingSchedule?;
      final facilitySports = results[1] as List<FacilitySport>;
      final sports = results[2] as List<Sport>;
      final areas = results[3] as List<PlayingArea>;

      final days = schedule != null && schedule.days.isNotEmpty
          ? daysOfWeek
                .map((d) => schedule.days.where((day) => day.dayOfWeek == d).firstOrNull ?? OperatingDay.defaultOpen(d))
                .toList()
          : OperatingDay.defaultWeek();

      // One request per court, in parallel — a sequential await here meant a
      // facility with several courts sat on the loading spinner for as many
      // round-trips as it had courts.
      final areaSchedules = await Future.wait(areas.map((a) => hoursRepo.getPlayingAreaSchedule(a.id)));

      _overrides.clear();
      _overrideErrors.clear();
      for (var i = 0; i < areas.length; i++) {
        final area = areas[i];
        final areaSchedule = areaSchedules[i];
        final hasOverride = areaSchedule != null && areaSchedule.days.isNotEmpty;
        final overrideDays = hasOverride
            ? daysOfWeek
                  .map((d) => areaSchedule.days.where((day) => day.dayOfWeek == d).firstOrNull ?? OperatingDay.defaultOpen(d))
                  .toList()
            : days.map((d) => OperatingDay.defaultOpen(d.dayOfWeek)).toList();
        _overrides[area.id] = _OverrideEntry(active: hasOverride, days: overrideDays, initiallyActive: hasOverride);
        _overrideErrors[area.id] = {};
      }

      setState(() {
        _facilityId = facility.id;
        _days = days;
        _facilitySports = facilitySports;
        _sports = sports;
        _areas = areas;
        _isLoading = false;
      });
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = e.message;
      });
    } catch (e, stack) {
      // Anything that isn't an AppException — a cast failure, a dropped
      // socket, a raw Postgrest error — used to escape this method and
      // leave the screen dead: no spinner, no error, no retry. Surface it
      // instead, and keep the stack in the log for diagnosis.
      debugPrint('Operating hours load failed: $e\n$stack');
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = 'We couldn’t load your operating hours. Please try again.';
      });
    }
  }

  void _updateDay(int dayOfWeek, OperatingDay Function(OperatingDay) update) {
    setState(() {
      _dirty = true;
      _days = _days.map((d) => d.dayOfWeek == dayOfWeek ? withComputedOvernight(update(d)) : d).toList();
      _dayErrors = Map.of(_dayErrors)..remove(dayOfWeek);
    });
  }

  void _updateOverrideDay(String areaId, int dayOfWeek, OperatingDay Function(OperatingDay) update) {
    setState(() {
      _dirty = true;
      final entry = _overrides[areaId]!;
      entry.days = entry.days.map((d) => d.dayOfWeek == dayOfWeek ? withComputedOvernight(update(d)) : d).toList();
      _overrideErrors[areaId] = Map.of(_overrideErrors[areaId] ?? {})..remove(dayOfWeek);
    });
  }

  Future<void> _pickTime(OperatingTimeSlot slot, bool isStart, ValueChanged<OperatingTimeSlot> onChanged) async {
    final current = isStart ? slot.startTime : slot.endTime;
    final parts = current.split(':');
    final initial = TimeOfDay(hour: int.tryParse(parts[0]) ?? 6, minute: int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0);
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null) return;
    final formatted = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    onChanged(
      OperatingTimeSlot(
        startTime: isStart ? formatted : slot.startTime,
        endTime: isStart ? slot.endTime : formatted,
        crossesMidnight: slot.crossesMidnight,
        displayOrder: slot.displayOrder,
      ),
    );
  }

  Future<void> _copyDayTo(int sourceDow) async {
    final source = _days.firstWhere((d) => d.dayOfWeek == sourceDow);
    final targets = await showDialog<Set<int>>(
      context: context,
      builder: (context) => _CopyHoursDialog(sourceDow: sourceDow),
    );
    if (targets == null || targets.isEmpty) return;
    setState(() {
      _dirty = true;
      _days = _days
          .map((d) => targets.contains(d.dayOfWeek)
              ? withComputedOvernight(d.copyWith(isClosed: source.isClosed, is24Hours: source.is24Hours, slots: source.slots))
              : d)
          .toList();
      _dayErrors = Map.of(_dayErrors)..removeWhere((dow, _) => targets.contains(dow));
    });
  }

  void _applyQuickSetup(String preset) {
    setState(() {
      _dirty = true;
      switch (preset) {
        case 'everyday':
          _days = _days
              .map((d) => d.copyWith(isClosed: false, is24Hours: false, slots: OperatingDay.defaultOpen(d.dayOfWeek).slots))
              .toList();
          break;
        case 'weekdays':
          _days = _days
              .map(
                (d) => d.dayOfWeek == 0 || d.dayOfWeek == 6
                    ? d.copyWith(isClosed: true, slots: const [])
                    : d.copyWith(isClosed: false, is24Hours: false, slots: OperatingDay.defaultOpen(d.dayOfWeek).slots),
              )
              .toList();
          break;
        case '24hours':
          _days = _days.map((d) => d.copyWith(isClosed: false, is24Hours: true)).toList();
          break;
      }
      _dayErrors = {};
    });
  }

  Future<void> _submit() async {
    final dayErrors = validateSchedule(_days);
    final overrideErrors = <String, Map<int, String>>{};
    for (final entry in _overrides.entries) {
      if (entry.value.active && !_useSameHours) {
        overrideErrors[entry.key] = validateSchedule(entry.value.days);
      }
    }
    final hasErrors = dayErrors.isNotEmpty || overrideErrors.values.any((e) => e.isNotEmpty);
    if (hasErrors) {
      setState(() {
        _dayErrors = dayErrors;
        _overrideErrors.addAll(overrideErrors);
        _submitError = 'Fix the highlighted days before continuing.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });
    try {
      final hoursRepo = ref.read(operatingHoursRepositoryProvider);
      await hoursRepo.saveFacilitySchedule(_facilityId!, _days);
      for (final area in _areas) {
        final entry = _overrides[area.id];
        if (entry == null) continue;
        if (entry.active && !_useSameHours) {
          await hoursRepo.savePlayingAreaSchedule(area.id, _facilityId!, entry.days);
        } else if (entry.initiallyActive || entry.active) {
          await hoursRepo.deletePlayingAreaOverride(area.id);
        }
      }
      if (widget.editMode) {
        if (!mounted) return;
        setState(() => _dirty = false);
        context.pop(true);
        return;
      }
      await ref
          .read(facilityRepositoryProvider)
          .updateOnboardingStep(_facilityId!, OnboardingStep.payments);
      await ref.read(sessionControllerProvider.notifier).refresh();
      if (!mounted) return;
      setState(() => _dirty = false);
      context.push(AppRoutes.onboardingPayments);
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _submitError = e.message);
    } catch (e, stack) {
      debugPrint('Operating hours save failed: $e\n$stack');
      if (!mounted) return;
      setState(() => _submitError = 'We couldn’t save your hours. Please try again.');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading || _loadError != null) {
      return OnboardingScaffold(
        stepIndex: 3,
        editing: widget.editMode,
        title: 'When are you open?',
        onBack: () => context.go(AppRoutes.onboardingPricing),
        footer: const SizedBox.shrink(),
        children: [
          SizedBox(
            height: 320,
            child: SmoothSwitcher(child: _isLoading
                ? const LoadingView(message: 'Loading operating hours…')
                : ErrorView(message: _loadError!, onRetry: _load)),
          ),
        ],
      );
    }
    return OnboardingScaffold(
      stepIndex: 3,
      editing: widget.editMode,
      title: 'When are you open?',
      subtitle: "Bookings can't be made outside these hours. Set one pattern, "
          'then override any day.',
      onBack: () => context.go(AppRoutes.onboardingPricing),
      // The final Operating Hours, the Saved status and Continue stay pinned to the bottom.
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _HoursSummary(
            groups: groupOperatingDays(_days),
            areaCount: _areas.length,
            customizedCount: _useSameHours ? 0 : _overrides.values.where((o) => o.active).length,
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: Text(
                  _dirty ? 'Unsaved changes' : 'Saved',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          AuthGradientButton(
            label: widget.editMode ? 'Save changes' : 'Next · payments  ›',
            loadingLabel: 'Saving…',
            isLoading: _isSubmitting,
            onPressed: _submit,
          ),
        ],
      ),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Facility Operating Hours', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: AppSpacing.xs),
              const Text(
                'These hours will apply to all courts and turfs by default.',
                style: TextStyle(fontSize: 11, color: AppColors.muted),
              ),
              const SizedBox(height: AppSpacing.sm),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _useSameHours,
                onChanged: (v) => setState(() {
                  _useSameHours = v ?? false;
                  _dirty = true;
                }),
                title: const Text('Use the same hours for all courts and turfs'),
              ),
            ],
          ),
        ),
        if (_useSameHours) ...[
          const SizedBox(height: AppSpacing.md),
          Text('Quick Setup', style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              _QuickSetupChip(label: 'Everyday, same hours', onTap: () => _applyQuickSetup('everyday')),
              _QuickSetupChip(label: 'Weekdays Only', onTap: () => _applyQuickSetup('weekdays')),
              _QuickSetupChip(label: 'Open 24 Hours', onTap: () => _applyQuickSetup('24hours')),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          ...displayOrder.map((dow) {
            // A schedule row missing a day used to throw a StateError out of build and leave the body blank.
            final day = _days.where((d) => d.dayOfWeek == dow).firstOrNull ?? OperatingDay.defaultOpen(dow);
            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: _DayCard(
                label: dayLabels[dow],
                day: day,
                error: _dayErrors[dow],
                onChange: (update) => _updateDay(dow, update),
                onPickTime: (slot, isStart, onChanged) => _pickTime(slot, isStart, onChanged),
                onCopyRequest: () => _copyDayTo(dow),
              ),
            );
          }),
        ],
        if (_submitError != null) ...[
          const SizedBox(height: AppSpacing.md),
          Text(_submitError!, style: const TextStyle(color: AppColors.destructive)),
        ],
                    if (!_useSameHours && _areas.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.lg),
                      Text('Customize Individual Court/Turf Hours', style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: AppSpacing.xs),
                      const Text(
                        'By default, all courts and turfs use the facility hours.',
                        style: TextStyle(fontSize: 11, color: AppColors.muted),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      ..._facilitySports.map((fs) {
                        final sport = _sports.where((s) => s.id == fs.sportId).firstOrNull;
                        // Only courts we actually built an override entry for
                        // — a missing entry used to blow up the `!` below and
                        // take the whole page down with it.
                        final areasForSport = _areas
                            .where((a) => a.facilitySportId == fs.id && _overrides.containsKey(a.id))
                            .toList();
                        if (areasForSport.isEmpty) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                fs.customSportName ?? sport?.name ?? 'Sport',
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              ...areasForSport.map((area) => _PlayingAreaOverrideCard(
                                area: area,
                                entry: _overrides[area.id]!,
                                errors: _overrideErrors[area.id] ?? {},
                                onCustomize: () => setState(() {
                                  _dirty = true;
                                  _overrides[area.id]!.active = true;
                                }),
                                onUseFacilityHours: () => setState(() {
                                  _dirty = true;
                                  _overrides[area.id]!.active = false;
                                }),
                                onDayChange: (dow, update) => _updateOverrideDay(area.id, dow, update),
                                onPickTime: _pickTime,
                              )),
                            ],
                          ),
                        );
                      }),
                    ],
      ],
    );
  }
}

/// The final Operating Hours — grouped days and how many courts follow them — pinned above Continue.
class _HoursSummary extends StatelessWidget {
  const _HoursSummary({required this.groups, required this.areaCount, required this.customizedCount});

  final List<OperatingHoursGroup> groups;
  final int areaCount;
  final int customizedCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Operating Hours', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
          const SizedBox(height: 4),
          for (final g in groups)
            Text.rich(
              TextSpan(children: [
                TextSpan(text: '${g.label}  ', style: const TextStyle(fontWeight: FontWeight.w600)),
                TextSpan(text: g.description, style: const TextStyle(color: AppColors.muted)),
              ]),
              style: const TextStyle(fontSize: 12),
            ),
          const SizedBox(height: 4),
          Text(
            customizedCount == 0
                ? '$areaCount playing areas · all follow facility hours'
                : '$areaCount playing areas · $customizedCount with custom hours',
            style: const TextStyle(fontSize: 11, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

class _QuickSetupChip extends StatelessWidget {
  const _QuickSetupChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ActionChip(label: Text(label), onPressed: onTap);
  }
}

class _PlayingAreaOverrideCard extends StatelessWidget {
  const _PlayingAreaOverrideCard({
    required this.area,
    required this.entry,
    required this.errors,
    required this.onCustomize,
    required this.onUseFacilityHours,
    required this.onDayChange,
    required this.onPickTime,
  });

  final PlayingArea area;
  final _OverrideEntry entry;
  final Map<int, String> errors;
  final VoidCallback onCustomize;
  final VoidCallback onUseFacilityHours;
  final void Function(int dayOfWeek, OperatingDay Function(OperatingDay)) onDayChange;
  final Future<void> Function(OperatingTimeSlot, bool, ValueChanged<OperatingTimeSlot>) onPickTime;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(area.name, style: Theme.of(context).textTheme.titleSmall)),
                if (entry.active)
                  TextButton(onPressed: onUseFacilityHours, child: const Text('Use Facility Hours'))
                else
                  OutlinedButton(onPressed: onCustomize, child: const Text('Customize')),
              ],
            ),
            if (!entry.active)
              const Text('Uses facility hours ✓', style: TextStyle(fontSize: 11, color: AppColors.muted)),
            if (entry.active) ...[
              const SizedBox(height: AppSpacing.sm),
              ...displayOrder.map((dow) {
                final day = entry.days.firstWhere((d) => d.dayOfWeek == dow);
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: _DayCard(
                    label: dayLabels[dow],
                    day: day,
                    error: errors[dow],
                    onChange: (update) => onDayChange(dow, update),
                    onPickTime: onPickTime,
                    compact: true,
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }
}

class _DayCard extends StatelessWidget {
  const _DayCard({
    required this.label,
    required this.day,
    required this.error,
    required this.onChange,
    required this.onPickTime,
    this.onCopyRequest,
    this.compact = false,
  });

  final String label;
  final OperatingDay day;
  final String? error;
  final ValueChanged<OperatingDay Function(OperatingDay)> onChange;
  final Future<void> Function(OperatingTimeSlot, bool, ValueChanged<OperatingTimeSlot>) onPickTime;
  final VoidCallback? onCopyRequest;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isOpen = !day.isClosed;
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: Theme.of(context).textTheme.titleSmall)),
            if (onCopyRequest != null)
              IconButton(
                icon: const Icon(Icons.copy_outlined, size: 18),
                tooltip: 'Copy hours to other days',
                onPressed: onCopyRequest,
              ),
            const Text('Open', style: TextStyle(fontSize: 11, color: AppColors.muted)),
            Switch(
              value: isOpen,
              onChanged: (value) => onChange(
                (d) => d.copyWith(
                  isClosed: !value,
                  slots: value && d.slots.isEmpty ? OperatingDay.defaultOpen(d.dayOfWeek).slots : d.slots,
                ),
              ),
            ),
          ],
        ),
        if (isOpen) ...[
          Row(
            children: [
              const Text('Open 24 Hours', style: TextStyle(fontSize: 11, color: AppColors.muted)),
              Switch(value: day.is24Hours, onChanged: (value) => onChange((d) => d.copyWith(is24Hours: value))),
            ],
          ),
          if (!day.is24Hours) ...[
            ...day.slots.map((slot) {
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    _TimeChip(
                      label: 'Opens',
                      time: slot.startTime,
                      onTap: () => onPickTime(
                        slot,
                        true,
                        (newSlot) => onChange(
                          (d) => d.copyWith(slots: [for (final s in d.slots) s == slot ? newSlot : s]),
                        ),
                      ),
                    ),
                    _TimeChip(
                      label: 'Closes',
                      time: slot.endTime,
                      onTap: () => onPickTime(
                        slot,
                        false,
                        (newSlot) => onChange(
                          (d) => d.copyWith(slots: [for (final s in d.slots) s == slot ? newSlot : s]),
                        ),
                      ),
                    ),
                    if (slot.crossesMidnight)
                      const Text('(next day)', style: TextStyle(fontSize: 10, color: AppColors.muted)),
                    if (day.slots.length > 1)
                      IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        tooltip: 'Remove slot',
                        onPressed: () => onChange(
                          (d) => d.copyWith(slots: d.slots.where((s) => s != slot).toList()),
                        ),
                      ),
                  ],
                ),
              );
            }),
            TextButton.icon(
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add Another Time Slot'),
              onPressed: () => onChange(
                (d) => d.copyWith(
                  slots: [
                    ...d.slots,
                    OperatingTimeSlot(
                      startTime: '06:00',
                      endTime: '23:00',
                      crossesMidnight: false,
                      displayOrder: d.slots.length,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
        if (error != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(error!, style: const TextStyle(color: AppColors.destructive, fontSize: 11)),
        ],
      ],
    );

    if (compact) {
      return Container(
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(10),
        ),
        child: body,
      );
    }
    return AppCard(child: body);
  }
}

class _CopyHoursDialog extends StatefulWidget {
  const _CopyHoursDialog({required this.sourceDow});

  final int sourceDow;

  @override
  State<_CopyHoursDialog> createState() => _CopyHoursDialogState();
}

class _CopyHoursDialogState extends State<_CopyHoursDialog> {
  final Set<int> _selected = {};

  @override
  Widget build(BuildContext context) {
    final targets = displayOrder.where((d) => d != widget.sourceDow).toList();
    return AlertDialog(
      title: Text('Copy ${dayLabels[widget.sourceDow]}\'s hours to…'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: targets
              .map(
                (dow) => CheckboxListTile(
                  title: Text(dayLabels[dow]),
                  value: _selected.contains(dow),
                  onChanged: (checked) => setState(() {
                    if (checked ?? false) {
                      _selected.add(dow);
                    } else {
                      _selected.remove(dow);
                    }
                  }),
                ),
              )
              .toList(),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(
          onPressed: _selected.isEmpty ? null : () => Navigator.pop(context, _selected),
          child: const Text('Apply'),
        ),
      ],
    );
  }
}

class _TimeChip extends StatelessWidget {
  const _TimeChip({required this.label, required this.time, required this.onTap});

  final String label;
  final String time;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        constraints: const BoxConstraints(minHeight: AppSpacing.minTouchTarget),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: const TextStyle(fontSize: 10, color: AppColors.muted)),
            Text(Formatters.time12h(time)),
          ],
        ),
      ),
    );
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}