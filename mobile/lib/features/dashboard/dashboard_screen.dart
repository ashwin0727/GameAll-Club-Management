import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/errors/app_exception.dart';
import '../../shared/widgets/brand_logo.dart';
import '../../core/responsive/responsive_layout.dart';
import '../../core/routing/app_routes.dart';
import '../../core/routing/page_transitions.dart';
import '../bookings/guest_booking_screen.dart';
import 'dashboard_calculator.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/dashboard.dart';
import '../../data/models/facility.dart';
import '../../data/models/finance.dart'
    show
        LedgerEntry,
        LedgerPage,
        ListLedgerInput,
        FinanceDateRange,
        FinanceDateRangePreset,
        PaymentObligation,
        PendingPaymentsPage,
        PendingPaymentsSummary,
        ListPendingPaymentsInput,
        ObligationStatus,
        PendingPaymentFilters;
import '../../data/repositories/repository_providers.dart';
import '../../shared/widgets/app_avatar.dart';
import '../../shared/widgets/app_bottom_nav.dart';
import '../../shared/widgets/tab_pop_scope.dart';
import '../../shared/widgets/states.dart';
import '../authentication/session_controller.dart';
import '../notifications/notification_providers.dart';
import '../tour/tour_gate.dart' show tourRepositoryProvider;
import '../tour/tour_targets.dart';
import '../setup_progress/setup_progress_popup.dart';
import '../../data/services/supabase_provider.dart';
import '../../shared/widgets/smooth_switcher.dart';
import '../../core/access/access.dart';

