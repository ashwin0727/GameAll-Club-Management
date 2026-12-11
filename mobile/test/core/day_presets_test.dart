import 'package:flutter_test/flutter_test.dart';

import 'package:gameall_club_mobile/core/utils/day_presets.dart';
import 'package:gameall_club_mobile/core/utils/slot_times.dart';

void main() {
  group('dayPresetsFor', () {
    test('with no required count, offers the common weeks', () {
      final labels = dayPresetsFor().map((p) => p.label).toList();
      expect(labels, ['Mon–Fri', 'Weekends', 'Every day', 'Mon · Wed · Fri']);
    });

    test('with an exact count, offers only sets of that size', () {
      expect(dayPresetsFor(exactly: 3).every((p) => p.days.length == 3), isTrue);
      expect(dayPresetsFor(exactly: 5).map((p) => p.label), ['Mon–Fri']);
      expect(dayPresetsFor(exactly: 7).map((p) => p.label), ['Every day']);
      expect(dayPresetsFor(exactly: 1), isEmpty); // nothing sensible to offer: the chips simply do not show
    });

    test('matching ignores order', () {
      final fri = dayPresetsFor().first;
      expect(dayPresetMatches(fri, [5, 4, 3, 2, 1]), isTrue);
      expect(dayPresetMatches(fri, [1, 2, 3, 4]), isFalse);
    });
  });

  group('followingSlot', () {
    test('is the next slot of the same length', () {
      expect(followingSlot('16:00', '17:00'), (start: '17:00', end: '18:00'));
      expect(followingSlot('06:30', '08:00'), (start: '08:00', end: '09:30'));
      expect(followingSlot('16:00:00', '17:00:00'), (start: '17:00', end: '18:00'));
    });

    test('keeps the same times when the copy would run past midnight, or the input is not a slot', () {
      expect(followingSlot('22:30', '23:30'), (start: '22:30', end: '23:30'));
      expect(followingSlot('17:00', '16:00'), (start: '17:00', end: '16:00'));
      expect(followingSlot('x', 'y'), (start: 'x', end: 'y'));
    });
  });
}
