import 'package:flutter_test/flutter_test.dart';
import 'package:gameall_club_mobile/features/memberships/plan_wizard.dart';

/// The Create Plan wizard's rules — the same ones the web's create-plan-wizard.ts applies.
void main() {
  sportAccessTests();
  _scheduleSummaryTests();
  PlanWizardDraft valid() => PlanWizardDraft()
    ..name = 'Monthly Membership'
    ..priceInr = 2500
    ..courtIds = ['c1']
    ..timeWindows = [
      PlanTimeWindow(id: 'w1', courtId: 'c1', daysOfWeek: [1, 2, 3]),
    ];

  group('step 1: Plan Details', () {
    test('a name is required', () {
      expect(planFieldErrors(0, PlanWizardDraft())['name'], 'Plan name is required.');
      expect(planFieldErrors(0, PlanWizardDraft()..name = '   ')['name'], isNotNull);
    });
    test('a name and a price make it valid', () => expect(validatePlanStep(0, PlanWizardDraft()..name = 'Gold'..priceInr = 100), isNull));
    test('the description is capped at 200 characters', () {
      final d = PlanWizardDraft()
        ..name = 'Gold'
        ..description = 'x' * 201;
      expect(planFieldErrors(0, d)['description'], isNotNull);
      d.description = 'x' * 200;
      expect(planFieldErrors(0, d)['description'], isNull);
    });
    test('the category defaults to the first of the five the web offers', () {
      expect(planCategories, ['Regular Membership', 'Premium Membership', 'Student Membership', 'Corporate Membership', 'Other']);
      expect(PlanWizardDraft().category, 'Regular Membership');
    });
    test('no badge by default (its text, when turned on, reads "Popular")', () {
      final d = PlanWizardDraft();
      expect((d.showBadge, d.badgeText), (false, 'Popular'));
    });
  });

  group('step 1 (continued): price and duration', () {
    test('the price must be above zero', () {
      expect(planFieldErrors(0, PlanWizardDraft())['priceInr'], 'Price must be greater than 0.');
      expect(planFieldErrors(0, PlanWizardDraft()..name = 'Gold'..priceInr = 100), isEmpty);
    });
    test('a blank or zero custom duration is rejected', () {
      final d = PlanWizardDraft()
        ..priceInr = 100
        ..durationDays = 0;
      expect(planFieldErrors(0, d)['durationDays'], isNotNull);
    });
    test('defaults to a time-based, one-month plan', () {
      final d = PlanWizardDraft();
      expect((d.planType, d.durationDays, d.isRecurring), ('TIME_BASED', 30, false));
    });
    test('the presets are 1, 3, 6 and 12 months plus Custom', () {
      expect(durationPresets.map((p) => p.days), [30, 90, 180, 365, null]);
    });
  });

  group('step 3: Court Access', () {
    test('needs a court, a playing day and a time slot', () {
      final errors = planFieldErrors(1, PlanWizardDraft()..playingDays = []);
      expect(errors.keys, containsAll(['courtIds', 'playingDays', 'timeWindows']));
    });
    test('a slot must end after it starts', () {
      final d = valid()
        ..timeWindows = [
          PlanTimeWindow(id: 'w', courtId: 'c1', daysOfWeek: [1], startTime: '09:00', endTime: '08:00'),
        ];
      expect(planFieldErrors(1, d)['timeWindows'], contains('end time after its start time'));
    });
    test('a slot cannot start and end at the same time', () {
      final d = valid()
        ..timeWindows = [
          PlanTimeWindow(id: 'w', courtId: 'c1', daysOfWeek: [1], startTime: '09:00', endTime: '09:00'),
        ];
      expect(planFieldErrors(1, d)['timeWindows'], isNotNull);
    });
    test('a slot with no days is rejected', () {
      final d = valid()..timeWindows = [PlanTimeWindow(id: 'w', courtId: 'c1', daysOfWeek: [])];
      expect(planFieldErrors(1, d)['timeWindows'], 'Every time slot needs at least one day.');
    });
    test('a complete step has no errors', () => expect(planFieldErrors(1, valid()), isEmpty));
    test('new slots default to a generous capacity, not a 1-member cap', () {
      expect(PlanTimeWindow(id: 'w', courtId: 'c', daysOfWeek: [1]).capacity, 999);
    });
  });

  group('step access', () {
    test('Review only opens once steps 1-2 are valid', () {
      expect(furthestReachablePlanStep(PlanWizardDraft()), 0);
      expect(furthestReachablePlanStep(PlanWizardDraft()..name = 'Gold'), 0);
      expect(furthestReachablePlanStep(valid()), 2);
    });
    test('three steps with the expected titles', () {
      expect(planWizardSteps.map((s) => s.title), ['Plan Details', 'Court Access', 'Review & Create']);
      expect(planWizardSteps.map((s) => s.label), ['Plan Details', 'Court Access', 'Review']);
    });
  });

  group('overlapping slots', () {
    PlanTimeWindow w(String id, String court, List<int> days, String start, String end) =>
        PlanTimeWindow(id: id, courtId: court, daysOfWeek: days, startTime: start, endTime: end);

    test('same court, shared day, overlapping time', () {
      expect(windowsOverlap(w('a', 'c1', [1, 2], '07:00', '09:00'), w('b', 'c1', [2, 3], '08:00', '10:00')), isTrue);
    });
    test('back-to-back slots do not overlap', () {
      expect(windowsOverlap(w('a', 'c1', [1], '07:00', '08:00'), w('b', 'c1', [1], '08:00', '09:00')), isFalse);
    });
    test('a different court or a different day does not overlap', () {
      expect(windowsOverlap(w('a', 'c1', [1], '07:00', '09:00'), w('b', 'c2', [1], '07:00', '09:00')), isFalse);
      expect(windowsOverlap(w('a', 'c1', [1], '07:00', '09:00'), w('b', 'c1', [2], '07:00', '09:00')), isFalse);
    });
    test('findOverlap ignores the slot itself and returns the other one', () {
      final a = w('a', 'c1', [1], '07:00', '09:00');
      final b = w('b', 'c1', [1], '08:00', '10:00');
      expect(findOverlap([a, b], a)?.id, 'b');
      expect(findOverlap([a], a), isNull);
    });
  });

  group('labels', () {
    test('duration', () {
      expect(planWizardDurationLabel(30), '1 Month');
      expect(planWizardDurationLabel(90), '3 Months');
      expect(planWizardDurationLabel(365), '12 Months');
    });
    test('billing interval', () {
      expect(planBillingIntervalLabel(30), 'every month');
      expect(planBillingIntervalLabel(180), 'every 6 months');
    });
    test('price unit', () {
      expect(planPriceUnit(30), 'month');
      expect(planPriceUnit(90), '3 months');
    });
    test('a duration under a month still counts as one', () => expect(planMonths(10), 1));
  });

  test('saved features are trimmed and blanks dropped', () {
    final d = PlanWizardDraft()..features = [' Court Access ', '', '   ', 'Locker'];
    expect(composePlanFeatures(d), ['Court Access', 'Locker']);
  });

  test('draft keys for new slots are unique', () {
    expect(newPlanWindowId(), isNot(newPlanWindowId()));
  });

}

