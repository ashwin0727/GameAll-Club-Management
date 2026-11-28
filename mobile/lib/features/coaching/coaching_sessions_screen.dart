import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/app_exception.dart';
import '../../core/routing/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../data/models/coaching.dart';
import '../../data/repositories/repository_providers.dart';
import '../../shared/widgets/app_card.dart';
import '../../shared/widgets/misc.dart';
import '../../shared/widgets/pagination_bar.dart';
import '../../shared/widgets/picker_chip.dart';
import '../../shared/widgets/skeleton.dart';
import '../../shared/widgets/states.dart';
import '../authentication/session_controller.dart';
import '../staff/staff_common.dart';
import 'coaching_common.dart';

/// Coaching → Sessions, grouped by batch — mirrors src/features/coaching/components/sessions-page.tsx.
///
/// Each batch is shown by its name and timings; opening one lists that batch's sessions. A batch whose program has not started
/// yet is not shown (the database leaves it out). Sessions scheduled one by one, outside a program, sit under "Individual sessions".
class CoachingSessionsScreen extends ConsumerStatefulWidget {
  const CoachingSessionsScreen({super.key});

  @override
  ConsumerState<CoachingSessionsScreen> createState() => _CoachingSessionsScreenState();
}

class _CoachingSessionsScreenState extends ConsumerState<CoachingSessionsScreen> {
  List<SessionBatch>? _batches;
  int _individualCount = 0;
  String? _programId; // null = all programs
  String? _error;

  /// What is open: a batch, the individual sessions, or nothing (the batch list).
  SessionBatch? _openBatch;
  bool _openIndividual = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  String? get _facilityId => ref.read(sessionControllerProvider).facility?.id;

  Future<void> _load() async {
    final fid = _facilityId;
    if (fid == null) return;
    setState(() => _error = null);
    try {
      final repo = ref.read(coachingRepositoryProvider);
      final batches = await repo.listSessionBatches(fid);
      var individual = 0;
      try {
        individual = (await repo.listBatchSessions(facilityId: fid, limit: 1)).totalCount;
      } on AppException {
        // the individual group is just left out
      }
      if (!mounted) return;
      setState(() {
        _batches = batches;
        _individualCount = individual;
      });
    } on AppException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _batches = const [];
        });
      }
    }
  }

  Future<void> _pickProgram() async {
    final programs = <String, String>{for (final b in _batches ?? const <SessionBatch>[]) b.programId: b.programName};
    final picked = await showPickerSheet<String>(
      context: context,
      selected: _programId ?? 'ALL',
      options: [
        (value: 'ALL', label: 'All Programs'),
        ...programs.entries.map((e) => (value: e.key, label: e.value)),
      ],
    );
    if (picked == null) return;
    setState(() => _programId = picked == 'ALL' ? null : picked);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider);
    if (!session.canViewPage('COACHING_SESSIONS')) {
      return const StaffPermissionDenied(title: 'Sessions', message: "You don't have permission to view coaching.");
    }
    final open = _openBatch != null || _openIndividual;

    return PopScope(
      // Back from a batch's sessions returns to the batch list instead of leaving the screen.
      canPop: !open,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && open) {
          setState(() {
            _openBatch = null;
            _openIndividual = false;
          });
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_openBatch?.batchName ?? (_openIndividual ? 'Individual sessions' : 'Coaching Sessions')),
          actions: [
            if (session.can('COACHING_CREATE_SESSION'))
              IconButton(
                icon: const Icon(Icons.add),
                tooltip: 'New session',
                onPressed: () async {
                  final ok = await context.push<bool>(AppRoutes.coachingSessionNew);
                  if (ok == true) _load();
                },
              ),
          ],
        ),
        body: SafeArea(
          child: open
              ? _BatchSessions(key: ValueKey(_openBatch?.batchId ?? 'individual'), facilityId: _facilityId!, batch: _openBatch)
              : RefreshIndicator(onRefresh: _load, child: _batchList()),
        ),
      ),
    );
  }

  Widget _batchList() {
    final all = _batches;
    final visible = (all ?? const <SessionBatch>[]).where((b) => _programId == null || b.programId == _programId).toList();
    final programCount = {for (final b in all ?? const <SessionBatch>[]) b.programId}.length;
    final programLabel = _programId == null
        ? 'All Programs'
        : (all ?? const <SessionBatch>[]).where((b) => b.programId == _programId).map((b) => b.programName).firstOrNull ?? 'Program';

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        if (programCount > 1) ...[
          Wrap(spacing: AppSpacing.sm, children: [PickerChip(label: programLabel, onSelect: _pickProgram)]),
          const SizedBox(height: AppSpacing.md),
        ],
        if (_error != null)
          ErrorView(message: _error!, onRetry: _load)
        else if (all == null)
          const _CoachingSessionsSkeleton()
        else if (visible.isEmpty && _individualCount == 0)
          Text('No batch has started yet. A batch shows up here once its program has started.', style: AppTypography.secondary(context))
        else ...[
          for (final b in visible) _batchCard(b),
          if (_individualCount > 0 && _programId == null) _individualCard(),
        ],
        const SizedBox(height: AppSpacing.xl),
      ],
    );
  }

  Widget _batchCard(SessionBatch b) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppCard(
        padding: EdgeInsets.zero,
        child: InkWell(
          onTap: () => setState(() => _openBatch = b),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(child: Text(b.batchName, style: AppTypography.rowTitle(context), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  StatusBadge(
                    label: b.programStatus == 'ACTIVE' ? 'Active' : (b.programStatus == 'COMPLETED' ? 'Completed' : 'Paused'),
                    tone: b.programStatus == 'ACTIVE' ? StatusTone.success : StatusTone.neutral,
                  ),
                ]),
                Text(b.programName, style: AppTypography.caption(context), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: AppSpacing.xs),
                Row(children: [
                  Icon(Icons.schedule, size: 16, color: t.textSecondary),
                  const SizedBox(width: 6),
                  Expanded(child: Text(b.timingLabel, style: const TextStyle(fontWeight: FontWeight.w600))),
                ]),
                const SizedBox(height: 2),
                Text(
                  [b.courtName, b.coachName].whereType<String>().join(' · '),
                  style: AppTypography.caption(context),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text('${b.upcomingCount} upcoming · ${b.totalCount} total', style: AppTypography.caption(context)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _individualCard() {
    return AppCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: () => setState(() => _openIndividual = true),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Individual sessions', style: AppTypography.rowTitle(context)),
              Text('Sessions scheduled one by one, outside a program.', style: AppTypography.caption(context)),
              const SizedBox(height: 2),
              Text('$_individualCount total', style: AppTypography.caption(context)),
            ],
          ),
        ),
      ),
    );
  }
}

