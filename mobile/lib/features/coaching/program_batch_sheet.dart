import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../data/models/coaching.dart';
import '../../data/models/playing_area.dart';
import '../../data/repositories/repository_providers.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_dropdown.dart';
import '../authentication/session_controller.dart';
import 'program_wizard.dart';
import '../../shared/widgets/day_preset_chips.dart';

const _dayLabels = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
const _dayNames = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];

String _hhmm(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
TimeOfDay _parse(String hhmm) {
  final p = hhmm.split(':');
  return TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1]));
}

/// Adds or edits one batch of a program. Several batches are allowed, each on its own days and times; the database refuses
/// one that shares a day and time with another batch of the same program, or whose court or coach is already held then.
/// The coach of an existing batch can't be changed. Resolves true when something was saved.
Future<bool> showProgramBatchSheet(BuildContext context, {required ProgramDetail program, ProgramBatch? batch}) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: _BatchForm(program: program, batch: batch),
    ),
  );
  return saved == true;
}

class _BatchForm extends ConsumerStatefulWidget {
  const _BatchForm({required this.program, this.batch});
  final ProgramDetail program;
  final ProgramBatch? batch;

  @override
  ConsumerState<_BatchForm> createState() => _BatchFormState();
}

class _BatchFormState extends ConsumerState<_BatchForm> {
  late final _name = TextEditingController(text: widget.batch?.name ?? '');
  late final _capacity = TextEditingController(text: '${widget.batch?.capacity ?? widget.program.defaultCapacity}');
  late final Set<int> _days = {...?widget.batch?.daysOfWeek};
  late TimeOfDay _start = widget.batch == null ? const TimeOfDay(hour: 16, minute: 0) : _parse(widget.batch!.startTime);
  late TimeOfDay _end = widget.batch == null ? const TimeOfDay(hour: 17, minute: 0) : _parse(widget.batch!.endTime);
  String? _courtId;
  String? _coachId;
  List<PlayingArea> _courts = const [];
  List<CoachOption> _coaches = const [];
  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.batch != null;

