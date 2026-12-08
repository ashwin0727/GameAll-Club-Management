import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/app_exception.dart';
import '../../core/routing/app_router.dart';
import '../../core/routing/app_routes.dart';
import '../../core/theme/app_spacing.dart';
import '../../data/models/coaching.dart';
import '../../data/repositories/repository_providers.dart';
import '../authentication/session_controller.dart';
import 'coaching_common.dart';

/// The prompt a coach cannot dismiss: every session of theirs that has started has to be marked Completed or Skipped before they carry
/// on. (The owner, or anyone who may edit coaching sessions, can also mark a session from its page.) Checked when the app opens or comes
/// back, and every minute. A skipped session was not held, so every student on it gets one more session.
///
/// Mounted once above the whole app (MaterialApp.builder), so it covers every screen and needs no navigator of its own.
class CoachSessionGate extends ConsumerStatefulWidget {
  const CoachSessionGate({super.key, required this.child});
  final Widget child;

  /// True while the mark-your-session prompt is on screen (the guided tour waits for it to go).
  static final ValueNotifier<bool> showing = ValueNotifier<bool>(false);

  @override
  ConsumerState<CoachSessionGate> createState() => _CoachSessionGateState();
}

class _CoachSessionGateState extends ConsumerState<CoachSessionGate> with WidgetsBindingObserver {
  Timer? _timer;
  List<PendingSession> _pending = const [];
  String? _busyId;
  String? _error;
  String? _loadedFor;
  String _path = '';
  GoRouterDelegate? _delegate;

  void _onRoute() {
    final path = _delegate?.currentConfiguration.uri.path ?? '';
    if (path == _path) return;
    final enteredCoaching = !_path.startsWith(AppRoutes.coaching) && path.startsWith(AppRoutes.coaching);
    if (mounted) setState(() => _path = path);
    if (enteredCoaching) _load();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _delegate = ref.read(appRouterProvider).routerDelegate..addListener(_onRoute);
    _path = _delegate!.currentConfiguration.uri.path;
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      // Only worth asking where the prompt can show, with the app in front (entering Coaching or coming back asks at once).
      final life = WidgetsBinding.instance.lifecycleState;
      if (!_path.startsWith(AppRoutes.coaching) || (life != null && life != AppLifecycleState.resumed)) return;
      _load();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _delegate?.removeListener(_onRoute);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final session = ref.read(sessionControllerProvider);
    final fid = session.facility?.id;
    if (!session.coachLogin || fid == null) {
      if (_pending.isNotEmpty && mounted) setState(() => _pending = const []);
      return;
    }
    try {
      final rows = await ref.read(coachingRepositoryProvider).listCoachPendingSessions(fid);
      if (mounted) setState(() => _pending = rows.where((s) => s.enrolledCount > 0).toList());
    } catch (_) {
      // best-effort: if the list can't be read, nothing is blocked
    }
  }

  Future<void> _mark(PendingSession s, {required bool skipped}) async {
    setState(() {
      _busyId = s.id;
      _error = null;
    });
    try {
      await ref.read(coachingRepositoryProvider).markSession(s.id, skipped: skipped);
      await _load();
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Re-check as soon as a coach signs in (or the venue changes), not only on the next tick.
    ref.listen<String?>(sessionControllerProvider.select((s) => s.coachLogin ? s.facility?.id : null), (prev, next) {
      if (next != _loadedFor) {
        _loadedFor = next;
        _load();
      }
    });
    final coach = ref.watch(sessionControllerProvider.select((s) => s.coachLogin));
    // Only once the coach is inside Coaching (their home), not over the first screen the app opens on.
    final show = coach && _pending.isNotEmpty && _path.startsWith(AppRoutes.coaching);
    CoachSessionGate.showing.value = show;
    return Stack(
      children: [
        widget.child,
        if (show)
          Positioned.fill(
            child: Material(
              color: Colors.black54,
              child: SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Card(
                        margin: EdgeInsets.zero,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Mark your ${_pending.length == 1 ? 'session' : 'sessions'}', style: Theme.of(context).textTheme.titleMedium),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                'Was ${_pending.length == 1 ? 'this session' : 'each session'} held? Choose Completed, or Skipped if it did not happen. '
                                'If a student didn\'t come, mark Completed here and then mark that student Not Joined on their page.',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              const SizedBox(height: AppSpacing.md),
                              for (final s in _pending) ...[
                                Container(
                                  padding: const EdgeInsets.all(AppSpacing.md),
                                  margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                                  decoration: BoxDecoration(
                                    border: Border.all(color: Theme.of(context).dividerColor),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(s.batchName ?? s.programName, style: Theme.of(context).textTheme.titleSmall),
                                      Text(
                                        '${s.batchName != null ? '${s.programName} · ' : ''}${coachDateTime(s.startAt)} – ${coachTime(s.endAt)} · '
                                        '${s.enrolledCount} ${s.enrolledCount == 1 ? 'student' : 'students'}',
                                        style: Theme.of(context).textTheme.bodySmall,
                                      ),
                                      const SizedBox(height: AppSpacing.sm),
                                      Row(
                                        children: [
                                          Expanded(child: FilledButton(
                                            key: ValueKey('mark-completed-${s.id}'),
                                            onPressed: _busyId == s.id ? null : () => _mark(s, skipped: false),
                                            child: const Text('Completed'),
                                          )),
                                          const SizedBox(width: AppSpacing.sm),
                                          Expanded(child: OutlinedButton(
                                            key: ValueKey('mark-skipped-${s.id}'),
                                            onPressed: _busyId == s.id ? null : () => _mark(s, skipped: true),
                                            child: const Text('Skipped'),
                                          )),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
