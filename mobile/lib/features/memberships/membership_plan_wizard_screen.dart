import '../../core/utils/batch_name.dart';
import '../../shared/widgets/day_chip.dart';
import '../../core/utils/slot_times.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/membership.dart';
import '../../data/models/membership_session.dart';
import '../../data/models/playing_area.dart';
import '../../data/models/sport.dart';
import '../../data/repositories/repository_providers.dart';
import '../../shared/widgets/app_card.dart';
import '../../shared/widgets/app_dropdown.dart';
import '../authentication/session_controller.dart';
import '../../core/routing/page_transitions.dart';
import 'duplicate_guards.dart';
import 'plan_created_screen.dart';
import 'plan_wizard.dart';

/// Memberships → Plans → New plan — mirrors the web's Create Membership Plan wizard
/// (src/features/memberships/components/create-plan-wizard-page.tsx), step for step:
///
///   1 Plan Details        — name, payment type (time based or recurring), price, duration, joining fee, deposit
///   2 Court Access        — which courts, playing days, time slots, booking rules
///   3 Review & Create     — confirm everything, then publish
///
/// Saving creates the plan and then one recurring session slot per time slot added in step 2 — the
/// same two calls the web makes — so a member who joins the plan is offered exactly those slots.
/// Pops `true` once the plan exists.
class MembershipPlanWizardScreen extends ConsumerStatefulWidget {
  /// [copyFrom] starts the wizard from an existing plan ("Create similar"): the same description, category, type, price, duration,
  /// fees, badge, courts, days and time slots, ready to change. Nothing is saved until Create Plan.
  const MembershipPlanWizardScreen({super.key, this.copyFrom});

  final MembershipPlan? copyFrom;

  @override
  ConsumerState<MembershipPlanWizardScreen> createState() => _MembershipPlanWizardScreenState();
}

class _CourtOption {
  const _CourtOption({required this.id, required this.name, required this.facilitySportId, required this.sportName, required this.indoor});
  final String id;
  final String name;
  final String facilitySportId;
  final String sportName;
  final bool indoor;
}

class _MembershipPlanWizardScreenState extends ConsumerState<MembershipPlanWizardScreen> {
  final _d = PlanWizardDraft();

  final _name = TextEditingController();
  final _description = TextEditingController();
  final _badge = TextEditingController(text: 'Popular');
  final _price = TextEditingController();
  final _joiningFee = TextEditingController();
  final _deposit = TextEditingController();
  final _customMonths = TextEditingController();

  int _step = 0;
  final Set<String> _touched = {};
  bool _customDurationOpen = false;

  /// Court Access: the sport being edited, the sports whose day pills are on Custom, and whether Booking Rules is open.
  String? _activeSportId;
  final Set<String> _customDaysSports = {};
  bool _rulesOpen = false;

  List<_CourtOption> _courts = const [];

  /// Every plan and slot that already exists — a new plan can't repeat one of them exactly.
  List<MembershipPlan> _existingPlans = const [];
  List<AssignableBatch> _existingBatches = const [];
  bool _loadingCourts = true;

  bool _saving = false;
  String? _error;

  /// Set when a save found another plan already carrying this exact full name (the name is unique per club).

  // A plan that was created but whose time slots only partly saved must not be created a second
  // time on retry (its name is unique) — remember what already exists and carry on from there.
  MembershipPlan? _createdPlan;
  final Set<String> _savedWindowIds = {};

  bool get _planLocked => _createdPlan != null;

