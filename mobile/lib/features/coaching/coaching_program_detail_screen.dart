import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import 'program_row_menu.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/errors/app_exception.dart';
import '../../core/routing/app_routes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../data/models/coaching.dart';
import '../../data/repositories/repository_providers.dart';
import '../../shared/widgets/app_card.dart';
import '../../shared/widgets/misc.dart';
import '../../shared/widgets/skeleton.dart';
import '../../shared/widgets/states.dart';
import '../authentication/session_controller.dart';
import '../staff/staff_common.dart';
import 'coaching_common.dart';
import 'student_dates.dart';
import 'coaching_program_form_screen.dart';
import 'program_batch_sheet.dart';
import 'program_lifecycle.dart';

/// Coaching → Program detail — mirrors
/// src/features/coaching/components/program-details-page.tsx.
class CoachingProgramDetailScreen extends ConsumerStatefulWidget {
  const CoachingProgramDetailScreen({super.key, required this.programId});

  final String programId;

  @override
  ConsumerState<CoachingProgramDetailScreen> createState() => _CoachingProgramDetailScreenState();
}

class _CoachingProgramDetailScreenState extends ConsumerState<CoachingProgramDetailScreen> {
  ProgramDetail? _program;
  String? _error;
  bool _busy = false;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final p = await ref.read(coachingRepositoryProvider).getProgram(widget.programId);
      if (mounted) setState(() => _program = p);
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  /// Start (before the program has begun) or End (while it runs) — see runProgramLifecycle.
  Future<void> _lifecycle(ProgramLifecycleAction action) async {
    final p = _program!;
    setState(() => _busy = true);
    try {
      final changed = await runProgramLifecycle(context, ref, action: action, programId: p.id, name: p.name, startDate: p.startDate);
      if (changed) {
        _changed = true;
        await _load();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addOrEditBatch({ProgramBatch? batch}) async {
    final saved = await showProgramBatchSheet(context, program: _program!, batch: batch);
    if (saved) {
      _changed = true;
      await _load();
    }
  }

  Future<void> _removeBatch(ProgramBatch b) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove batch?'),
        content: Text('Remove "${b.name}"? Its upcoming sessions are removed too. Sessions that already ran are kept.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: ctx.tokens.destructive, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Yes, Remove'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await ref.read(coachingRepositoryProvider).deleteProgramBatch(b.id);
      _changed = true;
      await _load();
    } on AppException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _delete() async {
    final p = _program!;
    if (await confirmAndDeleteProgram(context, ref, programId: p.id, name: p.name) && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => CoachingProgramFormScreen(existing: _program)),
    );
    if (saved == true) {
      _changed = true;
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider);
    if (!session.canViewPage('COACHING_PROGRAMS')) {
      return const StaffPermissionDenied(title: 'Program', message: "You don't have permission to view coaching.");
    }
    final canManage = session.can('COACHING_MANAGE_PROGRAMS');

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_program?.name ?? 'Program'),
          actions: [
            if (_program != null && canManage) ...[
              if (programLifecycleAction(status: _program!.status, startDate: _program!.startDate) case final action?)
                TextButton(
                  onPressed: _busy ? null : () => _lifecycle(action),
                  child: Text(action == ProgramLifecycleAction.start ? 'Start' : 'End'),
                ),
              IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit_outlined), onPressed: _edit),
              // Only a program nobody has joined can be deleted.
              if (_program!.activeStudents == 0)
                IconButton(
                  tooltip: 'Delete',
                  icon: Icon(Icons.delete_outline, color: context.tokens.destructive),
                  onPressed: _busy ? null : _delete,
                ),
            ],
          ],
        ),
        body: SafeArea(
          child: _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : _program == null
                  ? const _CoachingProgramDetailSkeleton()
                  : _content(_program!),
        ),
      ),
    );
  }

  Widget _content(ProgramDetail p) {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              StatusBadge(
                label: p.status == ProgramStatus.active && p.startDate != null && p.startDate!.compareTo(DateFormat('yyyy-MM-dd').format(DateTime.now())) > 0 ? 'Scheduled' : p.status.label,
                tone: p.status == ProgramStatus.active ? StatusTone.success : StatusTone.neutral,
              ),
              if (p.isMembershipIncluded) const StatusBadge(label: 'Membership-Included', tone: StatusTone.info),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text('${p.level} · ${p.ageGroup} · ${p.category}', style: AppTypography.secondary(context)),
          const SizedBox(height: AppSpacing.md),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: AppSpacing.sm,
            crossAxisSpacing: AppSpacing.sm,
            childAspectRatio: 2.4,
            children: [
              CoachingKpi(label: 'Active Students', value: '${p.activeStudents}'),
              CoachingKpi(label: 'Total Enrollments', value: '${p.totalEnrollments}'),
              CoachingKpi(label: 'Scheduled', value: '${p.scheduledSessions}'),
              CoachingKpi(label: 'Completed', value: '${p.completedSessions}'),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          // A coach login has no enrollments list to jump to (that is where payments live).
          if (!ref.read(sessionControllerProvider).coachLogin)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => context.push('${AppRoutes.coachingEnrollments}?programId=${p.id}'),
                icon: const Icon(Icons.people_outline, size: 18),
                label: const Text('View Enrollments'),
              ),
            ),
          const SizedBox(height: AppSpacing.md),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _kv(_coachNames(p).length > 1 ? 'Coaches' : 'Coach', _coachNames(p).isEmpty ? 'Not assigned' : _coachNames(p).join(', ')),
                _kv('Default duration', '${p.defaultDurationMinutes} min'),
                _kv('Default capacity', '${p.defaultCapacity}'),
                _kv('Sessions per student', sessionsPerStudent(sessionCount: p.sessionCount, sessionsPerWeek: p.sessionsPerWeek, startDate: p.startDate, endDate: p.endDate)?.toString() ?? '-'),
                _kv('Start date', coachDate(p.startDate)),
                if (p.sessionsPerWeek != null) _kv('Sessions / week', '${p.sessionsPerWeek}'),
                // Fees and payment terms are not a coach's business.
                if (!ref.read(sessionControllerProvider).coachLogin) ...[
                  _kv('Fee type', p.isMembershipIncluded ? 'Included' : (p.feeType == 'MONTHLY' ? 'Monthly' : 'One-time')),
                  _kv(
                    p.isMonthly ? 'Fee per month' : 'Default price',
                    p.isMembershipIncluded
                        ? 'Included'
                        : p.defaultPriceMinor != null
                            ? coachMoney(p.defaultPriceMinor)
                            : 'Per enrollment',
                  ),
                  if (p.earlyBirdDiscountMinor != null) _kv('Early-bird discount', coachMoney(p.earlyBirdDiscountMinor)),
                  if (p.taxPercent != null) _kv('Tax', '${p.taxPercent}%'),
                  _kv('Payment mode', const {'OFFLINE': 'Offline', 'ONLINE': 'Online', 'BOTH': 'Offline & Online'}[p.paymentMode] ?? p.paymentMode),
                ],
                _kv('Created', coachDate(p.createdAt)),
                if (p.description != null && p.description!.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(p.description!, style: AppTypography.secondary(context)),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(children: [
            Expanded(child: Text('Batches', style: AppTypography.rowTitle(context))),
            if (ref.read(sessionControllerProvider).can('COACHING_MANAGE_PROGRAMS'))
              TextButton.icon(onPressed: () => _addOrEditBatch(), icon: const Icon(Icons.add, size: 18), label: const Text('Add batch')),
          ]),
          const SizedBox(height: AppSpacing.xs),
          if (p.batches.isEmpty) Text('No batches set up for this program yet.', style: AppTypography.secondary(context)),
          for (final b in p.batches)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: AppCard(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(b.name, style: AppTypography.rowTitle(context)),
                          const SizedBox(height: 2),
                          Text(batchTimingLabel(b.daysOfWeek, b.startTime, b.endTime), style: AppTypography.secondary(context)),
                          Text(
                            [b.courtName, b.coachName, 'Capacity ${b.capacity}'].whereType<String>().join(' · '),
                            style: AppTypography.caption(context),
                          ),
                        ],
                      ),
                    ),
                    if (ref.read(sessionControllerProvider).can('COACHING_MANAGE_PROGRAMS')) ...[
                      IconButton(tooltip: 'Edit batch', icon: const Icon(Icons.edit_outlined, size: 20), onPressed: () => _addOrEditBatch(batch: b)),
                      IconButton(tooltip: 'Remove batch', icon: Icon(Icons.delete_outline, size: 20, color: context.tokens.destructive), onPressed: () => _removeBatch(b)),
                    ],
                  ],
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.xl),
        ],
      ),
    );
  }

  /// The coach(es) running the program's batches, each once (coaches are assigned per batch).
  List<String> _coachNames(ProgramDetail p) => {
        for (final b in p.batches)
          if (b.status == 'ACTIVE' && b.coachName != null && b.coachName!.isNotEmpty) b.coachName!,
      }.toList();

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 140, child: Text(k, style: AppTypography.caption(context))),
            Expanded(child: Text(v, style: AppTypography.body(context))),
          ],
        ),
      );
}

