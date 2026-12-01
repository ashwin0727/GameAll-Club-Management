import 'dart:math' as math;
import 'package:flutter/painting.dart';

enum TourSide { top, bottom, left, right, center }

class TourPlacement {
  const TourPlacement({required this.offset, required this.side, required this.arrow});

  /// Top-left of the card.
  final Offset offset;

  /// Which side of the highlighted element the card is on; [TourSide.center] = no element, or nowhere beside it fits (the card is docked).
  final TourSide side;

  /// Where the pointer sits along the card's edge (from its left edge for top/bottom, from its top for left/right); null = no pointer.
  final double? arrow;
}

double _clamp(double v, double lo, double hi) => math.min(math.max(v, lo), math.max(lo, hi));

/// Where the card goes: beside the lit element on the preferred side when it fits, otherwise on another side; always fully on screen;
/// never over the element. When nothing fits beside it (a section as tall as the screen) the card is docked at the bottom centre.
/// [safe] is the area free of the status bar / system gestures.
TourPlacement placeTourCard({
  required Rect? target,
  required Size card,
  required Size screen,
  EdgeInsets safe = EdgeInsets.zero,
  TourSide preferred = TourSide.bottom,
  double gap = 14,
  double margin = 12,
}) {
  final minTop = safe.top + margin;
  final maxBottom = screen.height - safe.bottom - margin;
  final minLeft = safe.left + margin;
  final maxRight = screen.width - safe.right - margin;

  TourPlacement centered() => TourPlacement(
        offset: Offset(_clamp((screen.width - card.width) / 2, minLeft, maxRight - card.width), _clamp((screen.height - card.height) / 2, minTop, maxBottom - card.height)),
        side: TourSide.center,
        arrow: null,
      );
  if (target == null) return centered();

  bool fits(double top, double left) => top >= minTop && left >= minLeft && top + card.height <= maxBottom && left + card.width <= maxRight;
  final cx = target.left + target.width / 2;
  final cy = target.top + target.height / 2;

  TourPlacement? bottom() {
    final top = target.bottom + gap;
    final left = _clamp(cx - card.width / 2, minLeft, maxRight - card.width);
    return fits(top, left) ? TourPlacement(offset: Offset(left, top), side: TourSide.bottom, arrow: _clamp(cx - left, 18, card.width - 18)) : null;
  }

  TourPlacement? top() {
    final t = target.top - gap - card.height;
    final left = _clamp(cx - card.width / 2, minLeft, maxRight - card.width);
    return fits(t, left) ? TourPlacement(offset: Offset(left, t), side: TourSide.top, arrow: _clamp(cx - left, 18, card.width - 18)) : null;
  }

  TourPlacement? right() {
    final left = target.right + gap;
    final t = _clamp(cy - card.height / 2, minTop, maxBottom - card.height);
    return fits(t, left) ? TourPlacement(offset: Offset(left, t), side: TourSide.right, arrow: _clamp(cy - t, 18, card.height - 18)) : null;
  }

  TourPlacement? left() {
    final l = target.left - gap - card.width;
    final t = _clamp(cy - card.height / 2, minTop, maxBottom - card.height);
    return fits(t, l) ? TourPlacement(offset: Offset(l, t), side: TourSide.left, arrow: _clamp(cy - t, 18, card.height - 18)) : null;
  }

  final by = <TourSide, TourPlacement? Function()>{TourSide.top: top, TourSide.bottom: bottom, TourSide.left: left, TourSide.right: right};
  const opposite = {TourSide.top: TourSide.bottom, TourSide.bottom: TourSide.top, TourSide.left: TourSide.right, TourSide.right: TourSide.left};
  final pref = preferred == TourSide.center ? TourSide.bottom : preferred;
  for (final side in [pref, opposite[pref]!, TourSide.bottom, TourSide.top, TourSide.right, TourSide.left]) {
    final placed = by[side]!();
    if (placed != null) return placed;
  }
  // Nothing fits beside it: dock at the bottom centre, with no pointer.
  return TourPlacement(
    offset: Offset(_clamp((screen.width - card.width) / 2, minLeft, maxRight - card.width), math.max(minTop, maxBottom - card.height)),
    side: TourSide.center,
    arrow: null,
  );
}
