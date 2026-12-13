import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/formatters.dart';
import '../../core/routing/page_transitions.dart';
import '../../data/models/membership.dart';
import '../../shared/widgets/app_card.dart';
import 'add_member_wizard_screen.dart';
import 'membership_plan_details_screen.dart';
import 'plan_presentation.dart';

/// What the plan costs a new member up front: its price plus any joining fee and security deposit.
int planTotalAmountInr(MembershipPlan plan) => plan.priceInr + (plan.joiningFeeInr ?? 0) + (plan.securityDepositInr ?? 0);

/// "Regular Membership" → "Regular Plan"; any other category is shown as it is.
String? planCategoryLabel(String? category) {
  final c = category?.trim();
  if (c == null || c.isEmpty) return null;
  return c.replaceFirst(RegExp(r'\s+Membership$', caseSensitive: false), ' Plan');
}

/// "Regular Plan • Badminton" — whichever parts exist.
String planSubtitle(String? category, String? sport) =>
    [planCategoryLabel(category), if (sport != null && sport.trim().isNotEmpty) sport.trim()].whereType<String>().join(' • ');

String featureCountLabel(int count) => '$count ${count == 1 ? 'feature' : 'features'}';

/// "15 Sep 2026, 10:30 AM".
String planCreatedOn(DateTime t) {
  final local = t.toLocal();
  final h = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final mm = local.minute.toString().padLeft(2, '0');
  return '${Formatters.dateShort(local)}, $h:$mm ${local.hour < 12 ? 'AM' : 'PM'}';
}

/// Shown right after a plan is saved — the plan at a glance, what to do first (add a member, open the plan), and a
/// "What's Next?" list of shortcuts. Mirrors the web's Plan Created screen.
class PlanCreatedScreen extends StatelessWidget {
  const PlanCreatedScreen({
    super.key,
    required this.plan,
    required this.facilityId,
    this.venueName,
    this.sportCount = 0,
    this.courtCount = 0,
    this.batches = const [],
  });

  final MembershipPlan plan;
  final String facilityId;
  final String? venueName;
  final int sportCount;
  final int courtCount;

  /// The plan's own session slots, for the plan page's Slots tab.
  final List<AssignableBatch> batches;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final category = planCategoryLabel(plan.category)?.replaceFirst(RegExp(r' Plan$'), '');
    final stats = <(IconData, String, String)>[
      (Icons.calendar_today_outlined, 'Duration', planDurationLabel(plan.durationDays)),
      (Icons.currency_rupee, 'Price', Formatters.currencyInr(plan.priceInr)),
      (Icons.layers_outlined, 'Sports', '$sportCount ${sportCount == 1 ? 'Sport' : 'Sports'}'),
      (Icons.grid_view_outlined, 'Courts', '$courtCount ${courtCount == 1 ? 'Court' : 'Courts'}'),
    ];
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(true);
      },
      child: Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              const SizedBox(height: AppSpacing.md),
              Center(
                child: SizedBox(
                  width: 200,
                  height: 120,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Transform.rotate(
                        angle: -0.1,
                        child: Container(width: 120, height: 76, decoration: BoxDecoration(color: tokens.primary.withValues(alpha: 0.3), borderRadius: BorderRadius.circular(AppRadius.lg))),
                      ),
                      Transform.rotate(
                        angle: 0.05,
                        child: Container(
                          width: 130,
                          height: 86,
                          decoration: BoxDecoration(color: tokens.primary, borderRadius: BorderRadius.circular(AppRadius.lg)),
                          child: const Icon(Icons.workspace_premium, size: 38, color: Color(0xFFFCD34D)),
                        ),
                      ),
                      Positioned(
                        right: 28,
                        bottom: 8,
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(color: const Color(0xFF10B981), shape: BoxShape.circle, border: Border.all(color: tokens.surface0, width: 3)),
                          child: const Icon(Icons.check, size: 22, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              const Text('Membership Plan Created Successfully!', textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text.rich(
                TextSpan(children: [
                  const TextSpan(text: 'Your membership plan '),
                  TextSpan(text: '“${plan.name}”', style: const TextStyle(fontWeight: FontWeight.w800)),
                  const TextSpan(text: ' has been created and is ready to use.'),
                ]),
                textAlign: TextAlign.center,
                style: AppTypography.secondary(context),
              ),
              const SizedBox(height: AppSpacing.xl),
              AppCard(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(color: tokens.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(AppRadius.lg)),
                          child: Icon(planIcon(plan), size: 24, color: tokens.primary),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(plan.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                              if (category != null || venueName != null)
                                Text([?category, ?venueName].join(' · '), style: AppTypography.caption(context)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: AppSpacing.xl),
                    Wrap(
                      runSpacing: AppSpacing.md,
                      children: [
                        for (final s in stats)
                          FractionallySizedBox(
                            widthFactor: 0.5,
                            child: Row(
                              children: [
                                Icon(s.$1, size: 20, color: tokens.primary),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(s.$2, style: AppTypography.caption(context)),
                                      Text(s.$3, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                onPressed: () => _addMember(context),
                icon: const Icon(Icons.group_outlined, size: 18),
                label: const Text('Add First Member'),
              ),
              const SizedBox(height: AppSpacing.md),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                onPressed: () => _viewPlan(context),
                icon: const Icon(Icons.visibility_outlined, size: 18),
                label: const Text('View Membership Plan'),
              ),
              const SizedBox(height: AppSpacing.xl),
              const Text("What's Next?", textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: AppSpacing.md),
              _nextCard(context, Icons.person_add_alt_1_outlined, 'Add Members', 'Enroll players into this membership plan.', () => _addMember(context)),
              _nextCard(context, Icons.event_available_outlined, 'Manage Bookings', 'View and manage membership bookings.', () => Navigator.of(context).pop(true)),
              _nextCard(context, Icons.bar_chart_rounded, 'Track Performance', 'Monitor member activity and court usage.', () => Navigator.of(context).pop(true)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _nextCard(BuildContext context, IconData icon, String title, String body, VoidCallback onTap) {
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(AppRadius.lg), border: Border.all(color: tokens.borderColor)),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: tokens.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(AppRadius.md)),
                child: Icon(icon, color: tokens.primary),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                    Text(body, style: AppTypography.caption(context)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: tokens.textSecondary),
            ],
          ),
        ),
      ),
    );
  }

  /// The Add Member wizard; coming back from it lands on the plan list.
  Future<void> _addMember(BuildContext context) async {
    await Navigator.of(context).pushReplacement(AppPageRoute<bool>(builder: (_) => const AddMemberWizardScreen()));
  }

  /// The plan's page; coming back from it lands on the plan list.
  Future<void> _viewPlan(BuildContext context) async {
    final navigator = Navigator.of(context);
    await navigator.pushReplacement(
      AppPageRoute<bool>(
        builder: (_) => MembershipPlanDetailsScreen(plan: plan, facilityId: facilityId, members: const [], batches: batches),
      ),
    );
  }
}