  @override
  void initState() {
    super.initState();
    final src = widget.copyFrom;
    if (src != null) _applyCopy(src);
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadCourts());
  }

  /// The plan's own details, copied into the draft and the fields. Its courts and time slots follow once they are loaded.
  void _applyCopy(MembershipPlan p) {
    _d
      ..name = p.name
      ..description = p.description ?? ''
      ..planType = p.planType == 'RECURRING' ? 'RECURRING' : 'TIME_BASED'
      ..priceInr = p.priceInr
      ..durationDays = p.durationDays
      ..joiningFeeInr = p.joiningFeeInr ?? 0
      ..securityDepositInr = p.securityDepositInr ?? 0
      ..showBadge = p.badgeText != null && p.badgeText!.trim().isNotEmpty
      ..badgeText = (p.badgeText != null && p.badgeText!.trim().isNotEmpty) ? p.badgeText! : 'Popular'
      ..features = [...p.features];
    if (p.category != null && planCategories.contains(p.category)) _d.category = p.category!;
    _name.text = p.name;
    _description.text = _d.description;
    _badge.text = _d.badgeText;
    _price.text = p.priceInr > 0 ? '${p.priceInr}' : '';
    _joiningFee.text = _d.joiningFeeInr > 0 ? '${_d.joiningFeeInr}' : '';
    _deposit.text = _d.securityDepositInr > 0 ? '${_d.securityDepositInr}' : '';
    if (!durationPresets.any((x) => x.days == p.durationDays)) {
      _customDurationOpen = true;
      _customMonths.text = '${planMonths(p.durationDays)}';
    }
  }

  /// Once the courts are known: the source plan's courts and time slots, and its name without the court part the app added.
  void _applyCopySlots(MembershipPlan src, List<_CourtOption> courts, List<AssignableBatch> batches) {
    final mine = [for (final b in batches) if (b.planId == src.id && courts.any((c) => c.id == b.courtId)) b];
    final courtIds = <String>[];
    for (final b in mine) {
      if (!courtIds.contains(b.courtId)) courtIds.add(b.courtId);
    }
    String clock(String x) => x.length >= 5 ? x.substring(0, 5) : x;
    _d.courtIds = courtIds;
    _d.timeWindows = [
      for (final b in mine)
        PlanTimeWindow(
          id: newPlanWindowId(),
          courtId: b.courtId,
          daysOfWeek: [...b.daysOfWeek]..sort(),
          startTime: clock(b.startTime),
          endTime: clock(b.endTime),
          capacity: b.capacity,
        ),
    ];
    final days = {for (final b in mine) ...b.daysOfWeek}.toList()..sort();
    if (days.isNotEmpty) _d.playingDays = days;
    accessFromWindows(_d, (id) => courts.where((c) => c.id == id).firstOrNull?.facilitySportId);
    _activeSportId = _d.includedSportIds.firstOrNull;
    final names = [for (final id in courtIds) courts.where((c) => c.id == id).firstOrNull?.name ?? ''];
    final suffix = ' - ${names.map((n) => n.trim()).where((n) => n.isNotEmpty).join(', ')}';
    if (suffix.length > 3 && src.name.endsWith(suffix)) {
      final base = src.name.substring(0, src.name.length - suffix.length);
      _d.name = base;
      _name.text = base;
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _description, _badge, _price, _joiningFee, _deposit, _customMonths]) {
      c.dispose();
    }
    super.dispose();
  }

  String? get _facilityId => ref.read(sessionControllerProvider).facility?.id;

  Future<void> _loadCourts() async {
    final fid = _facilityId;
    if (fid == null) {
      setState(() => _loadingCourts = false);
      return;
    }
    try {
      final sportsRepo = ref.read(sportsRepositoryProvider);
      final membershipRepo = ref.read(membershipRepositoryProvider);
      final loaded = await Future.wait<Object>([
        ref.read(playingAreaRepositoryProvider).getPlayingAreas(fid),
        sportsRepo.getActiveSports(),
        sportsRepo.getFacilitySports(fid),
        membershipRepo.getFacilityPlans(fid),
        membershipRepo.listAssignableBatches(fid),
      ]);
      final areas = loaded[0] as List<PlayingArea>;
      final sports = loaded[1] as List<Sport>;
      final facilitySports = loaded[2] as List<FacilitySport>;
      String sportName(String facilitySportId) {
        final fs = facilitySports.where((f) => f.id == facilitySportId).firstOrNull;
        if (fs == null) return 'Sport';
        if (fs.customSportName != null && fs.customSportName!.isNotEmpty) return fs.customSportName!;
        return sports.where((s) => s.id == fs.sportId).firstOrNull?.name ?? 'Sport';
      }

      final courts = [
        for (final a in areas)
          if (a.status == 'ACTIVE' && !a.archived)
            _CourtOption(
              id: a.id,
              name: a.name,
              facilitySportId: a.facilitySportId,
              sportName: sportName(a.facilitySportId),
              indoor: a.areaType == 'INDOOR',
            ),
      ]..sort((a, b) => a.name.compareTo(b.name));
      final plans = loaded[3] as List<MembershipPlan>;
      final batches = loaded[4] as List<AssignableBatch>;
      if (mounted) {
        setState(() {
          _courts = courts;
          _existingPlans = plans;
          _existingBatches = batches;
          final src = widget.copyFrom;
          if (src != null) {
            _applyCopySlots(src, courts, batches);
          } else if (courts.isNotEmpty && _d.includedSportIds.isEmpty && {for (final c in courts) c.facilitySportId}.length == 1) {
            // One sport only: start with it already in the plan, so the first look is not an empty list.
            final only = courts.first.facilitySportId;
            _activeSportId = only;
            _d.sportAccess[only] = defaultSportAccess();
            _d.includedSportIds = [only];
            applySportAccess(_d);
          }
        });
      }
    } on AppException {
      // The step shows "no active courts" and the owner can retry by re-entering the screen.
    } finally {
      if (mounted) setState(() => _loadingCourts = false);
    }
  }

  // ── navigation ─────────────────────────────────────────────────────────

  /// The existing plan this draft would exactly repeat (same courts, days and hours), if any.
  MembershipPlan? get _duplicatePlan => findDuplicatePlan(
        [for (final w in _d.timeWindows) SlotShape(courtId: w.courtId, daysOfWeek: w.daysOfWeek, startTime: w.startTime, endTime: w.endTime)],
        _existingPlans,
        _existingBatches,
      );

  Map<String, String> get _errors {
    final errors = planFieldErrors(_step, _d);
    final dup = _duplicatePlan;
    if (_step == 1 && !_planLocked) {
      // The sport-by-sport messages ("Select at least one Badminton court.") replace the plan-wide ones.
      errors.removeWhere((k, _) => k == 'courtIds' || k == 'playingDays' || k == 'timeWindows');
      final problem = sportAccessProblem(_d, _sportName);
      if (_d.includedSportIds.isEmpty) {
        errors['courtIds'] = 'Include at least one sport in this plan.';
      } else if (problem != null) {
        errors['timeWindows'] = problem;
      }
    }
    if (_step == 1 && dup != null && !_planLocked) errors['timeWindows'] = duplicatePlanMessage(dup.name);
    // A club can't have two plans with the same name (the database enforces it) — say so on the name instead of failing on save.
    if (_step == 0 && !_planLocked && _nameTaken) errors['name'] = 'A plan with this name already exists. Give this plan a different name.';
    return errors;
  }
  String? _show(String field) => _touched.contains(field) ? _errors[field] : null;

  /// Applies a typed value without rebuilding the page — it only rebuilds when that changes which
  /// errors are showing.
  void _typed(VoidCallback assign) {
    final before = _errors.toString();
    assign();
    if (_touched.isNotEmpty && before != _errors.toString()) setState(() {});
  }

  void _next() {
    final errors = _errors;
    if (errors.isNotEmpty) {
      setState(() => _touched.addAll(errors.keys));
      return;
    }
    setState(() {
      _touched.clear();
      _step = (_step + 1).clamp(0, 2);
    });
  }

  void _back() {
    if (_step == 0) {
      Navigator.of(context).pop(false);
      return;
    }
    setState(() {
      _touched.clear();
      _step -= 1;
    });
  }

  void _goTo(int step) {
    if (_planLocked && step < 1) return;
    setState(() {
      _touched.clear();
      _step = step;
    });
  }

  Future<void> _submit() async {
    if (_saving) return;
    for (var s = 0; s <= 1; s++) {
      if (validatePlanStep(s, _d) != null) {
        setState(() {
          _step = s;
          _touched.addAll(planFieldErrors(s, _d).keys);
        });
        return;
      }
    }
    final fid = _facilityId;
    if (fid == null) {
      setState(() => _error = 'Complete your facility setup before creating a plan.');
      return;
    }
    final dup = _duplicatePlan;
    if (dup != null && !_planLocked) {
      setState(() {
        _step = 1;
        _touched.add('timeWindows');
        _error = duplicatePlanMessage(dup.name);
      });
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = ref.read(membershipRepositoryProvider);
      final plan = _createdPlan ??
          await repo.createPlan(MembershipPlanInput(
            facilityId: fid,
            name: _fullPlanName,
            description: _d.description.trim().isEmpty ? null : _d.description.trim(),
            category: _d.category,
            planType: _d.planType,
            priceInr: _d.priceInr,
            durationDays: _d.durationDays,
            joiningFeeInr: _d.joiningFeeInr > 0 ? _d.joiningFeeInr : null,
            securityDepositInr: _d.securityDepositInr > 0 ? _d.securityDepositInr : null,
            badgeText: _d.showBadge ? (_d.badgeText.trim().isEmpty ? 'Popular' : _d.badgeText.trim()) : null,
            features: composePlanFeatures(_d),
          ));
      _createdPlan = plan;

      // The time slots become real recurring slots now that the plan they belong to exists.
      final sessionRepo = ref.read(membershipSessionRepositoryProvider);
      for (final w in _d.timeWindows) {
        if (_savedWindowIds.contains(w.id)) continue;
        final court = _courts.where((c) => c.id == w.courtId).firstOrNull;
        if (court == null) continue;
        await sessionRepo.createBatch(MembershipBatchInput(
          facilityId: fid,
          planId: plan.id,
          facilitySportId: court.facilitySportId,
          courtId: w.courtId,
          name: newBatchName(plan.name, w.startTime, w.endTime),
          daysOfWeek: [...w.daysOfWeek]..sort(),
          startTime: w.startTime,
          endTime: w.endTime,
          capacity: w.capacity,
        ));
        _savedWindowIds.add(w.id);
      }
      if (!mounted) return;
      // The plan's own slots, for the plan page the success screen can open (best effort).
      var planBatches = const <AssignableBatch>[];
      try {
        planBatches = await repo.listAssignableBatches(fid, planId: plan.id);
      } on AppException catch (_) {}
      if (!mounted) return;
      // Replacing this route completes it with true, so the plan list behind refreshes at once.
      Navigator.of(context).pushReplacement<bool, bool>(
        AppPageRoute<bool>(
          builder: (_) => PlanCreatedScreen(
            plan: plan,
            facilityId: fid,
            venueName: ref.read(sessionControllerProvider).facility?.name,
            sportCount: _d.includedSportIds.length,
            courtCount: _d.courtIds.length,
            batches: planBatches,
          ),
        ),
        result: true,
      );
    } on AppException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    }
  }

  // ── build ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final last = _step == 2;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(title: Text(widget.copyFrom == null ? 'Create Plan' : 'Create Similar Plan')),
        bottomNavigationBar: SafeArea(
          child: Container(
            padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.md),
            decoration: BoxDecoration(color: tokens.surface0, border: Border(top: BorderSide(color: tokens.borderColor))),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _saving || (_planLocked && _step <= 1) ? null : _back,
                    icon: const Icon(Icons.arrow_back, size: 18),
                    label: Text(_step == 0 ? 'Cancel' : 'Back'),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: _saving ? null : (last ? _submit : _next),
                    child: _saving
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Flexible(
                                child: Text(
                                  last ? (_planLocked ? 'Finish saving slots' : 'Create Membership Plan') : 'Next: ${planWizardSteps[_step + 1].title}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (!last) ...[const SizedBox(width: 6), const Icon(Icons.arrow_forward, size: 18)],
                            ],
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
        body: ListView(
          // A list per step, so each opens at its top — one shared list kept its scroll position and
          // opened the next step part-way down it.
          key: ValueKey(_step),
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            _WizardStepper(
              current: _step,
              furthest: furthestReachablePlanStep(_d),
              onSelect: _goTo,
            ),
            const SizedBox(height: AppSpacing.lg),
            if (_step == 0) ..._stepDetails(tokens),
            if (_step == 1) ..._stepCourtAccess(tokens),
            if (_step == 2) ..._stepReview(tokens),
            const SizedBox(height: AppSpacing.lg),
          ],
        ),
      ),
    );
  }

  // ── shared bits ────────────────────────────────────────────────────────

  Widget _heading(String title, String subtitle) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(subtitle, style: AppTypography.secondary(context)),
          const SizedBox(height: AppSpacing.md),
        ],
      );

  Widget _error_(String? message) => message == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(message, style: TextStyle(fontSize: 12, color: context.tokens.destructive)),
        );

  Widget _note(IconData icon, Color color, String title, String body) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: tokens.surface1,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: tokens.borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(AppRadius.md)),
            child: Icon(icon, size: 19, color: color),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(body, style: AppTypography.caption(context)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _banner(String text) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(color: tokens.electricBlue.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 16, color: tokens.electricBlue),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 12))),
        ],
      ),
    );
  }

  Widget _switchRow(String label, bool value, ValueChanged<bool> onChanged) => Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 2),
        decoration: BoxDecoration(
          border: Border.all(color: context.tokens.borderColor),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Row(
          children: [
            Expanded(child: Text(label, style: const TextStyle(fontSize: 14))),
            Switch(value: value, onChanged: onChanged),
          ],
        ),
      );

  // ── step 1 — Plan Details ──────────────────────────────────────────────

  /// What the plan is called: the typed name plus the court(s) chosen under Court Access.
  bool get _nameTaken => _fullPlanName.isNotEmpty && _existingPlans.any((x) => x.name.trim().toLowerCase() == _fullPlanName.toLowerCase());

  String get _fullPlanName => _d.name.trim();

  List<Widget> _stepDetails(AppColorTokens tokens) {
    return [
      _heading('Plan Details', 'Name it, choose how it is paid, set the price and how long it lasts.'),
      if (widget.copyFrom != null) ...[
        _banner('Starting from “${widget.copyFrom!.name}”. Change the name, then the price, days or time slots to make it a different plan.'),
        const SizedBox(height: AppSpacing.md),
      ],
      TextField(
        controller: _name,
        textCapitalization: TextCapitalization.words,
        onChanged: (v) => _typed(() => _d.name = v),
        decoration: InputDecoration(
          labelText: 'Plan Name *',
          hintText: 'Monthly Membership',
          errorText: _show('name'),
          helperText: 'e.g. Monthly Membership, 3 Months Plan, Weekend Plan.',
          helperMaxLines: 3,
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      const SizedBox(height: AppSpacing.lg),
      ..._configurationFields(tokens),
    ];
  }

  /// A closed-by-default section for the choices most plans leave alone. [summary] says what is set while it is closed; it opens by
  /// itself when one of its fields has an error to show ([open]).
  Widget _moreOptions({required String key, required String title, required String summary, required List<Widget> children, bool open = false}) {
    final tokens = context.tokens;
    return Container(
      decoration: BoxDecoration(border: Border.all(color: tokens.borderColor), borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: ValueKey('$key-$open'),
          initiallyExpanded: open,
          tilePadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          childrenPadding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
          subtitle: Text(summary, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTypography.caption(context)),
          children: children,
        ),
      ),
    );
  }

  // ── step 1, continued — payment type, price, duration, fees ───────────

  Widget _planTypeCard({required bool selected, required IconData icon, required String title, required String subtitle, required VoidCallback onTap}) {
    final tokens = context.tokens;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: selected ? tokens.primary.withValues(alpha: 0.10) : null,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: selected ? tokens.primary : tokens.borderColor, width: selected ? 1.5 : 1),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: selected ? tokens.primary : null,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: selected ? null : Border.all(color: tokens.borderColor),
              ),
              child: Icon(icon, size: 19, color: selected ? tokens.onPrimary : tokens.textSecondary),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: AppTypography.caption(context)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _setDuration(int days) => setState(() => _d.durationDays = days);

  /// Duration (fixed plans) / Billing Interval (recurring plans): 1 Month, 3 Months, 6 Months, 1 Year or Custom. "Custom" opens a months box.
  Widget _durationDropdown() {
    final tokens = context.tokens;
    final matched = durationPresets.where((p) => p.days == _d.durationDays).map((p) => p.label).firstOrNull;
    final selected = _customDurationOpen || matched == null ? 'Custom' : matched;
    final recurring = _d.isRecurring;
    final dropdown = AppDropdown<String>(
          key: const ValueKey('plan-duration-dropdown'),
          initialValue: selected,
          decoration: InputDecoration(labelText: recurring ? 'Billing Interval *' : 'Duration *', errorText: selected == 'Custom' ? null : _show('durationDays')),
          items: [for (final p in durationPresets) DropdownMenuItem(value: p.label, child: Text(p.label))],
          onChanged: (label) {
            final preset = durationPresets.where((p) => p.label == label).firstOrNull;
            if (preset == null) return;
            if (preset.days == null) {
              // A value that happens to equal a preset would keep that preset selected too, so nudge off it — only Custom should be active.
              final days = durationPresets.any((pp) => pp.days == _d.durationDays) ? _d.durationDays + 1 : _d.durationDays;
              _customMonths.text = '${planMonths(days)}';
              setState(() {
                _customDurationOpen = true;
                _d.durationDays = days;
              });
            } else {
              _customDurationOpen = false;
              _setDuration(preset.days!);
            }
          },
    );
    if (selected != 'Custom') return dropdown;
    // Custom: the months box sits right beside the dropdown.
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 3, child: dropdown),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          flex: 2,
          child: TextField(
            key: const ValueKey('plan-custom-months'),
            controller: _customMonths,
            autofocus: _customDurationOpen,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (raw) {
              final months = int.tryParse(raw.trim()) ?? 0;
              // Blank / zero means "no valid value yet" — 0 days, which validation blocks Next on.
              _setDuration(months >= 1 ? months * 30 : 0);
            },
            decoration: InputDecoration(
              hintText: 'Number of months',
              suffixText: _customMonths.text.trim() == '1' ? 'month' : 'months',
              errorText: _show('durationDays'),
              isDense: true,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
                borderSide: BorderSide(color: _show('durationDays') != null ? tokens.destructive : tokens.primary),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _moneyField({
    required TextEditingController controller,
    required String label,
    required String hint,
    String? helper,
    String? error,
    required ValueChanged<int> onChanged,
  }) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      onChanged: (v) => _typed(() => onChanged(int.tryParse(v.trim()) ?? 0)),
      decoration: InputDecoration(labelText: label, hintText: hint, prefixText: '₹ ', helperText: helper, errorText: error),
    );
  }

  List<Widget> _configurationFields(AppColorTokens tokens) {
    final recurring = _d.isRecurring;
    final price = _moneyField(
      controller: _price,
      label: 'Membership Price (₹) *',
      hint: '2500',
      error: _show('priceInr'),
      onChanged: (v) => _d.priceInr = v,
    );
    return [
      Text('Payment Type *', style: AppTypography.rowTitle(context)),
      const SizedBox(height: AppSpacing.sm),
      _planTypeCard(
        selected: !recurring,
        icon: Icons.calendar_today_outlined,
        title: 'Time Based',
        subtitle: 'Pay once for a fixed period',
        onTap: () => setState(() => _d.planType = 'TIME_BASED'),
      ),
      const SizedBox(height: AppSpacing.sm),
      _planTypeCard(
        selected: recurring,
        icon: Icons.all_inclusive_rounded,
        title: 'Recurring',
        subtitle: 'Renews automatically',
        onTap: () => setState(() => _d.planType = 'RECURRING'),
      ),
      const SizedBox(height: AppSpacing.lg),
      // Price on the left and the duration on the right when there is room; stacked on a phone.
      LayoutBuilder(builder: (context, c) {
        if (c.maxWidth < 520) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [price, const SizedBox(height: AppSpacing.md), _durationDropdown()]);
        }
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: price),
          const SizedBox(width: AppSpacing.md),
          Expanded(child: _durationDropdown()),
        ]);
      }),
      const SizedBox(height: AppSpacing.md),
      if (recurring) ...[
        _note(Icons.all_inclusive_rounded, tokens.primary, 'Recurring Payment', 'Renews every cycle'),
        const SizedBox(height: AppSpacing.sm),
        _note(Icons.credit_card_outlined, tokens.electricBlue, 'Auto-Renewal', 'Charged automatically'),
      ] else
        _note(Icons.credit_card_outlined, tokens.primary, 'One-time Payment', 'Pay once, active until expiry'),
      const SizedBox(height: AppSpacing.lg),
      _moreOptions(
        key: 'plan-more-fees',
        title: 'Joining Fee / Security Deposit',
        summary: [
          _d.joiningFeeInr > 0 ? 'Joining fee ₹${_d.joiningFeeInr}' : 'No joining fee',
          _d.securityDepositInr > 0 ? 'Deposit ₹${_d.securityDepositInr}' : 'no deposit',
        ].join(' · '),
        open: _show('joiningFeeInr') != null || _show('securityDepositInr') != null,
        children: [
          _moneyField(
            controller: _joiningFee,
            label: 'Joining Fee (Optional)',
            hint: 'Enter joining fee',
            helper: 'One-time fee charged during registration (e.g. ₹500).',
            error: _show('joiningFeeInr'),
            onChanged: (v) => _d.joiningFeeInr = v,
          ),
          const SizedBox(height: AppSpacing.md),
          _moneyField(
            controller: _deposit,
            label: 'Security Deposit (Optional)',
            hint: 'Enter security deposit',
            helper: 'Refundable amount (e.g. ₹1,000).',
            error: _show('securityDepositInr'),
            onChanged: (v) => _d.securityDepositInr = v,
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.md),
      _banner(
        recurring
            ? 'This membership will automatically renew ${planBillingIntervalLabel(_d.durationDays)}. Members can cancel at any time from their account or by contacting the club.'
            : 'This membership has a fixed duration and will expire automatically at the end of the selected period.',
      ),
    ];
  }

  // ── step 2 — Court Access ──────────────────────────────────────────────

  Future<void> _pickSlotTime(SportSlot s, {required bool start}) async {
    final parts = (start ? s.startTime : s.endTime).split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.tryParse(parts[0]) ?? 7, minute: int.tryParse(parts[1]) ?? 0),
    );
    if (picked == null) return;
    final text = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    _changeAccess(() {
      if (start) {
        // Membership slots are mostly an hour: picking a start moves the end to the next hour.
        s.startTime = text;
        s.endTime = oneHourAfter(text);
      } else {
        s.endTime = text;
      }
    });
  }

  /// Applies a change to a sport's access and recomputes the plan's courts, days and time windows from it.
  void _changeAccess(VoidCallback change) {
    setState(() {
      change();
      applySportAccess(_d);
    });
  }

  /// The sports that have courts, in court order.
  List<({String id, String name, List<_CourtOption> courts})> get _sports {
    final out = <({String id, String name, List<_CourtOption> courts})>[];
    for (final c in _courts) {
      final at = out.indexWhere((s) => s.id == c.facilitySportId);
      if (at < 0) {
        out.add((id: c.facilitySportId, name: c.sportName, courts: [c]));
      } else {
        out[at].courts.add(c);
      }
    }
    return out;
  }

  String _sportName(String id) => _sports.where((s) => s.id == id).firstOrNull?.name ?? 'this sport';

  void _toggleSport(String id) {
    final on = _d.includedSportIds.contains(id);
    _activeSportId = id;
    _changeAccess(() {
      if (on) {
        _d.includedSportIds = _d.includedSportIds.where((x) => x != id).toList();
      } else {
        final existing = _d.sportAccess[id];
        _d.sportAccess[id] = existing != null && (existing.slots.isNotEmpty || existing.courtIds.isNotEmpty) ? existing : defaultSportAccess();
        _d.includedSportIds = [..._d.includedSportIds, id];
      }
    });
  }

  List<Widget> _stepCourtAccess(AppColorTokens tokens) {
    final sports = _sports;
    final active = sports.where((s) => s.id == _activeSportId).firstOrNull ?? (sports.isEmpty ? null : sports.first);
    return [
      _heading('Court Access', 'Select which sports and courts members can use, and when.'),
      if (_loadingCourts)
        Text('Loading Courts…', style: AppTypography.caption(context))
      else if (active == null)
        Text('No active courts are set up at this facility yet.', style: AppTypography.caption(context))
      else ...[
        _sportPicker(sports, active.id, tokens),
        const SizedBox(height: AppSpacing.md),
        _sportCard(active, tokens),
        const SizedBox(height: AppSpacing.md),
        _bookingRules(tokens),
        const SizedBox(height: AppSpacing.md),
        _accessSummary(sports, tokens),
      ],
      _error_(_show('courtIds') ?? _show('timeWindows')),
    ];
  }

  /// Phone version of the Select Sports panel: one tile per sport — tick it to put it in the plan, tap it to set it up.
  Widget _sportPicker(List<({String id, String name, List<_CourtOption> courts})> sports, String activeId, AppColorTokens tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Select Sports', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        Text('Choose the sports to include in this plan and configure access for each.', style: AppTypography.caption(context)),
        const SizedBox(height: AppSpacing.sm),
        for (final s in sports)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Container(
              decoration: BoxDecoration(
                color: s.id == activeId ? tokens.primary.withValues(alpha: 0.08) : null,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(color: s.id == activeId ? tokens.primary : tokens.borderColor, width: s.id == activeId ? 1.5 : 1),
              ),
              child: Row(
                children: [
                  Checkbox(
                    key: ValueKey('include-sport-${s.id}'),
                    value: _d.includedSportIds.contains(s.id),
                    onChanged: (_) => _toggleSport(s.id),
                  ),
                  Expanded(
                    child: InkWell(
                      key: ValueKey('select-sport-${s.id}'),
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      onTap: () => setState(() => _activeSportId = s.id),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(s.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                                  Text('${s.courts.length} ${s.courts.length == 1 ? 'Court' : 'Courts'}', style: AppTypography.caption(context)),
                                ],
                              ),
                            ),
                            Icon(Icons.chevron_right, color: tokens.textSecondary),
                            const SizedBox(width: AppSpacing.sm),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _sectionTitle(String title, String hint, {Widget? trailing}) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
        child: Row(
          children: [
            Expanded(
              child: Text.rich(TextSpan(children: [
                TextSpan(text: title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                TextSpan(text: '  $hint', style: AppTypography.caption(context)),
              ])),
            ),
            ?trailing,
          ],
        ),
      );

  Widget _pill(String label, bool on, VoidCallback onTap, {Key? key}) {
    final tokens = context.tokens;
    return InkWell(
      key: key,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      onTap: onTap,
      child: Container(
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? tokens.primary.withValues(alpha: 0.08) : null,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: on ? tokens.primary : tokens.borderColor, width: on ? 1.5 : 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: Text(label, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: on ? tokens.primary : tokens.textSecondary))),
            if (on) ...[const SizedBox(width: 4), Icon(Icons.check, size: 14, color: tokens.primary)],
          ],
        ),
      ),
    );
  }

  /// One sport's access: Include in Plan, courts, access days, time slots.
  Widget _sportCard(({String id, String name, List<_CourtOption> courts}) sport, AppColorTokens tokens) {
    final included = _d.includedSportIds.contains(sport.id);
    final a = _d.sportAccess[sport.id] ?? SportAccess();
    final allSelected = sport.courts.isNotEmpty && sport.courts.every((c) => a.courtIds.contains(c.id));
    final preset = accessDayPreset(a.days);
    final custom = _customDaysSports.contains(sport.id) || preset == 'custom';
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: sport.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  TextSpan(text: '  ${sport.courts.length} ${sport.courts.length == 1 ? 'Court' : 'Courts'}', style: AppTypography.caption(context)),
                ])),
              ),
              Text('Include in Plan', style: AppTypography.caption(context)),
              Switch(key: ValueKey('include-switch-${sport.id}'), value: included, onChanged: (_) => _toggleSport(sport.id)),
            ],
          ),
          if (!included)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Text('${sport.name} is not in this plan. Turn on Include in Plan to choose its courts, days and time slots.', style: AppTypography.caption(context)),
            )
          else ...[
            const Divider(height: AppSpacing.xl),
            _sectionTitle(
              'Court Access',
              '(Select courts for this sport)',
              trailing: InkWell(
                onTap: () => _changeAccess(() => a.courtIds = allSelected ? [] : sport.courts.map((c) => c.id).toList()),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  SizedBox(width: 24, height: 24, child: Checkbox(value: allSelected, onChanged: (_) => _changeAccess(() => a.courtIds = allSelected ? [] : sport.courts.map((c) => c.id).toList()))),
                  const SizedBox(width: 4),
                  Text('All', style: AppTypography.caption(context)),
                ]),
              ),
            ),
            for (final c in sport.courts) _courtTile(c, a, tokens),
            const Divider(height: AppSpacing.xl),
            _sectionTitle('Access Days', '(When can members play?)'),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: AppSpacing.sm,
              crossAxisSpacing: AppSpacing.sm,
              childAspectRatio: 4.2,
              children: [
                for (final p in accessDayPresets)
                  _pill(p.label, !custom && preset == p.key, () {
                    _customDaysSports.remove(sport.id);
                    _changeAccess(() => a.days = [...p.days]);
                  }, key: ValueKey('days-${p.key}')),
                _pill('Custom', custom, () => setState(() => _customDaysSports.add(sport.id)), key: const ValueKey('days-custom')),
              ],
            ),
            if (custom) ...[
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (var i = 0; i < 7; i++)
                    DayChip(
                      label: planDayAbbr[i],
                      selected: a.days.contains(i),
                      onChanged: (on) => _changeAccess(() => a.days = on ? ([...a.days, i]..sort()) : a.days.where((d) => d != i).toList()),
                    ),
                ],
              ),
            ],
            const Divider(height: AppSpacing.xl),
            _sectionTitle('Playing Time Slots', '(When can members book?)'),
            for (final s in a.slots) _slotCard(sport.name, a, s, tokens),
            if (a.slots.isEmpty) Text('No time slots yet. Add one below.', style: AppTypography.caption(context)),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              onPressed: () => _changeAccess(() {
                final last = a.slots.isEmpty ? null : a.slots.last;
                final next = last == null ? (start: '07:00', end: '08:00') : followingSlot(last.startTime, last.endTime);
                a.slots.add(SportSlot(id: newPlanWindowId(), startTime: next.start, endTime: next.end));
              }),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add Time Slot'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _courtTile(_CourtOption c, SportAccess a, AppColorTokens tokens) {
    final selected = a.courtIds.contains(c.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: InkWell(
        key: ValueKey('court-${c.id}'),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: () => _changeAccess(() => a.courtIds = selected ? a.courtIds.where((x) => x != c.id).toList() : [...a.courtIds, c.id]),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
          decoration: BoxDecoration(
            color: selected ? tokens.primary.withValues(alpha: 0.08) : null,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: selected ? tokens.primary : tokens.borderColor, width: selected ? 1.5 : 1),
          ),
          child: Row(
            children: [
              Icon(selected ? Icons.check_circle : Icons.circle_outlined, size: 22, color: selected ? tokens.primary : tokens.textSecondary),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                    Text('${c.indoor ? 'Indoor' : 'Outdoor'} Court', style: AppTypography.caption(context)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _slotCard(String sportName, SportAccess a, SportSlot s, AppColorTokens tokens) {
    final period = slotPeriod(s.startTime);
    final overlaps = a.slots.any((o) => o.id != s.id && s.startTime.compareTo(o.endTime) < 0 && o.startTime.compareTo(s.endTime) < 0);
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(color: tokens.surface2, borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(period.night ? Icons.nightlight_round : Icons.wb_sunny_outlined, size: 18, color: tokens.primary),
              const SizedBox(width: 6),
              Expanded(child: Text(period.label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800))),
              IconButton(
                key: ValueKey('duplicate-slot-${s.id}'),
                tooltip: 'Duplicate this time slot',
                onPressed: () => _changeAccess(() {
                  final next = followingSlot(s.startTime, s.endTime);
                  final at = a.slots.indexWhere((x) => x.id == s.id);
                  a.slots.insert(at + 1, SportSlot(id: newPlanWindowId(), startTime: next.start, endTime: next.end));
                }),
                icon: Icon(Icons.copy_outlined, color: tokens.textSecondary),
              ),
              IconButton(
                key: ValueKey('remove-slot-${s.id}'),
                tooltip: 'Remove this time slot',
                onPressed: () => _changeAccess(() => a.slots.removeWhere((x) => x.id == s.id)),
                icon: Icon(Icons.delete_outline, color: tokens.textSecondary),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => _pickSlotTime(s, start: true),
                  child: AppSelectField(decoration: const InputDecoration(labelText: 'Start'), child: Text(Formatters.time12h(s.startTime))),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: InkWell(
                  onTap: () => _pickSlotTime(s, start: false),
                  child: AppSelectField(decoration: const InputDecoration(labelText: 'End'), child: Text(Formatters.time12h(s.endTime))),
                ),
              ),
            ],
          ),
          if (overlaps) ...[
            const SizedBox(height: AppSpacing.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.warning_amber_rounded, size: 16, color: tokens.warning),
                const SizedBox(width: 6),
                Expanded(child: Text('Overlaps another slot of $sportName, allowed (courts can share capacity), just flagging it.', style: TextStyle(fontSize: 12, color: tokens.warning))),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _bookingRules(AppColorTokens tokens) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          InkWell(
            key: const ValueKey('booking-rules-toggle'),
            borderRadius: BorderRadius.circular(AppRadius.lg),
            onTap: () => setState(() => _rulesOpen = !_rulesOpen),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  Icon(Icons.event_available_outlined, color: tokens.primary),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Booking Rules (Optional)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                        Text('Limit bookings, or add advance booking rules.', style: AppTypography.caption(context)),
                      ],
                    ),
                  ),
                  Icon(_rulesOpen ? Icons.expand_less : Icons.expand_more, color: tokens.textSecondary),
                ],
              ),
            ),
          ),
          if (_rulesOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
              child: Column(
                children: [
                  _switchRow('Allow Advance Booking', _d.allowAdvanceBooking, (v) => setState(() => _d.allowAdvanceBooking = v)),
                  const SizedBox(height: AppSpacing.sm),
                  _switchRow('Limit Consecutive Slots', _d.limitConsecutiveSlots, (v) => setState(() => _d.limitConsecutiveSlots = v)),
                  const SizedBox(height: AppSpacing.sm),
                  _note(
                    Icons.lock_outline_rounded,
                    tokens.violet,
                    'Membership Reserved Time',
                    'Selected court capacity is reserved for members on this plan. Guest bookings cannot use it unless the owner explicitly releases it from the Release Member Time to Guest workflow.',
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _accessSummary(List<({String id, String name, List<_CourtOption> courts})> sports, AppColorTokens tokens) {
    final shown = [for (final s in sports) if (_d.includedSportIds.contains(s.id)) s];
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Plan Access Summary', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          Text("Here's what members can access.", style: AppTypography.caption(context)),
          const SizedBox(height: AppSpacing.sm),
          if (shown.isEmpty)
            Text('No sport is in this plan yet.', style: AppTypography.caption(context))
          else
            for (final s in shown) ...[
              Builder(builder: (_) {
                final a = _d.sportAccess[s.id];
                final names = [for (final id in a?.courtIds ?? const <String>[]) s.courts.where((c) => c.id == id).firstOrNull?.name].whereType<String>().toList();
                return Container(
                  key: ValueKey('access-summary-${s.id}'),
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(color: tokens.primary.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(AppRadius.lg)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      _kv('Courts', names.isEmpty ? '—' : '${names.join(', ')} (${names.length} total)'),
                      _kv('Days', a == null || a.days.isEmpty ? '—' : (a.days.length == 7 ? 'All Days' : formatDayRuns(a.days))),
                      _kv('Time', a == null || a.slots.isEmpty ? '—' : a.slots.map((t) => '${Formatters.time12h(t.startTime)} – ${Formatters.time12h(t.endTime)}').join('\n')),
                    ],
                  ),
                );
              }),
            ],
        ],
      ),
    );
  }

  // ── step 4 — Review & Create ───────────────────────────────────────────

  Widget _reviewSection(int n, String title, int editStep, List<Widget> children, {bool editable = true}) {
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: tokens.electricBlue.withValues(alpha: 0.15), shape: BoxShape.circle),
                  child: Text('$n', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: tokens.electricBlue)),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700))),
                if (editable && !(_planLocked && editStep < 2))
                  TextButton.icon(
                    onPressed: () => _goTo(editStep),
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Edit'),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 128, child: Text(k, style: AppTypography.caption(context))),
            Expanded(child: Text(v, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
          ],
        ),
      );

  String _inr(int v) => Formatters.currencyInr(v);

  Widget _fact(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 120, child: Text(label, style: AppTypography.caption(context))),
            Expanded(child: Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700))),
          ],
        ),
      );

  List<Widget> _stepReview(AppColorTokens tokens) {
    final recurring = _d.isRecurring;
    final priceText = recurring ? '${_inr(_d.priceInr)} / ${planPriceUnit(_d.durationDays)}' : _inr(_d.priceInr);
    final venue = ref.read(sessionControllerProvider).facility?.name;
    final included = [for (final s in _sports) if (_d.includedSportIds.contains(s.id)) s];

    return [
      _heading('Review & Create', 'Please review the membership plan details before creating it.'),
      if (_planLocked)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: _banner('The plan "${_createdPlan!.name}" has been created. Only its time slots still need saving.'),
        ),
      _reviewSection(1, 'Plan', 0, [
        Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: tokens.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(AppRadius.lg)),
              child: Icon(Icons.workspace_premium_outlined, color: tokens.primary),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_fullPlanName.isEmpty ? 'New Plan' : _fullPlanName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  Text([_d.category, if (_d.showBadge) (_d.badgeText.trim().isEmpty ? 'Popular' : _d.badgeText.trim()), ?venue].join(' · '), style: AppTypography.caption(context)),
                ],
              ),
            ),
          ],
        ),
        const Divider(height: AppSpacing.xl),
        _fact('Payment Type', recurring ? 'Recurring' : 'Time Based'),
        _fact(recurring ? 'Billing Interval' : 'Duration', recurring ? planBillingIntervalLabel(_d.durationDays) : planWizardDurationLabel(_d.durationDays)),
        _fact('Price', priceText),
        _fact('Joining Fee', _d.joiningFeeInr > 0 ? _inr(_d.joiningFeeInr) : 'None'),
        _fact('Security Deposit', _d.securityDepositInr > 0 ? '${_inr(_d.securityDepositInr)} (Refundable)' : 'None'),
        _fact('Status', 'Active'),
      ]),
      _reviewSection(2, 'Access & Rules', 1, [
        if (included.isEmpty) Text('No sport is in this plan.', style: AppTypography.caption(context)),
        for (var i = 0; i < included.length; i++) ...[
          if (i > 0) const Divider(height: AppSpacing.xl),
          Builder(builder: (_) {
            final s = included[i];
            final a = _d.sportAccess[s.id];
            final picked = {...?a?.courtIds};
            return Column(
              key: ValueKey('review-sport-${s.id}'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                Text('${picked.length} of ${s.courts.length} ${s.courts.length == 1 ? 'Court' : 'Courts'}', style: AppTypography.caption(context)),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final c in s.courts)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: picked.contains(c.id) ? tokens.primary.withValues(alpha: 0.1) : null,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: picked.contains(c.id) ? tokens.primary : tokens.borderColor),
                        ),
                        child: Text(c.name, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: picked.contains(c.id) ? tokens.primary : tokens.textSecondary)),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                _fact('Access Days', a == null || a.days.isEmpty ? '—' : (a.days.length == 7 ? 'All Days' : formatDayRuns(a.days))),
                _fact('Playing Time', a == null || a.slots.isEmpty ? '—' : a.slots.map((t) => '${Formatters.time12h(t.startTime)} – ${Formatters.time12h(t.endTime)}').join('\n')),
              ],
            );
          }),
        ],
      ]),
      _reviewSection(3, 'Booking Rules', 1, [
        _fact('Advance Booking', _d.allowAdvanceBooking ? 'Allowed' : 'Not allowed'),
        _fact('Consecutive Slots', _d.limitConsecutiveSlots ? 'Limited' : 'Unlimited'),
        Text(
          'Selected court capacity is reserved for members on this plan. Guest bookings cannot use it unless the owner releases it. ${recurring ? 'Access continues while the recurring membership remains active.' : 'Access ends when the membership expires.'}',
          style: AppTypography.caption(context),
        ),
      ]),
      _note(Icons.person_add_alt_1_outlined, tokens.primary, 'Ready to Create?', 'Once created, you can start enrolling members right away. Add your first member after creating the plan.'),
      const SizedBox(height: AppSpacing.md),
      if (_error != null)
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: tokens.destructive.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: tokens.destructive.withValues(alpha: 0.3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Unable to create membership plan.', style: TextStyle(fontWeight: FontWeight.w700, color: tokens.destructive)),
              const SizedBox(height: 2),
              Text(_error!, style: const TextStyle(fontSize: 13)),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  OutlinedButton(onPressed: _saving ? null : _submit, child: const Text('Try Again')),
                  const SizedBox(width: AppSpacing.sm),
                  if (!_planLocked) OutlinedButton(onPressed: () => _goTo(0), child: const Text('Go Back & Edit')),
                ],
              ),
            ],
          ),
        ),
    ];
  }
}