/// One batch's sessions (or the individual sessions when [batch] is null), with a status filter and paging.
class _BatchSessions extends ConsumerStatefulWidget {
  const _BatchSessions({super.key, required this.facilityId, required this.batch});
  final String facilityId;
  final SessionBatch? batch;

  @override
  ConsumerState<_BatchSessions> createState() => _BatchSessionsState();
}

class _BatchSessionsState extends ConsumerState<_BatchSessions> {
  static const _pageSize = 20;

  SessionStatus? _status;
  int _page = 0;
  List<SessionRow>? _rows;
  int _total = 0;
  String? _error;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final reqId = ++_requestId;
    setState(() => _error = null);
    try {
      final page = await ref.read(coachingRepositoryProvider).listBatchSessions(
            facilityId: widget.facilityId,
            batchId: widget.batch?.batchId,
            status: _status,
            limit: _pageSize,
            offset: _page * _pageSize,
          );
      if (!mounted || reqId != _requestId) return;
      setState(() {
        _rows = page.sessions;
        _total = page.totalCount;
      });
    } on AppException catch (e) {
      if (!mounted || reqId != _requestId) return;
      setState(() {
        _error = e.message;
        _rows = const [];
      });
    }
  }

  Future<void> _pickStatus() async {
    final picked = await showPickerSheet<String>(
      context: context,
      selected: _status?.toJson() ?? 'ALL',
      options: [
        (value: 'ALL', label: 'All Status'),
        ...SessionStatus.values.map((s) => (value: s.toJson(), label: s.label)),
      ],
    );
    if (picked == null) return;
    setState(() {
      _status = picked == 'ALL' ? null : SessionStatus.fromJson(picked);
      _page = 0;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.batch;
    final totalPages = _total == 0 ? 1 : ((_total + _pageSize - 1) ~/ _pageSize);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          if (b != null) ...[
            Text(b.programName, style: AppTypography.rowTitle(context)),
            const SizedBox(height: 2),
            Text(b.timingLabel, style: const TextStyle(fontWeight: FontWeight.w600)),
            Text(
              [b.courtName, b.coachName].whereType<String>().join(' · '),
              style: AppTypography.caption(context),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          Wrap(spacing: AppSpacing.sm, children: [PickerChip(label: _status?.label ?? 'All Status', onSelect: _pickStatus)]),
          const SizedBox(height: AppSpacing.lg),
          if (_error != null)
            ErrorView(message: _error!, onRetry: _load)
          else if (_rows == null)
            const _CoachingSessionsSkeleton()
          else if (_rows!.isEmpty)
            Text('No sessions match this filter.', style: AppTypography.secondary(context))
          else ...[
            ..._rows!.map(_row),
            if (_total > 0) ...[
              const SizedBox(height: AppSpacing.md),
              PaginationBar(
                page: _page,
                totalPages: totalPages,
                totalLabel: '$_total sessions',
                onPrevious: _page == 0 ? null : () { setState(() => _page--); _load(); },
                onNext: _page + 1 >= totalPages ? null : () { setState(() => _page++); _load(); },
              ),
            ],
          ],
          const SizedBox(height: AppSpacing.xl),
        ],
      ),
    );
  }

  Widget _row(SessionRow s) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppCard(
        padding: EdgeInsets.zero,
        child: InkWell(
          onTap: () async {
            final changed = await context.push<bool>('/coaching/sessions/${s.id}');
            if (changed == true) _load();
          },
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(coachDateTime(s.startAt), style: AppTypography.rowTitle(context)),
                      Text(
                        '${s.coachName} · ${s.courtName} · ${s.enrolledCount}/${s.capacity}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.caption(context),
                      ),
                    ],
                  ),
                ),
                StatusBadge(label: s.status.label, tone: sessionTone(s.status)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Structure-shaped placeholder for the batch / session list.
class _CoachingSessionsSkeleton extends StatelessWidget {
  const _CoachingSessionsSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SkeletonListRow(),
        SizedBox(height: AppSpacing.sm),
        SkeletonListRow(),
        SizedBox(height: AppSpacing.sm),
        SkeletonListRow(),
        SizedBox(height: AppSpacing.sm),
        SkeletonListRow(),
      ],
    );
  }
}
