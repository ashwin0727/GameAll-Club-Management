import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'tour_geometry.dart';
import 'tour_models.dart';
import 'tour_targets.dart';

enum TourCloseReason { done, closed, skipAll }

const double _cardMaxWidth = 342;
const double _spotPad = 6;

/// Plays a list of steps: dims the screen, lights up the section a step explains, and shows a small card beside it (never on top of it).
/// The card fades and scales in and out, and the light glides from one section to the next. The screen behind cannot be tapped while it is
/// open; the Back button closes it; with "remove animations" on the motion is off.
class TourOverlay extends StatefulWidget {
  const TourOverlay({super.key, required this.steps, required this.onClose});

  final List<TourStep> steps;
  final void Function(TourCloseReason reason) onClose;

  @override
  State<TourOverlay> createState() => _TourOverlayState();
}

class _TourOverlayState extends State<TourOverlay> with TickerProviderStateMixin {
  late final AnimationController _open = AnimationController(vsync: this, duration: const Duration(milliseconds: 240));
  late final Ticker _ticker = createTicker(_followTarget);
  int _index = 0;
  Rect? _rect;
  bool _closing = false;

  TourStep get _step => widget.steps[_index];
  bool get _isLast => _index == widget.steps.length - 1;

  @override
  void initState() {
    super.initState();
    _open.forward();
    _goTo(0);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _open.dispose();
    super.dispose();
  }

  bool get _reduceMotion => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  Future<void> _goTo(int i) async {
    setState(() => _index = i);
    // Follow the section for a moment while the page scrolls it into view and settles; the screen behind cannot be touched, so then it is still.
    if (_ticker.isActive) _ticker.stop();
    _ticker.start();
    final id = widget.steps[i].targetId;
    if (id != null) {
      await TourTargets.reveal(id);
      if (mounted) _followTarget(Duration.zero);
    } else {
      setState(() => _rect = null);
    }
  }

  /// Keeps the light on its section while the page scrolls or settles.
  void _followTarget(Duration elapsed) {
    if (!mounted) return;
    if (elapsed > const Duration(milliseconds: 900) && _ticker.isActive) _ticker.stop();
    final id = _step.targetId;
    final r = id != null ? TourTargets.rectFor(id) : null;
    final size = MediaQuery.sizeOf(context);
    final clipped = r?.intersect(Offset.zero & size);
    final next = (clipped == null || clipped.width < 2 || clipped.height < 2) ? null : clipped;
    if (next != _rect) setState(() => _rect = next);
  }

