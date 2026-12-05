import 'package:flutter/material.dart';

import '../../core/access/access.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';

/// A read-only answer to "what can this person open?": the menu groups, and under each the pages they can open with
/// View or Edit beside them. Pages they cannot open are folded into one grey line so the list stays short.
/// Used on a staff member's Access tab and when picking a role for a new staff member.
class AccessSummary extends StatelessWidget {
  const AccessSummary({super.key, required this.held, this.isOwner = false});

  final Set<String> held;
  final bool isOwner;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final groups = accessGroups;
    final coachOnly = !isOwner && held.contains(coachingOwnOnly);
    var open = 0;
    final total = accessPages.length;
    final cards = <Widget>[];
    for (final g in groups) {
      final rows = <Widget>[];
      final hidden = <String>[];
      for (final p in g.pages) {
        final level = accessLevelFor(p, held, isOwner: isOwner);
        if (level == AccessLevel.none) {
          hidden.add(p.label);
          continue;
        }
        open++;
        rows.add(_Row(label: p.label, level: level));
      }
      if (rows.isEmpty && hidden.isEmpty) continue;
      cards.add(Container(
        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
        decoration: BoxDecoration(color: t.surface1, borderRadius: BorderRadius.circular(10), border: Border.all(color: t.borderColor)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              color: t.surface2,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 8),
              child: Row(
                children: [
                  Expanded(child: Text(g.label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5))),
                  Text(rows.isEmpty ? 'No access' : '${rows.length} of ${g.pages.length}', style: TextStyle(fontSize: 11.5, color: t.textSecondary)),
                ],
              ),
            ),
            ...rows,
            if (hidden.isNotEmpty && rows.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.md, 2, AppSpacing.md, AppSpacing.sm),
                child: Text('Hidden: ${hidden.join(', ')}', style: TextStyle(fontSize: 11.5, color: t.textSecondary, height: 1.3)),
              ),
          ],
        ),
      ));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(isOwner ? 'Owner: everything is open.' : '$open of $total pages open', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
        if (coachOnly) ...[
          const SizedBox(height: 2),
          Text('Coach login: sees only Coaching (their own programs and students) and Profile.', style: AppTypography.caption(context)),
        ],
        const SizedBox(height: AppSpacing.sm),
        ...cards,
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.level});

  final String label;
  final AccessLevel level;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final edit = level == AccessLevel.edit;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 7),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 13.5))),
          Container(
            width: 44,
            padding: const EdgeInsets.symmetric(vertical: 2),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: edit ? t.primary : t.info.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(10)),
            child: Text(edit ? 'Edit' : 'View', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: edit ? t.onPrimary : t.info)),
          ),
        ],
      ),
    );
  }
}