const Map<DateRangePreset, String> _presetLabels = {
  DateRangePreset.today: 'Today',
  DateRangePreset.yesterday: 'Yesterday',
  DateRangePreset.thisWeek: 'This Week',
  DateRangePreset.thisMonth: 'This Month',
};

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  Facility? _facility;
  String? _facilityId;
  String? _selectedSportId;
  DateRangePreset _preset = DateRangePreset.today;
  int _revenueMonthOffset = 0;

  bool _isLoading = true;
  String? _loadError;
  DashboardSummary? _summary;
  List<LedgerEntry> _recent = const [];
  List<PaymentObligation> _needs = const [];
  int _needsCount = 0;

  /// What is actually owed right now, in rupees. The dashboard summary's
  /// `payments.pendingInr` only sums `payments` rows with status 'created',
  /// so an unpaid booking that never got a payments row reads as ₹0 even
  /// while it shows up under "Needs you". `get_pending_payments_summary` is
  /// the same source the Pending Payments screen uses, so the two agree.
  int? _outstandingInr;

  /// While the Today view is on screen the timeline, "On Court Now" and the figures refresh by themselves, so a booking
  /// that starts (or is made) while the owner is looking at the page shows up without a manual pull-to-refresh.
  static const _autoRefreshEvery = Duration(seconds: 30);
  Timer? _autoRefresh;
  bool _refreshing = false;
  int _ticks = 0;

  @override
  void initState() {
    super.initState();
    _init();
    _autoRefresh = Timer.periodic(_autoRefreshEvery, (_) => _silentRefresh());
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowReviewPopup());
  }

  /// Once per app run: while GameAll has not approved the setup yet, a closable reminder that the owner can explore meanwhile.
  static bool _reviewPopupShown = false;

  void _maybeShowReviewPopup() {
    final facility = ref.read(sessionControllerProvider).facility;
    if (!mounted || _reviewPopupShown || facility == null || !facility.awaitingApproval) return;
    _reviewPopupShown = true;
    final rejected = facility.setupReviewStatus == 'REJECTED';
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        key: const ValueKey('review-popup'),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: InkResponse(
                  onTap: () => Navigator.of(ctx).pop(),
                  radius: 20,
                  child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.close_rounded, size: 22)),
                ),
              ),
              Container(
                height: 72,
                width: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: rejected ? const Color(0xFFFDECEC) : const Color(0xFFF1EBFF),
                ),
                child: Icon(rejected ? Icons.shield_outlined : Icons.fact_check_outlined,
                    size: 34, color: rejected ? const Color(0xFFC62828) : AppColors.primary),
              ),
              const SizedBox(height: 14),
              Text.rich(
                TextSpan(
                  text: 'Your Facility Setup ',
                  children: [
                    TextSpan(
                      text: rejected ? 'Needs Changes' : 'is Under Review',
                      style: TextStyle(color: rejected ? const Color(0xFFC62828) : const Color(0xFF5B1FE8)),
                    ),
                  ],
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, height: 1.25),
              ),
              const SizedBox(height: 8),
              Text(
                rejected
                    ? (facility.setupReviewNote ?? 'GameAll needs something fixed before your facility can go live.')
                    : 'Our team is reviewing your details and documents. You can explore GameAll in the meantime. We’ll notify you as soon as it’s approved.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, height: 1.4),
              ),
              if (!rejected) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(color: const Color(0xFFEFE8FF), borderRadius: BorderRadius.circular(999)),
                  child: const Text.rich(
                    TextSpan(
                      text: 'Approval usually takes up to ',
                      children: [TextSpan(text: '24 hours.', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF5B1FE8)))],
                    ),
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: Color(0xFF2A1070)),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: Text(rejected ? 'Close' : 'Explore GameAll'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        context.push(AppRoutes.setupReview);
                      },
                      child: Text(rejected ? 'See what to fix' : 'View status', textAlign: TextAlign.center),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _autoRefresh?.cancel();
    super.dispose();
  }

  /// A refresh nobody sees: no skeleton, no error screen — the page keeps what it has and updates in place. It runs only
  /// while Today is showing, the page is the one in front (not covered by another screen or a sheet) and the app is in the
  /// foreground, and never overlaps a refresh that is still in flight.
  Future<void> _silentRefresh() async {
    if (!mounted || _isLoading || _refreshing || _facility == null) return;
    if (_preset != DateRangePreset.today) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final life = WidgetsBinding.instance.lifecycleState;
    if (life != null && life != AppLifecycleState.resumed) return;

    _refreshing = true;
    _ticks++;
    try {
      final summary = await ref.read(dashboardRepositoryProvider).getDashboardSummary(
        _facility!,
        facilitySportId: _selectedSportId,
        preset: _preset,
        revenueMonthOffset: _revenueMonthOffset,
      );
      if (!mounted || _preset != DateRangePreset.today) return;
      setState(() => _summary = summary);
      // Money lists change less often; every other tick (a minute) is plenty.
      if (_ticks % 2 == 0) await _loadExtras();
    } catch (_) {
      // Keep showing the last good data; the next tick tries again.
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _init() async {
    final facility = ref.read(sessionControllerProvider).facility;
    _facility = facility;
    _facilityId = facility?.id;
    await _load();
    _offerSetupPopup();
  }

  /// A brand-new club (no plan, no program, no members…) is nudged to get started. Waits for the first screen to be drawn, and for the
  /// welcome tour to play first when it is due.
  Future<void> _offerSetupPopup() async {
    final id = _facilityId;
    if (id == null || !mounted) return;
    final coachLogin = ref.read(sessionControllerProvider).coachLogin;
    final tour = await ref.read(tourRepositoryProvider).getState();
    if (!mounted) return;
    await maybeShowSetupPopup(context, client: ref.read(supabaseClientProvider), facilityId: id, coachLogin: coachLogin, tour: tour);
  }

  Future<void> _load() async {
    if (_facility == null) {
      setState(() {
        _isLoading = false;
        _loadError = 'Unable to load your facility.';
      });
      return;
    }
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    // The recent-activity and "Needs you" lists do not depend on the summary, so they load at the same time instead of after it.
    final extras = _loadExtras();
    try {
      final summary = await ref.read(dashboardRepositoryProvider).getDashboardSummary(
        _facility!,
        facilitySportId: _selectedSportId,
        preset: _preset,
        revenueMonthOffset: _revenueMonthOffset,
      );
      setState(() {
        _summary = summary;
        _isLoading = false;
      });
      await extras;
    } on AppException catch (e) {
      setState(() {
        _isLoading = false;
        _loadError = e.message;
      });
    } catch (e, stack) {
      // Never leave the dashboard stuck on its skeleton forever — a parse
      // failure (e.g. a row shaped differently than expected) isn't an
      // AppException and must still resolve the loading state.
      debugPrint('Dashboard load failed: $e\n$stack');
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = 'Unable to load your dashboard. Please try again.';
      });
    }
  }

  /// Loads just the Revenue Overview for the picked month and swaps it into the summary in place (no skeleton, no other call).
  Future<void> _reloadRevenueOverview() async {
    final facility = _facility;
    if (facility == null || _summary == null) return;
    final offset = _revenueMonthOffset;
    try {
      final overview = await ref.read(dashboardRepositoryProvider).getRevenueOverview(
            facility,
            facilitySportId: _selectedSportId,
            monthOffset: offset,
          );
      // Ignore an answer for a month that is no longer the one picked.
      if (!mounted || offset != _revenueMonthOffset || _summary == null) return;
      setState(() => _summary = _summary!.withRevenueOverview(overview));
    } catch (_) {
      // Keep showing what was there; picking the month again retries.
    }
  }

  /// The recent-activity and "Needs you" lists. Best-effort: the dashboard renders fine without them.
  Future<void> _loadExtras() async {
    try {
      final fin = ref.read(financeRepositoryProvider);
      // Today -> only what falls due today; any other period -> everything still owed.
      String? dueTo;
      if (_preset == DateRangePreset.today) {
        final n = DateTime.now();
        dueTo = '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
      }
      final extras = await Future.wait([
        fin.listLedger(ListLedgerInput(
          facilityId: _facilityId!,
          dateRange: const FinanceDateRange(
              preset: FinanceDateRangePreset.thisMonth),
          limit: 5,
        )),
        fin.listPendingPayments(ListPendingPaymentsInput(
          facilityId: _facilityId!,
          // Overdue first: the server orders by due date, oldest first. Today also stops at today.
          filters: PendingPaymentFilters(to: dueTo),
          limit: 500,
        )),
        fin.getPendingPaymentsSummary(_facilityId!, to: dueTo),
      ]);
      if (!mounted) return;
      setState(() {
        _recent = (extras[0] as LedgerPage).entries;
        final pp = extras[1] as PendingPaymentsPage;
        _needs = pp.obligations;
        _needsCount = pp.totalCount;
        _outstandingInr =
            ((extras[2] as PendingPaymentsSummary).outstandingMinor / 100)
                .round();
      });
    } catch (_) {}
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good Morning';
    if (hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  static String _dashDate(DateTime d) {
    const wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return '${wd[d.weekday - 1]}, ${d.day} ${_monthNamesShort[d.month - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider);
    final user = session.user;

    return TabPopScope(
      tab: AppTab.today,
      child: Scaffold(
      backgroundColor: context.tokens.surface0,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        automaticallyImplyLeading: false,
        titleSpacing: AppSpacing.lg,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            BrandLogo(height: 26),
          ],
        ),
        actions: [
          Consumer(builder: (context, ref, _) {
            final unread = ref.watch(unreadNotificationsProvider).value ?? 0;
            return TourTarget(id: 'home.bell', child: IconButton(
              tooltip: 'Notifications',
              onPressed: () async {
                await context.push(AppRoutes.notifications);
                ref.invalidate(unreadNotificationsProvider);
              },
              icon: Badge(
                isLabelVisible: unread > 0,
                label: Text(unread > 99 ? '99+' : '$unread'),
                child: Icon(Icons.notifications_none_rounded, color: context.tokens.textSecondary),
              ),
            ));
          }),
          Padding(
            padding: const EdgeInsets.only(left: AppSpacing.xs, right: AppSpacing.lg),
            child: InkWell(
              onTap: () => context.push(AppRoutes.profile),
              customBorder: const CircleBorder(),
              child: AppAvatar(
                name: user?.fullName ?? '?',
                imageUrl: session.facility?.logoUrl,
                size: AppAvatarSize.medium,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SmoothSwitcher(child: _isLoading
            ? const _DashboardSkeleton()
            : _loadError != null
            ? ErrorView(message: _loadError!, onRetry: _load)
            : RefreshIndicator(
                onRefresh: _load,
                child: ResponsivePage(
                  child: _DashboardBody(
                    session: session,
                    summary: _summary!,
                    greeting: _greeting(),
                    firstName: user?.fullName.split(' ').first,
                    dateLabel: _dashDate(DateTime.now()),
                    recent: _recent,
                    needs: _needs,
                    needsCount: _needsCount,
                    outstandingInr: _outstandingInr,
                    facilityId:
                        ref.watch(sessionControllerProvider).facility?.id,
                    selectedSportId: _selectedSportId,
                    preset: _preset,
                    onOpenFilter: _openCommonFilter,
                    revenueMonthOffset: _revenueMonthOffset,
                    onPickRevenueMonth: () async {
                      final picked = await _showRevenueMonthPicker(context, _revenueMonthOffset);
                      if (picked != null && picked != _revenueMonthOffset) {
                        setState(() => _revenueMonthOffset = picked);
                        // Only the Revenue Overview is fetched again; the rest of the page stays as it is.
                        _reloadRevenueOverview();
                      }
                    },
                    onReturn: _load,
                  ),
                ),
              )),
      ),
      bottomNavigationBar: const AppBottomNav(current: AppTab.today),
      ),
    );
  }

  /// One sheet for both filters — sport and period together.
  Future<void> _openCommonFilter() async {
    final tokens = context.tokens;
    var sport = _selectedSportId;
    var preset = _preset;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: tokens.surface0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheet) {
          Widget label(String t) => Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Text(t,
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: tokens.textSecondary)),
              );
          Widget pill(String text, bool selected, VoidCallback onTap) =>
              GestureDetector(
                onTap: onTap,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md, vertical: 9),
                  decoration: BoxDecoration(
                    color: selected ? tokens.primary : tokens.surface2,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: selected ? tokens.primary : tokens.borderColor,
                        width: selected ? 1.5 : 1),
                  ),
                  child: Text(text,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          color: selected
                              ? tokens.onAccent(tokens.primary)
                              : tokens.textPrimary)),
                ),
              );

          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('Filter',
                            style: TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w800)),
                      ),
                      if (sport != null || preset != DateRangePreset.today)
                        TextButton(
                          onPressed: () => setSheet(() {
                            sport = null;
                            preset = DateRangePreset.today;
                          }),
                          child: const Text('Reset'),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  label('SPORT'),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      pill('All Sports', sport == null,
                          () => setSheet(() => sport = null)),
                      for (final s in _summary!.sports)
                        pill(s.sportName, sport == s.facilitySportId,
                            () => setSheet(() => sport = s.facilitySportId)),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  label('PERIOD'),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      for (final e in _presetLabels.entries)
                        pill(e.value, preset == e.key,
                            () => setSheet(() => preset = e.key)),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  FilledButton(
                    onPressed: () {
                      Navigator.pop(sheetCtx);
                      if (sport != _selectedSportId || preset != _preset) {
                        setState(() {
                          _selectedSportId = sport;
                          _preset = preset;
                        });
                        _load();
                      }
                    },
                    style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48)),
                    child: const Text('Apply'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Same "Filter by period" sheet design as the Finance/Payment screen's
  /// filter — quick options with a check, a horizontal month strip, and a
  /// "Show results" button that applies the staged pick — adapted for a
  /// single month instead of a date range.
  Future<int?> _showRevenueMonthPicker(BuildContext context, int current) {
    var staged = current;
    return showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final tokens = sheetContext.tokens;
          Widget optionTile(String label, int offset) {
            final selected = staged == offset;
            return ListTile(
              dense: true,
              title: Text(label,
                  style: TextStyle(
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w500)),
              trailing: selected
                  ? Icon(Icons.check_circle_rounded, color: tokens.primary)
                  : null,
              onTap: () => setSheetState(() => staged = offset),
            );
          }

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg, AppSpacing.xs, AppSpacing.lg, AppSpacing.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Filter by Period',
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: tokens.textPrimary)),
                  const SizedBox(height: AppSpacing.xs),
                  optionTile('This month', 0),
                  optionTile('Last month', 1),
                  const SizedBox(height: AppSpacing.md),
                  Text('Or Pick a Month',
                      style: TextStyle(fontSize: 12, color: tokens.textSecondary)),
                  const SizedBox(height: AppSpacing.sm),
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: 12,
                      separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
                      itemBuilder: (_, offset) {
                        final selected = staged == offset;
                        return GestureDetector(
                          onTap: () => setSheetState(() => staged = offset),
                          child: Container(
                            padding:
                                const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: selected ? tokens.primary : tokens.surface2,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                  color:
                                      selected ? tokens.primary : tokens.borderColor),
                            ),
                            child: Text(revenueMonthLabel(offset),
                                style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: selected
                                        ? tokens.onPrimary
                                        : tokens.textPrimary)),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(sheetContext, staged),
                      child: const Text('Show Results'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

const _monthNamesShort = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String revenueMonthLabel(int offset) {
  if (offset == 0) return 'This Month';
  if (offset == 1) return 'Last Month';
  final now = DateTime.now();
  final d = DateTime(now.year, now.month - offset, 1);
  return '${_monthNamesShort[d.month - 1]} ${d.year}';
}

/// The redesigned Owner Home — a live snapshot at the top, then what needs
/// action, then the deeper reports. Every panel is backed by real data
/// (dashboard summary, finance ledger, pending obligations, today's schedule).
class _DashboardBody extends StatelessWidget {
  const _DashboardBody({
    required this.session,
    required this.summary,
    required this.greeting,
    required this.firstName,
    required this.dateLabel,
    required this.recent,
    required this.needs,
    required this.needsCount,
    required this.outstandingInr,
    required this.facilityId,
    required this.selectedSportId,
    required this.preset,
    required this.onOpenFilter,
    required this.revenueMonthOffset,
    required this.onPickRevenueMonth,
    required this.onReturn,
  });

  /// What the signed-in person's role may open — every card below shows only when its page is viewable.
  final SessionState session;
  final DashboardSummary summary;
  final String greeting;
  final String? firstName;
  final String dateLabel;
  final List<LedgerEntry> recent;
  final List<PaymentObligation> needs;
  final int needsCount;

  /// Authoritative "owed right now", or null while the finance RPC is still
  /// in flight / failed — the summary's own figure is the fallback.
  final int? outstandingInr;
  final String? facilityId;
  final String? selectedSportId;
  final DateRangePreset preset;
  final VoidCallback onOpenFilter;
  final int revenueMonthOffset;
  final VoidCallback onPickRevenueMonth;
  final Future<void> Function() onReturn;

  bool get _isToday => preset == DateRangePreset.today;

  /// Pending money is listed from the dues query (needs); the old payment-row item would double-count it.
  List<AttentionItem> _attention(DashboardSummary s) =>
      s.attentionItems.where((a) => a.id != 'payments-pending').toList();

  String get _scopeLabel {
    final sport = selectedSportId == null
        ? 'All sports'
        : summary.sports
                .where((s) => s.facilitySportId == selectedSportId)
                .map((s) => s.sportName)
                .firstOrNull ??
            'All sports';
    return '$sport  ·  ${_presetLabels[preset]}';
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final nowMin = now.hour * 60 + now.minute;

    // ── derive "on court now" + free courts from today's schedule ──
    final tl = summary.scheduleTimeline;
    // Group courts by sport in first-seen order (Badminton, then Pickleball,
    // then the rest) so the live strip matches the Courts page grouping.
    final courtsBySport = <String, List<ScheduleCourtRow>>{};
    for (final c in tl.courts) {
      (courtsBySport[c.sportName] ??= []).add(c);
    }
    final orderedCourts = [for (final g in courtsBySport.values) ...g];
    final liveBlocks = <(_ScheduleCourtRef, ScheduleBlock)>[];
    for (final c in tl.courts) {
      for (final b in c.blocks) {
        if (b.startMinute <= nowMin && nowMin < b.endMinute) {
          liveBlocks.add((_ScheduleCourtRef(c.courtId, c.courtName, c.sportName), b));
        }
      }
    }
    final tokens = context.tokens;
    bool can(String page) => session.canViewPage(page);
    final canMoney = [accessPageFinanceOverview, accessPageFinancePayments, accessPageReportRevenue, accessPageReportOverview].any(can);
    final canRevenueCharts = [accessPageFinanceOverview, accessPageReportRevenue, accessPageReportOverview].any(can);
    final canNeeds = [accessPageFinancePayments, accessPageMembershipDashboard, accessPageCalendar].any(can);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── facility + date  ·····  filter chip (corner) ──────────
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(summary.facilityName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: tokens.textSecondary)),
                  const SizedBox(height: 1),
                  Text(dateLabel,
                      style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          height: 1.15)),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            GestureDetector(
              onTap: onOpenFilter,
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md, vertical: 7),
                decoration: BoxDecoration(
                  color: tokens.surface1,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: tokens.borderColor),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.tune_rounded, size: 13, color: tokens.primary),
                    const SizedBox(width: 5),
                    Text(_scopeLabel,
                        style: const TextStyle(
                            fontSize: 11, fontWeight: FontWeight.w700)),
                    const SizedBox(width: 1),
                    Icon(Icons.expand_more_rounded,
                        size: 14, color: tokens.textSecondary),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),

        // ── LIVE NOW ──────────────────────────────────────────────
        if (can(accessPageCalendar)) ...[
          _LiveNowCard(
            isToday: _isToday,
            courts: orderedCourts,
          ),
          const SizedBox(height: AppSpacing.md),
        ],

        // ── quick top actions ─────────────────────────────────────
        _TopActionsRow(onReturn: onReturn, session: session),

        // ── money row ─────────────────────────────────────────────
        if (canMoney) ...[
          const SizedBox(height: AppSpacing.md),
          _MoneyRow(
            collectedInr: summary.kpis.revenueInr.value.round(),
            collectedChange: summary.kpis.revenueInr.changePercent,
            periodLabel: _presetLabels[preset]!,
            toCollectInr: outstandingInr ?? summary.payments.pendingInr,
            guestHoursToday: summary.guestHoursToday,
            weekPoints: summary.weekCollected.isNotEmpty ? summary.weekCollected : summary.revenueOverview.points,
            onReturn: onReturn,
          ),
        ],

        if (summary.memberships.expiringSoon > 0 && can(accessPageMembershipDashboard)) ...[
          const SizedBox(height: AppSpacing.md),
          _ExpiringMembershipCard(count: summary.memberships.expiringSoon),
        ],

        // ── NEEDS YOU ─────────────────────────────────────────────
        if (canNeeds && (needs.isNotEmpty || _attention(summary).isNotEmpty)) ...[
          const SizedBox(height: AppSpacing.xl),
          _NeedsYouSection(
              obligations: needs,
              count: needsCount,
              attention: _attention(summary),
              onReturn: onReturn),
        ],

        // ── ON COURT NOW ──────────────────────────────────────────
        if (_isToday && liveBlocks.isNotEmpty && can(accessPageCalendar)) ...[
          const SizedBox(height: AppSpacing.xl),
          _OnCourtNowSection(liveBlocks: liveBlocks, nowMin: nowMin),
        ],

        // ── PROMO BANNER ──────────────────────────────────────────
        const SizedBox(height: AppSpacing.xl),
        const _MoreThanBookingsCard(),

        // ── RECENT ACTIVITY ───────────────────────────────────────
        if (recent.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xl),
          _RecentActivitySection(entries: recent),
        ],

        // ── THIS WEEK ─────────────────────────────────────────────
        if (canRevenueCharts) ...[
          const SizedBox(height: AppSpacing.xl),
          _DashSection(
            title: 'This Week',
            child: _WeekBarsCard(points: summary.weekCollected.isNotEmpty ? summary.weekCollected : summary.revenueOverview.points),
          ),

          // ── REVENUE ───────────────────────────────────────────────
          const SizedBox(height: AppSpacing.xl),
          _DashSection(
            title: 'Revenue Overview',
            trailing: _SelectorChip(
                label: revenueMonthLabel(revenueMonthOffset),
                onSelect: onPickRevenueMonth,
                dense: true),
            child: _RevenueOverviewCard(overview: summary.revenueOverview),
          ),
        ],

        // ── SHARE LINK ────────────────────────────────────────────
        if (can(accessPageGuestBookings)) ...[
          const SizedBox(height: AppSpacing.xl),
          _ShareLinkCard(facilityId: facilityId),
        ],

        // ── QUICK ACTIONS ──────────────────────────────────────────
        // Hidden for now per request — the widget is kept intact below so
        // it's a one-line change to bring back if it's needed again.
        // const SizedBox(height: AppSpacing.xl),
        // _DashSection(
        //   title: 'Quick Actions',
        //   child: const _QuickActionGrid(),
        // ),
        const SizedBox(height: AppSpacing.xxl),
      ],
    );
  }

}