/// Structure-shaped placeholder for the program detail page: the status
/// badge row, the 2-col KPI grid, then the details card.
class _CoachingProgramDetailSkeleton extends StatelessWidget {
  const _CoachingProgramDetailSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Row(
          children: const [
            AppSkeleton(width: 90, height: 24, radius: 12),
            SizedBox(width: AppSpacing.sm),
            AppSkeleton(width: 130, height: 24, radius: 12),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        const AppSkeleton(width: 200, height: 12),
        const SizedBox(height: AppSpacing.md),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: AppSpacing.sm,
          crossAxisSpacing: AppSpacing.sm,
          childAspectRatio: 2.4,
          children: const [
            SkeletonStatTile(),
            SkeletonStatTile(),
            SkeletonStatTile(),
            SkeletonStatTile(),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        SkeletonCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              _SkelKv(),
              SizedBox(height: AppSpacing.sm),
              _SkelKv(),
              SizedBox(height: AppSpacing.sm),
              _SkelKv(),
              SizedBox(height: AppSpacing.sm),
              _SkelKv(),
              SizedBox(height: AppSpacing.sm),
              _SkelKv(),
            ],
          ),
        ),
      ],
    );
  }
}

class _SkelKv extends StatelessWidget {
  const _SkelKv();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        AppSkeleton(width: 140, height: 11),
        SizedBox(width: AppSpacing.sm),
        Expanded(child: AppSkeleton(height: 11)),
      ],
    );
  }
}