/// The four circles across the top: filled for the current step, ticked once done, and only the
/// steps already unlocked can be tapped.
class _WizardStepper extends StatelessWidget {
  const _WizardStepper({required this.current, required this.furthest, required this.onSelect});

  final int current;
  final int furthest;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < planWizardSteps.length; i++)
          Expanded(
            child: InkWell(
              onTap: i <= furthest || i <= current ? () => onSelect(i) : null,
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(child: Container(height: 2, color: i == 0 ? Colors.transparent : (i <= current ? tokens.primary : tokens.borderColor))),
                      Container(
                        width: 30,
                        height: 30,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i == current
                              ? tokens.primary
                              : i < current
                                  ? tokens.primary.withValues(alpha: 0.18)
                                  : tokens.surface2,
                        ),
                        child: i < current
                            ? Icon(Icons.check, size: 16, color: tokens.primary)
                            : Text('${i + 1}',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: i == current ? tokens.onPrimary : tokens.textSecondary,
                                )),
                      ),
                      Expanded(
                          child: Container(
                              height: 2,
                              color: i == planWizardSteps.length - 1 ? Colors.transparent : (i < current ? tokens.primary : tokens.borderColor))),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    planWizardSteps[i].label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: i == current ? FontWeight.w700 : FontWeight.w500,
                      color: i == current ? tokens.primary : tokens.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