void _scheduleSummaryTests() {
  PlanTimeWindow w(String id, String court, {String start = '07:00', String end = '08:00', List<int> days = const [1, 2, 3, 4, 5, 6]}) =>
      PlanTimeWindow(id: id, courtId: court, daysOfWeek: days, startTime: start, endTime: end);
  String name(String id) => 'Court $id';
  String fmt(String t) => t;

  group('planScheduleSummary (Final Summary)', () {
    test('the same hours on every court are one line, not one per court', () {
      expect(planScheduleSummary([w('a', '1'), w('b', '2'), w('c', '3')], ['1', '2', '3'], name, fmt), ['Mon–Sat · 07:00 – 08:00']);
    });

    test('courts are named only when a line does not cover all of them', () {
      expect(
        planScheduleSummary([w('a', '1'), w('b', '2'), w('c', '2', start: '18:00', end: '19:00')], ['1', '2'], name, fmt),
        ['Mon–Sat · 07:00 – 08:00', 'Mon–Sat · 18:00 – 19:00 (Court 2)'],
      );
    });

    test('different days stay different lines; runs of days become ranges', () {
      expect(planScheduleSummary([w('a', '1'), w('b', '1', days: [0, 6])], ['1'], name, fmt), ['Mon–Sat · 07:00 – 08:00', 'Sun, Sat · 07:00 – 08:00']);
      expect(formatDayRuns([1, 2, 3]), 'Mon–Wed');
      expect(formatDayRuns([1, 3, 5]), 'Mon, Wed, Fri');
      expect(planScheduleSummary([], ['1'], name, fmt), isEmpty);
    });
  });
}

