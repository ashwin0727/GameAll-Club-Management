import 'package:flutter/painting.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:gameall_club_mobile/features/tour/tour_geometry.dart';

const phone = Size(390, 844);
const card = Size(342, 200);

bool overlaps(TourPlacement p, Rect t) => (p.offset & card).overlaps(t);

void main() {
  test('centres the card when there is nothing to point at', () {
    final p = placeTourCard(target: null, card: card, screen: phone);
    expect(p.side, TourSide.center);
    expect(p.arrow, isNull);
    expect(p.offset.dx, (390 - 342) / 2);
  });

  test('sits below an element near the top, with its pointer under the element centre', () {
    final t = const Rect.fromLTWH(300, 60, 40, 40);
    final p = placeTourCard(target: t, card: card, screen: phone);
    expect(p.side, TourSide.bottom);
    expect(p.offset.dy, greaterThanOrEqualTo(t.bottom));
    expect(p.offset.dx + p.arrow!, closeTo(t.center.dx, 0.01));
  });

  test('goes above an element at the bottom of the screen (the bottom navigation bar)', () {
    final t = const Rect.fromLTWH(16, 760, 358, 68);
    final p = placeTourCard(target: t, card: card, screen: phone, safe: const EdgeInsets.only(top: 40, bottom: 20));
    expect(p.side, TourSide.top);
    expect(overlaps(p, t), isFalse);
  });

  test('never covers the lit element, whichever side is preferred', () {
    final t = const Rect.fromLTWH(60, 300, 200, 100);
    for (final side in [TourSide.top, TourSide.bottom, TourSide.left, TourSide.right]) {
      expect(overlaps(placeTourCard(target: t, card: card, screen: phone, preferred: side), t), isFalse, reason: '$side');
    }
  });

  test('stays inside the margins on a 320 px wide phone', () {
    const small = Size(320, 568);
    const c = Size(296, 190);
    final p = placeTourCard(target: const Rect.fromLTWH(10, 120, 300, 60), card: c, screen: small);
    expect(p.offset.dx, greaterThanOrEqualTo(12));
    expect(p.offset.dx + c.width, lessThanOrEqualTo(320 - 12));
    expect(p.offset.dy, greaterThanOrEqualTo(12));
    expect(p.offset.dy + c.height, lessThanOrEqualTo(568 - 12));
  });

  test('docks at the bottom centre when an element fills the screen', () {
    final p = placeTourCard(target: const Rect.fromLTWH(0, 0, 390, 844), card: card, screen: phone);
    expect(p.side, TourSide.center);
    expect(p.offset.dy + card.height, lessThanOrEqualTo(844 - 12));
  });
}