class _ScheduleCourtRef {
  const _ScheduleCourtRef(this.id, this.name, this.sport);
  final String id;
  final String name;
  final String sport;
}

String _time12(int minuteOfDay) {
  final h = (minuteOfDay ~/ 60) % 24;
  final m = minuteOfDay % 60;
  final h12 = h % 12 == 0 ? 12 : h % 12;
  final mm = m.toString().padLeft(2, '0');
  return '$h12:$mm ${h < 12 ? 'AM' : 'PM'}';
}

/// A short court code from the sport + court number, e.g. Badminton Court 1
/// → "BC1", Cricket Turf 2 → "CC2". Falls back to initials when there's no
/// number to key off.
String _courtCode(String sport, String court) {
  final sp = sport.trim().isEmpty ? 'C' : sport.trim()[0].toUpperCase();
  final num = RegExp(r'(\d+)').firstMatch(court)?.group(1);
  if (num != null) return '${sp}C$num';
  final rest =
      court.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
  return rest.isEmpty ? '${sp}C' : '$sp${rest.substring(0, rest.length.clamp(0, 2))}';
}

Color _blockTypeColor(BuildContext context, ScheduleBlockType t) {
  final tokens = context.tokens;
  switch (t) {
    case ScheduleBlockType.member:
      return tokens.primary;
    case ScheduleBlockType.guest:
      return tokens.electricBlue;
    case ScheduleBlockType.session:
      return tokens.violet;
    case ScheduleBlockType.coaching:
      return tokens.warning;
  }
}

