import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/coaching.dart';
import '../../data/repositories/repository_providers.dart';
import '../../shared/widgets/top_notice.dart';

enum ProgramLifecycleAction { start, end }

String _iso(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

/// Which button a program shows: Start until it has begun, End while it runs, nothing once it has ended. (An ACTIVE program whose
/// start date is still ahead has not begun, so it also offers Start.) Mirrors programLifecycleAction on the web.
ProgramLifecycleAction? programLifecycleAction({required ProgramStatus status, required String? startDate, DateTime? now}) {
  if (status == ProgramStatus.completed || status == ProgramStatus.archived) return null;
  if (status == ProgramStatus.active) {
    final today = _iso(now ?? DateTime.now());
    return startDate != null && startDate.compareTo(today) > 0 ? ProgramLifecycleAction.start : ProgramLifecycleAction.end;
  }
  return ProgramLifecycleAction.start;
}

String _pretty(String? iso) {
  final d = iso == null ? null : DateTime.tryParse(iso);
  return d == null ? '' : DateFormat('d MMM yyyy').format(d);
}

/// Runs Start or End with its questions. Resolves true when the program changed, so the caller can reload.
///
/// Start on the start date (or with none set) just begins. Start on any other day asks whether to take today as the start date:
/// "Start today" moves the start, and the end date and sessions are worked out again from today.
Future<bool> runProgramLifecycle(
  BuildContext context,
  WidgetRef ref, {
  required ProgramLifecycleAction action,
  required String programId,
  required String name,
  required String? startDate,
}) async {
  final repo = ref.read(coachingRepositoryProvider);

  // [ok] null = say nothing (keeping a future start date doesn't start the program).
  Future<bool> run(Future<void> Function() fn, String? ok) async {
    try {
      await fn();
      if (ok != null && context.mounted) showTopNotice(context, ok);
      return true;
    } on AppException catch (e) {
      if (context.mounted) showTopNotice(context, e.message, success: false);
      return false;
    }
  }

  if (action == ProgramLifecycleAction.end) {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('End program?'),
        content: Text('End "$name" today? Its upcoming sessions will be cancelled and no new ones will be created.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: ctx.tokens.destructive, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Yes, End Program'),
          ),
        ],
      ),
    );
    if (yes != true) return false;
    return run(() => repo.endProgram(programId), '$name has ended.');
  }

  final today = _iso(DateTime.now());
  if (startDate == null || startDate == today) {
    return run(() => repo.startProgram(programId), '$name has started.');
  }
  // 'keep' | 'today' (dismissing the dialog does nothing)
  final choice = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Start $name'),
      content: Text(
        "This program's start date is ${_pretty(startDate)}, but today is ${_pretty(today)}. Do you want to take today as the start date? "
        'The end date and the sessions will be worked out again from today, keeping the same number of sessions.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, 'keep'), child: Text('Keep ${_pretty(startDate)}')),
        FilledButton(onPressed: () => Navigator.pop(ctx, 'today'), child: const Text('Start today')),
      ],
    ),
  );
  if (choice == 'today') return run(() => repo.startProgram(programId, useToday: true), '$name started today.');
  if (choice == 'keep') return run(() => repo.startProgram(programId), null);
  return false;
}
