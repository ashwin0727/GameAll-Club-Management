import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../data/models/coaching.dart';
import '../../data/repositories/repository_providers.dart';
import '../../shared/widgets/app_card.dart';
import '../../shared/widgets/skeleton.dart';
import '../authentication/session_controller.dart';

/// A coach login's own details on the Profile screen: who they are as a coach. Nothing about the club's plan, bookings or
/// revenue, and no rates or payouts. The database returns only this coach's own record to a coach login.
class CoachDetailsCard extends ConsumerStatefulWidget {
  const CoachDetailsCard({super.key});

  @override
  ConsumerState<CoachDetailsCard> createState() => _CoachDetailsCardState();
}

class _CoachDetailsCardState extends ConsumerState<CoachDetailsCard> {
  CoachDetail? _coach;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final fid = ref.read(sessionControllerProvider).facility?.id;
    if (fid == null) return;
    try {
      final repo = ref.read(coachingRepositoryProvider);
      final page = await repo.listCoaches(facilityId: fid, limit: 1);
      final coach = page.coaches.isEmpty ? null : await repo.getCoach(page.coaches.first.id);
      if (mounted) {
        setState(() {
          _coach = coach;
          _loading = false;
        });
      }
    } on AppException {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 110, child: Text(label, style: TextStyle(fontSize: 12.5, color: context.tokens.textSecondary))),
            Expanded(child: Text(value, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600))),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = _coach;
    final rows = <(String, String)>[
      if (c != null) ...[
        ('Name', c.fullName),
        ('Phone', c.phone ?? ''),
        ('Email', c.email ?? ''),
        ('Specialization', c.specialization ?? ''),
        ('Experience', c.experienceYears == null ? '' : '${c.experienceYears} ${c.experienceYears == 1 ? 'year' : 'years'}'),
        ('Certifications', c.certifications ?? ''),
      ],
    ].where((r) => r.$2.isNotEmpty).toList();

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Coach Details', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: AppSpacing.sm),
          if (_loading)
            const AppSkeleton(height: 80)
          else if (c == null)
            Text('Your coach details are not available right now.', style: TextStyle(color: context.tokens.textSecondary))
          else ...[
            for (final r in rows) _row(r.$1, r.$2),
            if (c.bio != null && c.bio!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(c.bio!, style: TextStyle(fontSize: 13, color: context.tokens.textSecondary)),
            ],
          ],
        ],
      ),
    );
  }
}