// Court Access per sport.
void sportAccessTests() {
  group('sport access', () {
    test('slotPeriod names a slot from its start time', () {
      expect(slotPeriod('07:00').label, 'Morning');
      expect(slotPeriod('12:00').label, 'Afternoon');
      expect(slotPeriod('18:00'), (label: 'Evening', night: true));
      expect(slotPeriod('21:30').label, 'Night');
    });
    test('accessDayPreset matches the three sets, anything else is custom', () {
      expect(accessDayPreset([1, 2, 3, 4, 5]), 'mon-fri');
      expect(accessDayPreset([6, 5, 4, 3, 2, 1]), 'mon-sat');
      expect(accessDayPreset([0, 1, 2, 3, 4, 5, 6]), 'all');
      expect(accessDayPreset([1, 3]), 'custom');
    });
    test('applySportAccess makes one window per slot per court and merges days and courts across sports', () {
      final d = PlanWizardDraft()
        ..includedSportIds = ['a', 'b']
        ..sportAccess = {
          'a': SportAccess(courtIds: ['c1', 'c2'], days: [1, 2], slots: [SportSlot(id: 's1')]),
          'b': SportAccess(courtIds: ['c3'], days: [6], slots: [SportSlot(id: 's2', startTime: '18:00', endTime: '19:00')]),
        };
      applySportAccess(d);
      expect(d.courtIds, ['c1', 'c2', 'c3']);
      expect(d.playingDays, [1, 2, 6]);
      expect(d.timeWindows.map((w) => w.courtId), ['c1', 'c2', 'c3']);
      expect(d.timeWindows.last.startTime, '18:00');
    });
    test('sportAccessProblem names the first sport that is incomplete', () {
      final d = PlanWizardDraft()
        ..includedSportIds = ['a']
        ..sportAccess = {'a': SportAccess(days: [1], slots: [SportSlot(id: 's')])};
      expect(sportAccessProblem(d, (_) => 'Badminton'), 'Select at least one Badminton court.');
      d.sportAccess['a']!.courtIds = ['c1'];
      expect(sportAccessProblem(d, (_) => 'Badminton'), isNull);
      d.sportAccess['a']!.slots = [];
      expect(sportAccessProblem(d, (_) => 'Badminton'), 'Add at least one time slot for Badminton.');
    });
    test('accessFromWindows groups windows by sport, one slot per distinct time', () {
      final d = PlanWizardDraft()
        ..timeWindows = [
          PlanTimeWindow(id: 'w1', courtId: 'c1', daysOfWeek: [1, 2]),
          PlanTimeWindow(id: 'w2', courtId: 'c2', daysOfWeek: [2, 3]),
        ];
      accessFromWindows(d, (_) => 'a');
      expect(d.includedSportIds, ['a']);
      expect(d.sportAccess['a']!.courtIds, ['c1', 'c2']);
      expect(d.sportAccess['a']!.days, [1, 2, 3]);
      expect(d.sportAccess['a']!.slots, hasLength(1));
    });
  });
}