  Future<void> _close(TourCloseReason reason) async {
    if (_closing) return;
    _closing = true;
    if (_reduceMotion) {
      widget.onClose(reason);
      return;
    }
    await _open.reverse();
    if (mounted) widget.onClose(reason);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final screen = media.size;
    final dur = _reduceMotion ? Duration.zero : const Duration(milliseconds: 260);
    final lit = _rect?.inflate(_spotPad);
    final cardWidth = math.min(_cardMaxWidth, screen.width - 24);
    final scheme = Theme.of(context).colorScheme;

    return BackButtonListener(
      onBackButtonPressed: () async {
        _close(TourCloseReason.closed);
        return true;
      },
      child: FadeTransition(
        opacity: _open,
        child: Material(
          type: MaterialType.transparency,
          child: Stack(
            children: [
              // Blocks taps on the screen underneath: a tour must not be clicked through by accident.
              Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () {}, child: const SizedBox.expand())),
              Positioned.fill(
                child: IgnorePointer(
                  child: _Spotlight(rect: lit, duration: dur, ring: scheme.primary),
                ),
              ),
              Positioned.fill(
                child: CustomSingleChildLayout(
                  delegate: _CardLayout(target: lit, screen: screen, safe: media.padding),
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.94, end: 1).animate(CurvedAnimation(parent: _open, curve: Curves.easeOut)),
                    child: SizedBox(width: cardWidth, child: _card(context, scheme, dur)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _card(BuildContext context, ColorScheme scheme, Duration dur) {
    final text = Theme.of(context).textTheme;
    final many = widget.steps.length > 1;
    return AnimatedSwitcher(
      duration: dur,
      child: Container(
        key: ValueKey(_step.id),
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: scheme.outlineVariant),
          boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 28, offset: Offset(0, 10))],
        ),
        child: Semantics(
          container: true,
          liveRegion: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      many ? 'STEP ${_index + 1} OF ${widget.steps.length}' : 'TIP',
                      style: text.labelSmall?.copyWith(color: scheme.primary, fontWeight: FontWeight.w700, letterSpacing: 0.6),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('tour-close'),
                    tooltip: 'Close tour',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => _close(TourCloseReason.closed),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_step.title, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(_step.body, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant, height: 1.4)),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        if (many)
                          Expanded(
                            child: Row(
                              children: [
                                for (var i = 0; i < widget.steps.length; i++)
                                  AnimatedContainer(
                                    duration: dur,
                                    margin: const EdgeInsets.only(right: 4),
                                    height: 6,
                                    width: i == _index ? 16 : 6,
                                    decoration: BoxDecoration(color: i == _index ? scheme.primary : scheme.outlineVariant, borderRadius: BorderRadius.circular(3)),
                                  ),
                              ],
                            ),
                          )
                        else
                          const Spacer(),
                        if (_index > 0)
                          OutlinedButton(
                            key: const ValueKey('tour-back'),
                            style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact, shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(10)))),
                            onPressed: () => _goTo(_index - 1),
                            child: const Text('Back'),
                          ),
                        const SizedBox(width: 8),
                        FilledButton(
                          key: const ValueKey('tour-next'),
                          style: FilledButton.styleFrom(visualDensity: VisualDensity.compact, shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(10)))),
                          onPressed: () => _isLast ? _close(TourCloseReason.done) : _goTo(_index + 1),
                          child: Text(_isLast ? (many ? 'Done' : 'Got it') : 'Next'),
                        ),
                      ],
                    ),
                    Align(
                      alignment: Alignment.center,
                      child: TextButton(
                        key: const ValueKey('tour-skip-all'),
                        style: TextButton.styleFrom(visualDensity: VisualDensity.compact, foregroundColor: scheme.onSurfaceVariant),
                        onPressed: () => _close(TourCloseReason.skipAll),
                        child: const Text('Skip all tours'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Places the card with its REAL size, so it never overlaps the lit section or leaves the screen.
class _CardLayout extends SingleChildLayoutDelegate {
  _CardLayout({required this.target, required this.screen, required this.safe});

  final Rect? target;
  final Size screen;
  final EdgeInsets safe;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) =>
      placeTourCard(target: target, card: childSize, screen: screen, safe: safe).offset;

  @override
  bool shouldRelayout(_CardLayout old) => old.target != target || old.screen != screen || old.safe != safe;
}

/// The lit area. It glides from one section to the next; a step with no section dims the whole screen.
class _Spotlight extends StatefulWidget {
  const _Spotlight({required this.rect, required this.duration, required this.ring});

  final Rect? rect;
  final Duration duration;
  final Color ring;

  @override
  State<_Spotlight> createState() => _SpotlightState();
}

class _SpotlightState extends State<_Spotlight> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);
  Rect? _from;
  Rect? _to;

  @override
  void initState() {
    super.initState();
    _from = _to = widget.rect;
  }

  @override
  void didUpdateWidget(_Spotlight old) {
    super.didUpdateWidget(old);
    if (widget.rect == _to) return;
    // Start from wherever the light is now, so a change mid-glide does not jump.
    _from = Rect.lerp(_from, _to, Curves.easeInOut.transform(_c.value)) ?? widget.rect;
    _to = widget.rect;
    if (_from == null || _to == null || widget.duration == Duration.zero) {
      _from = _to;
      _c.value = 1;
    } else {
      _c.duration = widget.duration;
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = Curves.easeInOut.transform(_c.value);
          final rect = (_from == null || _to == null) ? _to : Rect.lerp(_from, _to, t);
          return CustomPaint(painter: _SpotlightPainter(rect: rect, ring: widget.ring));
        },
      );
}

class _SpotlightPainter extends CustomPainter {
  _SpotlightPainter({required this.rect, required this.ring});

  final Rect? rect;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    final full = Path()..addRect(Offset.zero & size);
    final dim = Paint()..color = const Color(0x8C0F172A);
    if (rect == null) {
      canvas.drawPath(full, dim);
      return;
    }
    final hole = RRect.fromRectAndRadius(rect!, const Radius.circular(14));
    canvas.drawPath(Path.combine(PathOperation.difference, full, Path()..addRRect(hole)), dim);
    canvas.drawRRect(hole, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = ring);
  }

  @override
  bool shouldRepaint(_SpotlightPainter old) => old.rect != rect || old.ring != ring;
}