// ───────────────────────────────────────────────────── LIVE NOW ──

/// The dashboard's hero card — a photo-backed "what's happening right now"
/// summary. Self-ticking (its own clock + free-court cycle timers) so it
/// stays accurate for as long as the dashboard stays open on screen, rather
/// than freezing at whatever time the page happened to load.
class _LiveNowCard extends StatefulWidget {
  const _LiveNowCard({required this.isToday, required this.courts});

  final bool isToday;
  final List<ScheduleCourtRow> courts;

  @override
  State<_LiveNowCard> createState() => _LiveNowCardState();
}

class _LiveNowCardState extends State<_LiveNowCard> {
  DateTime _now = DateTime.now();
  Timer? _clockTimer;
  Timer? _cycleTimer;
  int _cycleIndex = 0;

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    // Fades to the next free/soon-free court every few seconds, so a
    // multi-court facility isn't stuck only ever showing the first one.
    _cycleTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted) setState(() => _cycleIndex++);
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _cycleTimer?.cancel();
    super.dispose();
  }

  static String _headline(int busy, int total) {
    if (total == 0) return 'No venue\nset up yet';
    if (busy == 0) return 'All venue\nready for action';
    if (busy == total) return 'All venue\nin play right now';
    return '$busy of $total venue\nin play right now';
  }

  /// One court's live status as a message + colour: green when it's free,
  /// orange once its current booking is within 10 minutes of ending, red
  /// while it's occupied with longer to go.
  static ({String message, Color dotColor}) _courtStatusEntry(
    AppColorTokens tokens,
    ScheduleCourtRow c,
    int nowMin,
    bool busy,
    int? endMinute,
  ) {
    if (!busy || endMinute == null) {
      return (
        message: '${c.sportName} · ${c.courtName} is free now',
        dotColor: tokens.primary,
      );
    }
    final remaining = endMinute - nowMin;
    if (remaining <= 10) {
      return (
        message: '${c.sportName} · ${c.courtName} wraps up in $remaining min',
        dotColor: tokens.warning,
      );
    }
    return (
      message:
          '${c.sportName} · ${c.courtName} in play · ends ${_time12(endMinute)}',
      dotColor: tokens.destructive,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final nowMin = _now.hour * 60 + _now.minute;

    final busyIds = <String>{};
    final endingBy = <String, int>{}; // courtId → its live block's end minute
    for (final c in widget.courts) {
      for (final b in c.blocks) {
        if (b.startMinute <= nowMin && nowMin < b.endMinute) {
          busyIds.add(c.courtId);
          endingBy[c.courtId] = b.endMinute;
        }
      }
    }
    // The headline counts SPORTS: a sport is "in play" when any of its courts has a booking right now.
    final sportOf = {for (final c in widget.courts) c.courtId: c.sportName};
    final totalSports = sportOf.values.toSet().length;
    final busy = busyIds.map((id) => sportOf[id]).toSet().length;
    final free = totalSports - busy;

    // One status entry per court — free (green), wrapping up within 10
    // minutes (orange), or occupied with time to go (red) — cycled one at a
    // time so every court gets its turn instead of only ever showing one.
    final entries = <({String message, Color dotColor})>[
      for (final c in widget.courts)
        _courtStatusEntry(
            tokens, c, nowMin, busyIds.contains(c.courtId), endingBy[c.courtId]),
    ];
    final entry = entries.isEmpty ? null : entries[_cycleIndex % entries.length];

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => context.push(AppRoutes.bookings),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: SizedBox(
            height: 208,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset('assets/images/live_court_hero.png',
                    fit: BoxFit.cover),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        Colors.black.withValues(alpha: 0.45),
                        Colors.black.withValues(alpha: 0.05),
                      ],
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.0),
                        Colors.black.withValues(alpha: 0.5),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (widget.isToday)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                      width: 6,
                                      height: 6,
                                      decoration: BoxDecoration(
                                          color: tokens.primary,
                                          shape: BoxShape.circle)),
                                  const SizedBox(width: 5),
                                  const Text('Live Now',
                                      style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white)),
                                ],
                              ),
                            )
                          else
                            Text('Snapshot',
                                style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white.withValues(alpha: 0.7))),
                          const Spacer(),
                          Text(_time12(nowMin),
                              style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.white.withValues(alpha: 0.7))),
                        ],
                      ),
                      const Spacer(),
                      Text(
                        _headline(busy, totalSports),
                        style: const TextStyle(
                            fontSize: 23,
                            fontWeight: FontWeight.w800,
                            height: 1.18,
                            color: Colors.white),
                      ),
                      const SizedBox(height: 6),
                      Text('$busy busy · $free available',
                          style: TextStyle(
                              fontSize: 13,
                              color: Colors.white.withValues(alpha: 0.75))),
                      const Spacer(),
                      Row(
                        children: [
                          if (entry != null) ...[
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: entry.dotColor,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: entry.dotColor.withValues(alpha: 0.6),
                                    blurRadius: 6,
                                    spreadRadius: 0.5,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: entry == null
                                ? const SizedBox.shrink()
                                : ClipRect(
                                    child: AnimatedSwitcher(
                                      duration: const Duration(milliseconds: 420),
                                      switchInCurve: Curves.easeOut,
                                      switchOutCurve: Curves.easeIn,
                                      // Default layoutBuilder centers children in
                                      // a Stack sized to the Expanded's full
                                      // width — that's the gap between the dot
                                      // and the text. Left-align instead.
                                      layoutBuilder: (currentChild, previousChildren) =>
                                          Stack(
                                        alignment: Alignment.centerLeft,
                                        children: [
                                          ...previousChildren,
                                          ?currentChild,
                                        ],
                                      ),
                                      transitionBuilder: (child, anim) {
                                        final entering =
                                            child.key == ValueKey(entry.message);
                                        final offset = Tween<Offset>(
                                          begin: entering
                                              ? const Offset(0, 0.7)
                                              : const Offset(0, -0.7),
                                          end: Offset.zero,
                                        ).animate(anim);
                                        return ClipRect(
                                          child: SlideTransition(
                                            position: offset,
                                            child: FadeTransition(
                                                opacity: anim, child: child),
                                          ),
                                        );
                                      },
                                      child: Text(
                                        entry.message,
                                        key: ValueKey(entry.message),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            fontSize: 12.5,
                                            color: Colors.white
                                                .withValues(alpha: 0.85)),
                                      ),
                                    ),
                                  ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                                color: tokens.primary, shape: BoxShape.circle),
                            child: Icon(Icons.arrow_forward_rounded,
                                size: 18, color: tokens.onAccent(tokens.primary)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────── TOP ACTIONS ──

class _TopActionsRow extends StatelessWidget {
  const _TopActionsRow({required this.onReturn, required this.session});

  final Future<void> Function() onReturn;
  final SessionState session;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    final actions = <(IconData, String, VoidCallback)>[
      if (session.canEditPage(accessPageGuestBookings))
      (
        Icons.add_rounded,
        'Book',
        // Straight into the Guest Booking wizard — the same page Create Booking opens on Guest Bookings.
        () async {
          await Navigator.of(context).push<bool>(AppPageRoute(builder: (_) => const GuestBookingScreen()));
          onReturn();
        }
      ),
      if (session.canViewPage(accessPageFinancePayments))
      (
        Icons.account_balance_wallet_outlined,
        'Collect',
        () async {
          await context.push(AppRoutes.financePendingPayments);
          onReturn();
        }
      ),
      if (session.canEditPage(accessPageMaintenance))
      (
        Icons.build_outlined,
        'Maintenance',
        () async {
          await context.push(AppRoutes.maintenanceTicketNew);
          onReturn();
        }
      ),
      if (session.canViewPage(accessPageFinanceOverview))
      (
        Icons.account_balance_outlined,
        'Finance',
        () async {
          await context.push(AppRoutes.finance);
          onReturn();
        }
      ),
    ];
    if (actions.isEmpty) return const SizedBox.shrink();
    return Row(
      children: [
        for (var i = 0; i < actions.length; i++) ...[
          if (i > 0) const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Material(
              color: tokens.surface1,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: actions[i].$3,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    border: Border.all(color: tokens.borderColor),
                  ),
                  child: Column(
                    children: [
                      Icon(actions[i].$1, size: 19, color: tokens.primary),
                      const SizedBox(height: 5),
                      Text(actions[i].$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 10.5, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// ────────────────────────────────────────────────── PROMO BANNER ──

/// Photo-backed promo banner — the same dark-court photography treatment as
/// the "Live Now" hero card, with a gradient overlay so the text (already
/// sitting over the image's own dark left side) stays legible in either
/// theme.
class _MoreThanBookingsCard extends StatelessWidget {
  const _MoreThanBookingsCard();

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: SizedBox(
        height: 160,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset('assets/images/more_than_bookings.png', fit: BoxFit.cover),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    Colors.black.withValues(alpha: 0.55),
                    Colors.black.withValues(alpha: 0.10),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('More Than\nJust Bookings',
                            style: TextStyle(
                                fontSize: 20,
                                height: 1.15,
                                fontWeight: FontWeight.w800,
                                color: Colors.white)),
                        const SizedBox(height: 6),
                        Text('Build a thriving sports community with GameAll.',
                            style: TextStyle(
                                fontSize: 12.5,
                                height: 1.3,
                                color: Colors.white.withValues(alpha: 0.85))),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.arrow_forward_rounded, size: 20, color: Colors.white),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────── MONEY ROW ──

class _MoneyRow extends StatelessWidget {
  const _MoneyRow({
    required this.collectedInr,
    required this.collectedChange,
    required this.periodLabel,
    required this.toCollectInr,
    required this.guestHoursToday,
    required this.weekPoints,
    required this.onReturn,
  });

  final int collectedInr;
  final double? collectedChange;
  final String periodLabel;
  final int toCollectInr;
  final double guestHoursToday;
  final List<RevenueTrendPoint> weekPoints;
  final Future<void> Function() onReturn;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    // The current calendar week, Sunday first through Saturday: seven bars, one per day (days still to come are empty).
    final last7 = weekPoints.length == 7 ? weekPoints : _trailingWeek(weekPoints);
    final todayKey = _dayKeyOf(DateTime.now());
    final maxV = last7.isEmpty
        ? 1
        : last7.map((p) => p.amountInr).reduce(math.max).clamp(1, 1 << 30);
    final up = (collectedChange ?? 0) >= 0;
    final changeColor = up ? tokens.success : tokens.destructive;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 3,
            child: Material(
              color: tokens.surface1,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => context.push(AppRoutes.finance),
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    border: Border.all(color: tokens.borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text('Collected · $periodLabel',
                                style: TextStyle(
                                    fontSize: 11, color: tokens.textSecondary)),
                          ),
                          Icon(Icons.show_chart_rounded,
                              size: 20, color: tokens.primary),
                        ],
                      ),
                      const SizedBox(height: 3),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(Formatters.currencyInr(collectedInr),
                            style: const TextStyle(
                                fontSize: 24, fontWeight: FontWeight.w800)),
                      ),
                      if (collectedChange != null &&
                          collectedChange!.abs() >= 0.05) ...[
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(
                                up
                                    ? Icons.arrow_upward_rounded
                                    : Icons.arrow_downward_rounded,
                                size: 11,
                                color: changeColor),
                            Text(
                                '${collectedChange!.abs().toStringAsFixed(0)}% vs last',
                                style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: changeColor)),
                          ],
                        ),
                      ],
                      const SizedBox(height: AppSpacing.sm),
                      SizedBox(
                        height: 46,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (var i = 0; i < last7.length; i++) ...[
                              if (i > 0) const SizedBox(width: 4),
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    Builder(builder: (context) {
                                  final isToday = last7[i].date == todayKey;
                                  final v = last7[i].amountInr;
                                  // Value drives BOTH height and colour, so a
                                  // quiet day is legible as a quiet day even
                                  // when every bar is squashed to the floor.
                                  final f =
                                      (v / maxV).clamp(0.0, 1.0).toDouble();
                                  // Opaque ends — blended onto the card, not
                                  // alpha'd over it, so bars read as a solid
                                  // dark green rather than a wash.
                                  final low = Color.alphaBlend(
                                      tokens.primary.withValues(alpha: 0.30),
                                      tokens.surface1);
                                  // A zero day is never highlighted, today
                                  // included — a bright, tall bar on ₹0 reads
                                  // as "best day of the week" and is a lie.
                                  final lit = isToday && v > 0;
                                  return Container(
                                    height: v > 0 ? (f * 34).clamp(6, 34).toDouble() : 3,
                                    decoration: BoxDecoration(
                                      color: lit
                                          ? tokens.primary
                                          : Color.lerp(low, tokens.primary, f),
                                      borderRadius: BorderRadius.circular(3),
                                      boxShadow: lit
                                          ? [
                                              BoxShadow(
                                                color: tokens.primary
                                                    .withValues(alpha: 0.45),
                                                blurRadius: 8,
                                                spreadRadius: -2,
                                              ),
                                            ]
                                          : null,
                                    ),
                                  );
                                    }),
                                    const SizedBox(height: 2),
                                    Text(
                                      _weekdayLetter(last7[i].date),
                                      style: TextStyle(
                                          fontSize: 9,
                                          fontWeight: last7[i].date == todayKey ? FontWeight.w800 : FontWeight.w500,
                                          color: last7[i].date == todayKey ? tokens.primary : tokens.textSecondary),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            flex: 2,
            child: Column(
              children: [
                Expanded(
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () async {
                        await context.push(AppRoutes.financePendingPayments);
                        onReturn();
                      },
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                          color: tokens.accentSolid(tokens.warning),
                        ),
                        child: Stack(
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                      Formatters.currencyInr(toCollectInr),
                                      style: TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w800,
                                          color: tokens.onAccent(tokens.warning))),
                                ),
                                Text('to collect',
                                    style: TextStyle(
                                        fontSize: 10.5,
                                        color: tokens.onAccent(tokens.warning)
                                            .withValues(alpha: 0.75))),
                              ],
                            ),
                            Positioned(
                              top: 0,
                              right: 0,
                              child: Icon(Icons.account_balance_wallet_rounded,
                                  size: 32, color: tokens.onAccent(tokens.warning)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Expanded(
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      // Opens Guest Bookings with the date filter already set to today.
                      onTap: () async {
                        await context.push(AppRoutes.guestBookings, extra: 'today');
                        onReturn();
                      },
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: BoxDecoration(
                          color: tokens.surface1,
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                          border: Border.all(color: tokens.borderColor),
                        ),
                        child: Stack(
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(DashboardCalculator.formatHours(guestHoursToday),
                                      style: const TextStyle(
                                          fontSize: 17, fontWeight: FontWeight.w800)),
                                ),
                                Text('Guest Bookings · Today',
                                    maxLines: 2,
                                    style: TextStyle(
                                        fontSize: 10.5,
                                        color: tokens.textSecondary)),
                              ],
                            ),
                            Positioned(
                              top: 0,
                              right: 0,
                              child: Icon(Icons.calendar_month_rounded,
                                  size: 32, color: tokens.textPrimary),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────── NEEDS YOU ──

class _NeedsYouSection extends StatelessWidget {
  const _NeedsYouSection({
    required this.obligations,
    required this.count,
    required this.attention,
    required this.onReturn,
  });

  final List<PaymentObligation> obligations;
  final int count;
  final List<AttentionItem> attention;
  final Future<void> Function() onReturn;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final n = count > 0 ? count : (obligations.length + attention.length);
    // Overdue leads (the server already orders oldest due date first); the summary adds it all up.
    final overdue = obligations.where((o) => o.status == ObligationStatus.overdue).toList();
    final totalOwed = obligations.fold<int>(0, (sum, o) => sum + o.outstandingMinor);
    final totalOverdue = overdue.fold<int>(0, (sum, o) => sum + o.outstandingMinor);
    return _DashSection(
      title: 'Need your Attention',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$n item${n == 1 ? '' : 's'}',
              style: TextStyle(fontSize: 12, color: tokens.textSecondary)),
          const SizedBox(width: AppSpacing.sm),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () async {
              await context.push(AppRoutes.financePendingPayments);
              onReturn();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Text('View All',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: tokens.primary)),
            ),
          ),
        ],
      ),
      child: Column(
        children: [
          if (obligations.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text.rich(
                  TextSpan(
                    style: TextStyle(fontSize: 12.5, color: tokens.textSecondary),
                    children: [
                      TextSpan(
                          text: Formatters.currencyInr((totalOwed / 100).round()),
                          style: TextStyle(fontWeight: FontWeight.w800, color: tokens.textPrimary)),
                      TextSpan(text: ' pending across ${obligations.length} payment${obligations.length == 1 ? '' : 's'}'),
                      if (overdue.isNotEmpty) ...[
                        const TextSpan(text: ' · '),
                        TextSpan(
                            text: '${Formatters.currencyInr((totalOverdue / 100).round())} overdue',
                            style: TextStyle(fontWeight: FontWeight.w800, color: tokens.destructive)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          // Only the five that have waited longest are listed here (the server orders by due date, oldest first); the totals above
          // still cover every pending payment, and View All opens the full list.
          for (final o in obligations.take(5))
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: _needRow(
                context,
                icon: o.status == ObligationStatus.overdue ? Icons.warning_amber_rounded : Icons.schedule_rounded,
                tone: o.status == ObligationStatus.overdue ? tokens.destructive : tokens.warning,
                title: o.status == ObligationStatus.overdue
                    ? '${o.customerName} · overdue since ${_dueLabel(o.dueOn)}'
                    : '${o.customerName} · due ${_dueLabel(o.dueOn)}',
                subtitle: o.description,
                trailing: Formatters.currencyInr((o.outstandingMinor / 100).round()),
                trailingTone: o.status == ObligationStatus.overdue ? tokens.destructive : tokens.warning,
                onTap: () async {
                  await context.push(AppRoutes.financePendingPayments);
                  onReturn();
                },
              ),
            ),
          for (final a in attention.take(3))
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: _needRow(
                context,
                icon: Icons.error_outline_rounded,
                tone: tokens.violet,
                title: a.message,
                subtitle: null,
                trailing: null,
                trailingTone: null,
                onTap: () => context.push(AppRoutes.memberships),
              ),
            ),
        ],
      ),
    );
  }

  static String _dueLabel(String yyyyMmDd) {
    final d = DateTime.tryParse(yyyyMmDd);
    return d == null ? yyyyMmDd : Formatters.dateShort(d);
  }

  Widget _needRow(
    BuildContext context, {
    required IconData icon,
    required Color tone,
    required String title,
    required String? subtitle,
    required String? trailing,
    required Color? trailingTone,
    required VoidCallback onTap,
  }) {
    final tokens = context.tokens;
    return Material(
      color: tokens.surface1,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: tokens.borderColor),
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: tone.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(icon, size: 17, color: tone),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w800)),
                    if (subtitle != null) ...[
                      const SizedBox(height: 1),
                      Text(subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 11, color: tokens.textSecondary)),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: AppSpacing.sm),
                Text(trailing,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: trailingTone ?? tokens.textPrimary)),
              ] else
                Icon(Icons.chevron_right_rounded,
                    size: 18, color: tokens.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

/// When a recent activity happened, in the device's own time: "6:31 PM" today, "21 Oct, 6:31 PM" on another day.
/// (The timestamp arrives in UTC — showing its raw hour is what made a 6:31 PM payment read 13:01.)
String _activityTime(DateTime at) {
  final t = at.toLocal();
  final now = DateTime.now();
  final clock = Formatters.time12h('${t.hour}:${t.minute}');
  if (t.year == now.year && t.month == now.month && t.day == now.day) return clock;
  return '${t.day} ${_monthNamesShort[t.month - 1]}, $clock';
}

// ──────────────────────────────────────────────── ON COURT NOW ──

class _OnCourtNowSection extends StatelessWidget {
  const _OnCourtNowSection(
      {required this.liveBlocks, required this.nowMin});

  final List<(_ScheduleCourtRef, ScheduleBlock)> liveBlocks;
  final int nowMin;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return _DashSection(
      title: 'On Court Now',
      trailing: GestureDetector(
        onTap: () => context.push(AppRoutes.bookings),
        child: Text('See Timeline',
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: tokens.primary)),
      ),
      child: Column(
        children: [
          for (final (c, b) in liveBlocks)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: tokens.surface1,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(color: tokens.borderColor),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 46,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_courtCode(c.sport, c.name),
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: _blockTypeColor(context, b.type))),
                          Text(c.sport,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 9,
                                  color: tokens.textSecondary)),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(b.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700)),
                          const SizedBox(height: 5),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: ((nowMin - b.startMinute) /
                                      math.max(1, b.endMinute - b.startMinute))
                                  .clamp(0.0, 1.0),
                              minHeight: 5,
                              backgroundColor: tokens.surface2,
                              valueColor: AlwaysStoppedAnimation(
                                  _blockTypeColor(context, b.type)),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Text('ends ${_time12(b.endMinute)}',
                        style: TextStyle(
                            fontSize: 11, color: tokens.textSecondary)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 'YYYY-MM-DD' — matches the key `buildRevenueTrend` writes.
/// "S M T W T F S" letter of a "YYYY-MM-DD" date (Sunday = S).
String _weekdayLetter(String yyyyMmDd) {
  final d = DateTime.tryParse(yyyyMmDd);
  if (d == null) return '';
  const letters = ['S', 'M', 'T', 'W', 'T', 'F', 'S']; // indexed by weekday % 7 (Sunday = 7 -> 0)
  return letters[d.weekday % 7];
}

String _dayKeyOf(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// The seven days ENDING TODAY out of a month-long trend series.
///
/// `buildRevenueTrend` zero-fills one point per calendar day across the
/// whole selected month, so the tail of that list is the end of the month
/// — days that have not happened yet. `sublist(length - 7)` therefore plots
/// seven future zeroes and hides everything actually collected, which is
/// why the chart read as flat while today showed real revenue. Anchor the
/// window on today instead, falling back to the end of the series when an
/// earlier month is selected and today is not in it.
List<RevenueTrendPoint> _trailingWeek(List<RevenueTrendPoint> points) {
  if (points.length <= 7) return points;
  final todayKey = _dayKeyOf(DateTime.now());
  var end = points.lastIndexWhere((p) => p.date.compareTo(todayKey) <= 0);
  if (end < 0) end = points.length - 1;
  return points.sublist((end - 6).clamp(0, points.length - 1), end + 1);
}

// ─────────────────────────────────────────────────── THIS WEEK ──

class _WeekBarsCard extends StatelessWidget {
  const _WeekBarsCard({required this.points});
  final List<RevenueTrendPoint> points;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    // This calendar week, Sunday first through Saturday: seven bars, one per day (days still to come are empty).
    final last7 = points.length == 7 ? points : _trailingWeek(points);
    if (last7.isEmpty) {
      return _card(
        context,
        SizedBox(
          height: 74,
          child: Center(
            child: Text('No revenue data for this week yet.',
                style: TextStyle(fontSize: 12.5, color: tokens.textSecondary)),
          ),
        ),
      );
    }
    final maxV =
        last7.map((p) => p.amountInr).reduce(math.max).clamp(1, 1 << 30);
    // The daily average only spans the days that have happened so far this week.
    final todayKey = _dayKeyOf(DateTime.now());
    final daysSoFar = last7.where((p) => p.date.compareTo(todayKey) <= 0).length;
    final avg = daysSoFar == 0
        ? 0
        : last7.where((p) => p.date.compareTo(todayKey) <= 0).map((p) => p.amountInr).reduce((a, b) => a + b) ~/ daysSoFar;
    const wd = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    // Match by date, not position — for a past month today isn't in range.
    final todayIdx =
        last7.indexWhere((p) => p.date == _dayKeyOf(DateTime.now()));

    final total = last7.map((p) => p.amountInr).reduce((a, b) => a + b);
    return _card(
      context,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.show_chart_rounded, size: 16, color: tokens.primary),
              const SizedBox(width: 6),
              Text(_RevenueOverviewCard._compactInr(total),
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: tokens.textPrimary)),
              const Spacer(),
              Text('avg ${_RevenueOverviewCard._compactInr(avg)}/day',
                  style: TextStyle(fontSize: 11, color: tokens.textSecondary)),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            // Bar (max 58) + gap (5) + weekday label — 74 clipped the label
            // by a few px once the app's actual font metrics were measured;
            // sized with headroom instead of shaving the bar/gap further.
            height: 84,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < last7.length; i++) ...[
                  if (i > 0) const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Builder(builder: (context) {
                          final v = last7[i].amountInr;
                          final f = (v / maxV).clamp(0.0, 1.0).toDouble();
                          // Same rule as the Collected sparkline: the bar's
                          // depth of green tracks the amount, so the week
                          // reads at a glance even before you parse heights.
                          final low = Color.alphaBlend(
                              tokens.primary.withValues(alpha: 0.30),
                              tokens.surface1);
                          final lit = i == todayIdx && v > 0;
                          return Container(
                            height: v > 0 ? (f * 58).clamp(6, 58).toDouble() : 3,
                            decoration: BoxDecoration(
                              color: lit
                                  ? tokens.primary
                                  : Color.lerp(low, tokens.primary, f),
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: lit
                                  ? [
                                      BoxShadow(
                                        color: tokens.primary
                                            .withValues(alpha: 0.45),
                                        blurRadius: 10,
                                        spreadRadius: -2,
                                      ),
                                    ]
                                  : null,
                            ),
                          );
                        }),
                        const SizedBox(height: 5),
                        Text(
                          wd[_weekdayOf(last7[i].date)],
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: i == todayIdx
                                ? FontWeight.w800
                                : FontWeight.w500,
                            color: i == todayIdx
                                ? tokens.primary
                                : tokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  static int _weekdayOf(String iso) {
    final p = iso.split('-');
    final d = DateTime(
        int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
    return d.weekday - 1; // 0..6, Mon..Sun
  }

  Widget _card(BuildContext context, Widget child) => Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: context.tokens.surface1,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: context.tokens.borderColor),
        ),
        child: child,
      );
}

// ─────────────────────────────────────────────── RECENT ACTIVITY ──

class _RecentActivitySection extends StatelessWidget {
  const _RecentActivitySection({required this.entries});
  final List<LedgerEntry> entries;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return _DashSection(
      title: 'Recent Activity',
      trailing: GestureDetector(
        onTap: () => context.push(AppRoutes.financeTransactions),
        child: Text('See All',
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: tokens.primary)),
      ),
      child: Column(
        children: [
          for (final e in entries.take(4))
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: tokens.surface1,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(color: tokens.borderColor),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: tokens.accentFill(_dot(context, e)),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Icon(
                          e.isIncome
                              ? Icons.arrow_downward_rounded
                              : Icons.arrow_upward_rounded,
                          size: 16,
                          color: _dot(context, e)),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(e.description,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(
                            _activityTime(e.occurredAt),
                            style: TextStyle(
                                fontSize: 11, color: tokens.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      '${e.isIncome ? '+' : '−'}${Formatters.currencyInr((e.amountMinor / 100).round())}',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: e.isIncome
                              ? tokens.success
                              : tokens.destructive),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Color _dot(BuildContext context, LedgerEntry e) {
    final tokens = context.tokens;
    if (!e.isIncome) return tokens.destructive;
    if (e.sourceType.contains('MEMBERSHIP')) return tokens.violet;
    return tokens.success;
  }
}

// ─────────────────────────────────────────────────── SHARE LINK ──

class _ShareLinkCard extends StatelessWidget {
  const _ShareLinkCard({required this.facilityId});

  /// The public booking page (`src/app/book/[facilityId]` on the web) is
  /// keyed by the facility's UUID id, never its human-readable slug — the
  /// backing lookup RPCs take a `uuid` param and can't resolve a slug.
  final String? facilityId;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final onC = tokens.onAccent(tokens.violet);
    final display = (facilityId == null || facilityId!.isEmpty)
        ? 'club.gameall.co'
        : 'club.gameall.co/book/$facilityId';
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        color: tokens.accentSolid(tokens.violet),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: onC.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Icon(Icons.link_rounded, size: 18, color: onC),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Share Your Guest Booking Link',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: onC)),
                Text(display,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 11,
                        color: onC.withValues(alpha: 0.75))),
              ],
            ),
          ),
          Material(
            color: onC.withValues(alpha: 0.16),
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => SharePlus.instance.share(
                ShareParams(text: 'https://$display'),
              ),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Icon(Icons.ios_share_rounded, size: 18, color: onC),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A titled section with an optional trailing control and consistent spacing.
class _DashSection extends StatelessWidget {
  const _DashSection(
      {required this.title, required this.child, this.trailing});

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 3,
              height: 15,
              decoration: BoxDecoration(
                color: context.tokens.primary,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(title,
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: context.tokens.textPrimary)),
            ),
            ?trailing,
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        child,
      ],
    );
  }
}

class _ExpiringMembershipCard extends StatelessWidget {
  const _ExpiringMembershipCard({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final onC = tokens.onAccent(tokens.warning);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => context.push(AppRoutes.memberships),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            color: tokens.accentSolid(tokens.warning),
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: onC.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(Icons.card_membership_rounded,
                    color: onC, size: 18),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$count membership${count == 1 ? '' : 's'} expiring soon',
                      style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                          color: onC),
                    ),
                    const SizedBox(height: 1),
                    Text('Tap to Review and Renew',
                        style: TextStyle(
                            color: onC.withValues(alpha: 0.75),
                            fontSize: 11)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded,
                  color: onC.withValues(alpha: 0.75)),
            ],
          ),
        ),
      ),
    );
  }
}