  @override
  void initState() {
    super.initState();
    _courtId = widget.batch?.courtId;
    _coachId = widget.batch?.coachId;
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadRefs());
  }

  @override
  void dispose() {
    _name.dispose();
    _capacity.dispose();
    super.dispose();
  }

  Future<void> _loadRefs() async {
    final fid = ref.read(sessionControllerProvider).facility?.id;
    if (fid == null) return;
    try {
      final areas = await ref.read(playingAreaRepositoryProvider).getPlayingAreas(fid);
      final coaches = _isEdit ? const <CoachOption>[] : await ref.read(coachingRepositoryProvider).listCoachOptions(fid);
      if (!mounted) return;
      setState(() {
        _courts = areas
            .where((a) => !a.archived && a.status == 'ACTIVE' && (widget.program.facilitySportId == null || a.facilitySportId == widget.program.facilitySportId))
            .toList();
        _coaches = coaches;
      });
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  int _mins(TimeOfDay t) => t.hour * 60 + t.minute;

  /// The other ACTIVE batches of this program, as drafts, for the shared clash rule.
  List<DraftBatch> get _others => [
        for (final b in widget.program.batches)
          if (b.id != widget.batch?.id && b.status == 'ACTIVE')
            DraftBatch(
              name: b.name,
              daysOfWeek: b.daysOfWeek,
              startTime: b.startTime.substring(0, 5),
              endTime: b.endTime.substring(0, 5),
              capacity: b.capacity,
              courtId: b.courtId ?? '',
            ),
      ];

  String? get _clash => _days.isEmpty || _mins(_end) <= _mins(_start)
      ? null
      : findDuplicateBatch(_others, name: '', courtId: _courtId, startTime: _hhmm(_start), endTime: _hhmm(_end), days: _days.toList());

  /// The days must match the program's Sessions Per Week (3 sessions a week = exactly 3 days).
  String? get _daysError => daysPerWeekError(_days.toList(), widget.program.sessionsPerWeek);

  bool get _valid =>
      _daysError == null && _name.text.trim().isNotEmpty && _days.isNotEmpty && _courtId != null && _mins(_end) > _mins(_start) && (int.tryParse(_capacity.text.trim()) ?? 0) >= 1 && _clash == null;

  Future<void> _save() async {
    if (!_valid) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(coachingRepositoryProvider);
    final days = ([..._days]..sort());
    try {
      if (_isEdit) {
        await repo.updateProgramBatch(
          batchId: widget.batch!.id,
          name: _name.text.trim(),
          courtId: _courtId,
          daysOfWeek: days,
          startTime: _hhmm(_start),
          endTime: _hhmm(_end),
          capacity: int.parse(_capacity.text.trim()),
        );
      } else {
        await repo.createProgramBatch(
          programId: widget.program.id,
          courtId: _courtId!,
          coachId: _coachId,
          name: _name.text.trim(),
          daysOfWeek: days,
          startTime: _hhmm(_start),
          endTime: _hhmm(_end),
          capacity: int.parse(_capacity.text.trim()),
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } on AppException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _saving = false;
        });
      }
    }
  }

  Widget _timeField(String label, TimeOfDay value, ValueChanged<TimeOfDay> onPicked) => InkWell(
        onTap: () async {
          final picked = await showTimePicker(context: context, initialTime: value);
          if (picked != null) onPicked(picked);
        },
        child: AppSelectField(decoration: InputDecoration(labelText: label), child: Text(value.format(context))),
      );

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final clash = _clash;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_isEdit ? 'Edit batch' : 'Add batch', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppSpacing.md),
          TextField(controller: _name, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'Batch name', hintText: 'e.g. Evening Batch')),
          const SizedBox(height: AppSpacing.sm),
          DayPresetChips(
            selected: _days,
            exactly: widget.program.sessionsPerWeek,
            onPick: (days) => setState(() {
              _days
                ..clear()
                ..addAll(days);
            }),
          ),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (var d = 0; d < 7; d++)
                FilterChip(
                  label: Text(_dayLabels[d], semanticsLabel: _dayNames[d]),
                  tooltip: _dayNames[d],
                  selected: _days.contains(d),
                  showCheckmark: false,
                  onSelected: (on) => setState(() => on ? _days.add(d) : _days.remove(d)),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(children: [
            Expanded(child: _timeField('Starts', _start, (v) => setState(() => _start = v))),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: _timeField('Ends', _end, (v) => setState(() => _end = v))),
          ]),
          if (_mins(_end) <= _mins(_start))
            Padding(padding: const EdgeInsets.only(top: 4), child: Text('The end time must be after the start time.', style: TextStyle(fontSize: 12, color: t.destructive))),
          const SizedBox(height: AppSpacing.sm),
          AppDropdown<String>(
            initialValue: _courtId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Court'),
            items: _courts.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) => setState(() => _courtId = v),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (_isEdit)
            InputDecorator(
              decoration: const InputDecoration(labelText: 'Coach'),
              child: Text(widget.batch!.coachName ?? 'No coach', style: TextStyle(color: t.textSecondary)),
            )
          else
            AppDropdown<String>(
              initialValue: _coachId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Coach'),
              items: [
                const DropdownMenuItem(value: null, child: Text('No Specific Coach')),
                ..._coaches.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name, overflow: TextOverflow.ellipsis))),
              ],
              onChanged: (v) => setState(() => _coachId = v),
            ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            controller: _capacity,
            onChanged: (_) => setState(() {}),
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'Capacity'),
          ),
          if (_daysError != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_daysError!, style: TextStyle(fontSize: 12, color: t.destructive))),
          if (clash != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(clash, style: TextStyle(fontSize: 12, color: t.destructive))),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: t.destructive))),
          const SizedBox(height: AppSpacing.lg),
          PrimaryButton(label: 'Save', loadingLabel: 'Saving…', isLoading: _saving, onPressed: _valid ? _save : null),
        ],
      ),
    );
  }
}
