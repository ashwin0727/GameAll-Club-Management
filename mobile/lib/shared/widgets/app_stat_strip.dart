import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import 'skeleton.dart';

/// One figure in an [AppStatStrip]: a big value with its label under it.
class AppStatItem {
  const AppStatItem({required this.label, required this.value, this.hint, this.valueColor});

  final String label;
  final String value;

  /// A short note under the label ("this month", "2 on leave").
  final String? hint;
  final Color? valueColor;
}

/// How many equal columns [count] figures use in [width] px: one row for up to three figures, a 2x2 block for four
/// on a phone (four across would be about 70 px each at 320 px), one row of four on a wide screen, and so on.
int statStripColumns(int count, double width) {
  if (count <= 3) return count < 1 ? 1 : count;
  if (width >= 560) return count == 4 ? 4 : 3;
  return 2;
}

/// A single card of figures divided into equal cells — the same layout in every cell (value on top, label under it,
/// both left-aligned), hairlines between cells, every cell in a row as tall as the tallest, so each number is clearly
/// next to its own label. Height follows the content; nothing here uses an aspect ratio.
class AppStatStrip extends StatelessWidget {
  const AppStatStrip({super.key, required this.items});

  final List<AppStatItem> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final tokens = context.tokens;
    if (items.length == 1) {
      // One figure is a single line, not a box of empty space: "Sessions ........ 3".
      final it = items.first;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
        decoration: BoxDecoration(
          color: tokens.surface2,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: tokens.borderColor),
        ),
        child: Row(
          children: [
            Expanded(child: Text(it.label, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: tokens.textSecondary))),
            const SizedBox(width: AppSpacing.sm),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(it.value, maxLines: 1, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: it.valueColor ?? tokens.textPrimary)),
              ),
            ),
          ],
        ),
      );
    }
    return LayoutBuilder(builder: (context, c) {
      final cols = statStripColumns(items.length, c.maxWidth);
      final rows = (items.length / cols).ceil();
      final line = BorderSide(color: tokens.borderColor);
      return Container(
        decoration: BoxDecoration(
          color: tokens.surface2,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: tokens.borderColor),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var r = 0; r < rows; r++)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var k = 0; k < cols; k++)
                      Expanded(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border(
                              right: k < cols - 1 ? line : BorderSide.none,
                              bottom: r < rows - 1 ? line : BorderSide.none,
                            ),
                          ),
                          child: r * cols + k < items.length
                              ? _StatCell(item: items[r * cols + k])
                              : const SizedBox.shrink(),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      );
    });
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({required this.item});

  final AppStatItem item;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          // One line, shrunk to fit rather than cut off.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(item.value,
                maxLines: 1,
                style: TextStyle(fontSize: 22, height: 1.15, fontWeight: FontWeight.w800, color: item.valueColor ?? tokens.textPrimary)),
          ),
          const SizedBox(height: 4),
          Text(item.label, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, height: 1.25, color: tokens.textSecondary)),
          if (item.hint != null) ...[
            const SizedBox(height: 2),
            Text(item.hint!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: tokens.textSecondary)),
          ],
        ],
      ),
    );
  }
}

/// The loading shape of an [AppStatStrip] with [count] figures — same columns, same dividers, so the page does not
/// jump when the numbers arrive.
class AppStatStripSkeleton extends StatelessWidget {
  const AppStatStripSkeleton({super.key, this.count = 4});

  final int count;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return LayoutBuilder(builder: (context, c) {
      final cols = statStripColumns(count, c.maxWidth);
      final rows = (count / cols).ceil();
      final line = BorderSide(color: tokens.borderColor);
      return Container(
        decoration: BoxDecoration(
          color: tokens.surface2,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: tokens.borderColor),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var r = 0; r < rows; r++)
              Row(
                children: [
                  for (var k = 0; k < cols; k++)
                    Expanded(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border(
                            right: k < cols - 1 ? line : BorderSide.none,
                            bottom: r < rows - 1 ? line : BorderSide.none,
                          ),
                        ),
                        child: const Padding(
                          padding: EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppSkeleton(width: 44, height: 22),
                              SizedBox(height: 6),
                              AppSkeleton(width: 70, height: 12),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      );
    });
  }
}