/// Drives a 0→1 value for chart/bar reveals (line draw, donut sweep,
/// progress fill). Returns the settled state immediately under reduced
/// motion, so the figure is never withheld from someone who opted out.
class _AnimatedProgress extends StatelessWidget {
  const _AnimatedProgress({
    required this.builder,
    required this.duration,
  });

  final Widget Function(double progress) builder;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return builder(1);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, t, _) => builder(t.clamp(0, 1)),
    );
  }
}





/// Collected revenue for the selected period, its change vs. the previous
/// period, and a real day-by-day trend (mobile keeps this compact — the full
/// breakdown lives on the Finance screen).
class _RevenueOverviewCard extends StatelessWidget {
  const _RevenueOverviewCard({required this.overview});

  final RevenueOverview overview;

  static double _niceCeil(num v) {
    if (v <= 0) return 1000;
    final p = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
    final n = v / p;
    final step = n <= 1 ? 1 : (n <= 2 ? 2 : (n <= 5 ? 5 : 10));
    return step * p;
  }

  static String _compactInr(num v) {
    if (v >= 10000000) return '₹${(v / 10000000).toStringAsFixed(v % 10000000 == 0 ? 0 : 1)}Cr';
    if (v >= 100000) return '₹${(v / 100000).toStringAsFixed(v % 100000 == 0 ? 0 : 1)}L';
    if (v >= 1000) return '₹${(v / 1000).round()}K';
    return '₹${v.round()}';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final change = overview.changePercent;
    final up = change != null && change > 0;
    final down = change != null && change < 0;
    final changeColor = up ? tokens.success : (down ? tokens.destructive : tokens.textSecondary);

    final values = overview.points.map((p) => p.amountInr).toList();
    final niceMax = _niceCeil(values.isEmpty ? 0 : values.reduce(math.max));
    final yTicks = [1.0, 0.75, 0.5, 0.25, 0.0].map((f) => niceMax * f).toList();

    final n = overview.points.length;
    final tickCount = math.min(5, n);
    final xTickIdx = [
      for (var k = 0; k < tickCount; k++) tickCount <= 1 ? 0 : ((k / (tickCount - 1)) * (n - 1)).round(),
    ];

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => context.push(AppRoutes.finance),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: tokens.borderColor),
            color: tokens.surface1,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Total revenue · ${overview.monthLabel}',
                  style:
                      TextStyle(color: tokens.textSecondary, fontSize: 12)),
              const SizedBox(height: 3),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(Formatters.currencyInr(overview.totalInr),
                      style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: tokens.textPrimary)),
                  const SizedBox(width: AppSpacing.sm),
                  if (change != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: changeColor.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                              up
                                  ? Icons.arrow_upward_rounded
                                  : (down
                                      ? Icons.arrow_downward_rounded
                                      : Icons.remove_rounded),
                              size: 11,
                              color: changeColor),
                          Text('${change.abs().toStringAsFixed(0)}%',
                              style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: changeColor)),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 40,
                    height: 140,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final t in yTicks)
                          Text(_compactInr(t),
                              style: TextStyle(
                                  fontSize: 8.5,
                                  color: tokens.textSecondary)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: SizedBox(
                      height: 140,
                      child: _AnimatedProgress(
                        duration: const Duration(milliseconds: 900),
                        builder: (t) => CustomPaint(
                          painter: _RevenueChartPainter(
                            values: values,
                            niceMax: niceMax,
                            lineColor: tokens.primary,
                            gridColor:
                                tokens.borderColor.withValues(alpha: 0.35),
                            progress: t,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(left: 46),
                child: Stack(
                  children: [
                    const SizedBox(height: 14, width: double.infinity),
                    for (final idx in xTickIdx)
                      Align(
                        alignment: Alignment(
                            n <= 1 ? 0 : (idx / (n - 1)) * 2 - 1, 0),
                        child: Text(_dayLabel(overview.points[idx].date),
                            style: TextStyle(
                                fontSize: 8.5,
                                color: tokens.textSecondary)),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Divider(height: 1, color: tokens.borderColor),
              const SizedBox(height: AppSpacing.md),
              Text('Where It Came From',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: tokens.textSecondary)),
              const SizedBox(height: AppSpacing.sm),
              _RevenueBreakdownChart(
                  segments: overview.breakdown, total: overview.totalInr),
              const SizedBox(height: AppSpacing.sm),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('Open Finance',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: tokens.primary)),
                  Icon(Icons.chevron_right_rounded,
                      size: 16, color: tokens.primary),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Color breakdownColor(BuildContext context, RevenueBreakdownKey key) {
    final tokens = context.tokens;
    switch (key) {
      case RevenueBreakdownKey.bookings:
        return tokens.success;
      case RevenueBreakdownKey.memberships:
        return tokens.electricBlue;
      case RevenueBreakdownKey.coaching:
        return tokens.warning;
      case RevenueBreakdownKey.other:
        return tokens.violet;
    }
  }

  static String _dayLabel(String iso) {
    final parts = iso.split('-');
    final m = int.tryParse(parts.length > 1 ? parts[1] : '') ?? 1;
    final d = int.tryParse(parts.length > 2 ? parts[2] : '') ?? 1;
    return '$d ${_monthNamesShort[m - 1]}';
  }
}

class _RevenueChartPainter extends CustomPainter {
  _RevenueChartPainter({
    required this.values,
    required this.niceMax,
    required this.lineColor,
    required this.gridColor,
    this.progress = 1,
  });

  final List<int> values;
  final double niceMax;
  final Color lineColor;
  final Color gridColor;

  /// 0..1 — how much of the trend has been drawn, left to right.
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    if (values.isEmpty) return;

    final stepX = values.length > 1 ? size.width / (values.length - 1) : 0.0;
    Offset pointAt(int i) {
      final x = values.length > 1 ? i * stepX : size.width / 2;
      final y = size.height - (values[i] / niceMax).clamp(0.0, 1.0) * size.height;
      return Offset(x, y);
    }

    final linePath = Path()..moveTo(pointAt(0).dx, pointAt(0).dy);
    for (var i = 1; i < values.length; i++) {
      linePath.lineTo(pointAt(i).dx, pointAt(i).dy);
    }
    final fillPath = Path.from(linePath)
      ..lineTo(pointAt(values.length - 1).dx, size.height)
      ..lineTo(pointAt(0).dx, size.height)
      ..close();

    final t = progress.clamp(0.0, 1.0);
    if (t <= 0) return;

    // The fill wipes in behind the line; the line itself is drawn by
    // extracting the leading portion of the path, so it truly "draws".
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width * t, size.height));
    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [lineColor.withValues(alpha: 0.3), lineColor.withValues(alpha: 0.0)],
        ).createShader(Offset.zero & size),
    );
    canvas.restore();

    final strokePaint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round;
    if (t >= 1) {
      canvas.drawPath(linePath, strokePaint);
    } else {
      for (final metric in linePath.computeMetrics()) {
        canvas.drawPath(metric.extractPath(0, metric.length * t), strokePaint);
      }
    }
  }

  @override
  bool shouldRepaint(_RevenueChartPainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.niceMax != niceMax ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.progress != progress;
}

/// Donut + legend showing where the month's revenue came from.
class _RevenueBreakdownChart extends StatelessWidget {
  const _RevenueBreakdownChart({required this.segments, required this.total});

  final List<RevenueBreakdownSegment> segments;
  final int total;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Row(
      // The legend sits in the vertical middle of the ring (it used to hang from the top, so the two looked out of line).
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 96,
          height: 96,
          child: _AnimatedProgress(
            duration: const Duration(milliseconds: 820),
            builder: (t) => CustomPaint(
              painter: _DonutPainter(
                values: [for (final s in segments) s.amountInr.toDouble()],
                colors: [for (final s in segments) _RevenueOverviewCard.breakdownColor(context, s.key)],
                trackColor: tokens.surface2,
                progress: t,
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < segments.length; i++)
                Padding(
                  // Spacing between rows only: no extra gap under the last one, which pushed the list above the ring's centre.
                  padding: EdgeInsets.only(bottom: i == segments.length - 1 ? 0 : 8),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: _RevenueOverviewCard.breakdownColor(context, segments[i].key),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          segments[i].count != null ? '${segments[i].label} · ${segments[i].count}' : segments[i].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                      const SizedBox(width: 4),
                      // Amounts share one right-aligned column, and percentages the next, so every row lines up.
                      SizedBox(
                        width: 56,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            segments[i].unavailable ? '-' : Formatters.currencyInr(segments[i].amountInr),
                            textAlign: TextAlign.right,
                            style: TextStyle(fontSize: 10, color: tokens.textSecondary, fontFeatures: const [FontFeature.tabularFigures()]),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      SizedBox(
                        width: 30,
                        child: Text(
                          '${total > 0 ? ((segments[i].amountInr / total) * 100).round() : 0}%',
                          textAlign: TextAlign.right,
                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({required this.values, required this.colors, required this.trackColor, this.progress = 1});

  final List<double> values;
  final List<Color> colors;
  final Color trackColor;

  /// 0..1 — how far the ring has swept open, clockwise from 12 o'clock.
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = 14.0;
    final rect = Offset(stroke / 2, stroke / 2) &
        Size(size.width - stroke, size.height - stroke);
    canvas.drawArc(
      rect,
      0,
      2 * math.pi,
      false,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    final total = values.fold<double>(0, (a, b) => a + b);
    if (total <= 0) return;
    // One clockwise sweep reveals the whole ring, so each segment appears in
    // order rather than the colours all fading in at once.
    final revealed = (progress.clamp(0.0, 1.0)) * 2 * math.pi;
    var start = -math.pi / 2;
    var drawn = 0.0;
    for (var i = 0; i < values.length; i++) {
      if (values[i] <= 0) continue;
      final sweep = (values[i] / total) * 2 * math.pi;
      final visible = (revealed - drawn).clamp(0.0, sweep);
      if (visible > 0) {
        canvas.drawArc(
          rect,
          start,
          visible,
          false,
          Paint()
            ..color = colors[i]
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke,
        );
      }
      start += sweep;
      drawn += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.colors != colors || oldDelegate.progress != progress;
}


/// Real, currently-navigable destinations as a 3-up grid of vertical tiles —
/// each with its own accent, so the row scans quickly (spec §"Owner Home").
/// Currently unused — hidden from the dashboard per request, kept for a
/// quick return if it's wanted again.
// ignore: unused_element
class _QuickActionGrid extends StatelessWidget {
  const _QuickActionGrid();

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final actions = <_QuickActionData>[
      _QuickActionData(Icons.add_rounded, 'Add booking', AppRoutes.bookings,
          tokens.primary),
      _QuickActionData(Icons.person_add_alt_1_rounded, 'Add member',
          AppRoutes.memberships, tokens.violet),
      _QuickActionData(Icons.event_available_rounded, 'Guest booking',
          AppRoutes.guestBookings, tokens.electricBlue),
      // Guest Players has no "add" of its own anymore — a guest player is
      // created automatically the moment someone books (see Guest
      // Booking's phone-number check), so this tile just opens the
      // directory rather than promising to add one.
      _QuickActionData(Icons.groups_rounded, 'Guest players', AppRoutes.guests,
          tokens.warning),
      _QuickActionData(Icons.account_balance_wallet_rounded, 'Finance',
          AppRoutes.finance, tokens.primary),
      _QuickActionData(Icons.currency_exchange_rounded, 'Refunds',
          AppRoutes.refunds, tokens.destructive),
    ];
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: AppSpacing.sm,
      crossAxisSpacing: AppSpacing.sm,
      childAspectRatio: 1.42,
      children: [
        for (final a in actions)
          _QuickAction(
              icon: a.icon,
              label: a.label,
              accent: a.accent,
              onTap: () => context.push(a.route)),
      ],
    );
  }
}

class _QuickActionData {
  const _QuickActionData(this.icon, this.label, this.route, this.accent);
  final IconData icon;
  final String label;
  final String route;
  final Color accent;
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final onC = tokens.onAccent(accent);
    return Semantics(
      button: true,
      label: label.replaceAll('\n', ' '),
      child: Material(
        color: tokens.accentSolid(accent),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              color: tokens.accentSolid(accent),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: onC.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Icon(icon, color: onC, size: 17),
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: onC,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SelectorChip extends StatelessWidget {
  const _SelectorChip({
    required this.label,
    required this.onSelect,
    this.dense = false,
  });

  final String label;
  final VoidCallback onSelect;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Material(
      color: tokens.surface1,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onSelect,
        child: Container(
          constraints: BoxConstraints(minHeight: dense ? 32 : 42),
          padding: EdgeInsets.symmetric(
              horizontal: dense ? AppSpacing.md : AppSpacing.lg),
          decoration: BoxDecoration(
            border: Border.all(color: tokens.borderColor),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: dense ? 12 : 13,
                        fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 2),
              Icon(Icons.expand_more_rounded,
                  size: dense ? 16 : 18, color: tokens.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

/// Structure-shaped placeholder shown while the summary loads — never a
/// bare spinner, never a screen briefly rendered with fabricated zeros.
class _DashboardSkeleton extends StatelessWidget {
  const _DashboardSkeleton();

  @override
  Widget build(BuildContext context) {
    return ResponsivePage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SkelBox(width: 220, height: 28),
          const SizedBox(height: AppSpacing.sm),
          const _SkelBox(width: 160, height: 14),
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
            height: 116,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: 4,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
              itemBuilder: (_, _) => const _SkelBox(width: 156, height: 116),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          const _SkelBox(width: 140, height: 18),
          const SizedBox(height: AppSpacing.sm),
          const _SkelBox(height: 120),
          const SizedBox(height: AppSpacing.xl),
          const _SkelBox(width: 140, height: 18),
          const SizedBox(height: AppSpacing.sm),
          const _SkelBox(height: 88),
        ],
      ),
    );
  }
}

class _SkelBox extends StatelessWidget {
  const _SkelBox({this.width = double.infinity, required this.height});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: context.tokens.surface2,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
    );
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
