import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';

import '../../core/routing/app_router.dart';
import '../../data/services/supabase_provider.dart';
import '../authentication/session_controller.dart';
import '../coaching/coach_session_prompt.dart';
import 'tour_models.dart';
import 'tour_overlay.dart';
import 'tour_registry.dart';
import 'tour_repository.dart';
import 'tour_targets.dart';

final tourRepositoryProvider = Provider<TourRepository>((ref) => TourRepository(ref.watch(supabaseClientProvider)));

/// Lets a screen replay the tour of the page it is on (the "Take a tour" row in Profile) without waiting for it to come round.
class TourReplay {
  TourReplay._();
  static final ValueNotifier<int> requests = ValueNotifier<int>(0);
  static bool _welcome = false;

  /// [welcome] = play the welcome tour; otherwise the tour of the page being looked at.
  static void request({bool welcome = false}) {
    _welcome = welcome;
    requests.value++;
  }
}

class _Running {
  _Running(this.tour, this.steps, {required this.replay});
  final TourDef tour;
  final List<TourStep> steps;
  final bool replay;
}

/// Decides WHEN a tour plays. A person who is new to the application (their sign-in email has never been seen: the database says so, so it
/// holds on the web and the phone alike) gets the welcome tour on the first main page they open, then each page's tour the first time they
/// open that page. Each tour is recorded as seen the moment it is closed or finished, and never plays again. "Skip all tours" turns the rest
/// off. Mounted once above the whole app (MaterialApp.builder), like the coach's mark-your-session prompt.
class TourGate extends ConsumerStatefulWidget {
  const TourGate({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<TourGate> createState() => _TourGateState();
}

class _TourGateState extends ConsumerState<TourGate> {
  TourState? _state;
  String? _loadedFor;
  _Running? _running;
  String _path = '';
  Timer? _timer;
  final Set<String> _shownThisSession = {};
  late final GoRouterDelegate _delegate;

  /// The tour lives in the app's Navigator overlay (above every page and dialog), which is inside the Router: that is what lets the phone's
  /// Back button close it instead of leaving the screen behind it.
  OverlayEntry? _entry;

  @override
  void initState() {
    super.initState();
    _delegate = ref.read(appRouterProvider).routerDelegate;
    _delegate.addListener(_onRoute);
    TourReplay.requests.addListener(_onReplay);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onRoute());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _removeEntry();
    _delegate.removeListener(_onRoute);
    TourReplay.requests.removeListener(_onReplay);
    super.dispose();
  }

  bool get _eligible {
    final s = ref.read(sessionControllerProvider);
    return !s.isLoading && s.user != null && !s.user!.mustResetPassword && s.facility != null;
  }

  void _onRoute() {
    if (!mounted) return;
    final path = _delegate.currentConfiguration.uri.path;
    if (path != _path) {
      _path = path;
      _schedule();
    }
  }

  Future<void> _ensureState() async {
    final uid = ref.read(sessionControllerProvider).user?.id;
    if (uid == null || !_eligible) return;
    if (_loadedFor == uid && _state != null) return;
    _loadedFor = uid;
    final s = await ref.read(tourRepositoryProvider).getState();
    if (!mounted || ref.read(sessionControllerProvider).user?.id != uid) return;
    setState(() => _state = s);
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    if (_running != null) return;
    if (!_eligible) return;
    if (_state == null) {
      _ensureState();
      return;
    }
    final state = _state!;
    if (!state.active || !isTourPage(_path)) return;
    final page = tourForPath(_path);
    final next = !state.seen.contains(welcomeTour.key) ? welcomeTour : (page != null && !state.seen.contains(page.key) ? page : null);
    if (next == null || _shownThisSession.contains('${next.key}@$_path')) return;
    final scheduledPath = _path;
    // Give the page a moment to draw, and wait out the coach's mark-your-session prompt.
    _attempt(next, scheduledPath, 12, const Duration(milliseconds: 1000));
  }

  void _attempt(TourDef tour, String scheduledPath, int triesLeft, Duration wait) {
    _timer?.cancel();
    _timer = Timer(wait, () {
      if (!mounted || _path != scheduledPath || _running != null) return;
      final overlayReady = _delegate.navigatorKey.currentState?.overlay != null;
      if ((CoachSessionGate.showing.value || !overlayReady) && triesLeft > 0) {
        _attempt(tour, scheduledPath, triesLeft - 1, const Duration(milliseconds: 1500));
        return;
      }
      _shownThisSession.add('${tour.key}@$scheduledPath');
      if (!_start(tour, replay: false)) {
        // Nothing of this tour is on screen: count it as seen so it is not retried on every visit.
        _recordSeen(tour.key);
      }
    });
  }

  void _removeEntry() {
    _entry?.remove();
    _entry?.dispose();
    _entry = null;
  }

  bool _start(TourDef tour, {required bool replay}) {
    final overlay = _delegate.navigatorKey.currentState?.overlay;
    if (overlay == null) return false;
    final screen = MediaQuery.sizeOf(context);
    final steps = [for (final s in tour.steps) if (s.targetId == null || TourTargets.isShown(s.targetId!, screen)) s];
    if (steps.isEmpty) return false;
    _running = _Running(tour, steps, replay: replay);
    _entry = OverlayEntry(builder: (_) => TourOverlay(key: ValueKey('${tour.key}$replay'), steps: steps, onClose: _onClose));
    overlay.insert(_entry!);
    return true;
  }

  void _recordSeen(String key) {
    unawaited(ref.read(tourRepositoryProvider).markSeen(key));
    final s = _state;
    if (s != null) setState(() => _state = s.withSeen(key));
  }

  void _onReplay() {
    if (_running != null || !_eligible) return;
    final welcome = TourReplay._welcome;
    _start(welcome ? welcomeTour : (tourForPath(_path) ?? welcomeTour), replay: true);
  }

  void _onClose(TourCloseReason reason) {
    final run = _running;
    _running = null;
    _removeEntry();
    if (run == null) return;
    if (reason == TourCloseReason.skipAll) {
      unawaited(ref.read(tourRepositoryProvider).dismissAll());
      final s = _state;
      if (s != null) setState(() => _state = s.inactive);
      return;
    }
    if (!run.replay) {
      // Closing the welcome tour early means "not now": this page's own tour waits for the next visit instead of popping up straight after.
      if (reason == TourCloseReason.closed && run.tour.key == welcomeTour.key) {
        final page = tourForPath(_path);
        if (page != null) _shownThisSession.add('${page.key}@$_path');
      }
      _recordSeen(run.tour.key);
    }
    _schedule();
  }

  @override
  Widget build(BuildContext context) {
    // Load the tour state as soon as a person is signed in with their venue, not only on the next page change.
    ref.listen<String?>(sessionControllerProvider.select((s) => s.isLoading || s.facility == null ? null : s.user?.id), (prev, next) {
      if (next == null) {
        _state = null;
        _loadedFor = null;
        _timer?.cancel();
        if (_running != null) {
          _running = null;
          _removeEntry();
        }
      } else {
        _ensureState();
      }
    });
    return widget.child;
  }
}
