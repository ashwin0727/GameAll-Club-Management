import 'package:flutter/material.dart';

import '../../core/access/access.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';

const _extraLabels = <String, String>{
  'BOOKINGS_VIEW_CUSTOMER':
      'Can see customer / member contact details on bookings',
  'FINANCE_REOPEN_CLOSING': 'Can reopen a closed day',
  'USERS_MANAGE_FACILITY_ACCESS': 'Can grant access to other facilities',
};


/// The role editor's permission screen: every page of the app, grouped like the menu, each set to None / View / Edit.
/// [selected] is the role's permission-key set (the source of truth); choosing a level rewrites that page's keys.
/// [canGrant] says whether the signed-in editor may hand out a key (an administrator can only grant what they hold).
///
/// Built to be scanned, not scrolled: groups fold away and say what is switched on inside them ("Edit 2 · View 1 ·
/// Hidden 3"), a search box finds a page by name, and each page is one compact row with its None / View / Edit switch
/// on the right.
class PageAccessMatrix extends StatefulWidget {
  const PageAccessMatrix({
    super.key,
    required this.selected,
    required this.onChanged,
    required this.canGrant,
    this.pageInPlan,
  });

  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;
  final bool Function(String key) canGrant;

  /// Whether the club's plan includes a page. A page outside the plan cannot be switched on for anyone.
  final bool Function(String pageKey)? pageInPlan;

  @override
  State<PageAccessMatrix> createState() => _PageAccessMatrixState();
}

class _PageAccessMatrixState extends State<PageAccessMatrix> {
  final _search = TextEditingController();
  final Set<String> _open = {};
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _inPlan(AccessPage page) => widget.pageInPlan?.call(page.key) ?? true;

  bool _allowed(AccessPage page, AccessLevel level) {
    if (level == AccessLevel.none) return true;
    if (!_inPlan(page)) return false;
    final keys = level == AccessLevel.edit ? [...page.viewKeys, ...page.editKeys] : page.viewKeys;
    return keys.every(widget.canGrant);
  }

  void _setLevel(AccessPage page, AccessLevel level) => widget.onChanged(withPageLevel(widget.selected, page, level));

  void _setMany(Iterable<AccessPage> pages, AccessLevel level) {
    var next = {...widget.selected};
    for (final page in pages) {
      if (_allowed(page, level)) next = withPageLevel(next, page, level);
    }
    widget.onChanged(next);
  }

  void _toggle(String key) {
    final next = {...widget.selected};
    if (!next.remove(key)) next.add(key);
    widget.onChanged(next);
  }

  bool _matches(AccessPage p) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return p.label.toLowerCase().contains(q) || p.description.toLowerCase().contains(q) || p.group.toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final selected = widget.selected;
    final unmanaged = selected.where((k) => !managedAccessKeys.contains(k)).length;
    final searching = _query.trim().isNotEmpty;
    final groups = accessGroups;
    final everyPage = [for (final g in groups) ...g.pages];
    var edit = 0, view = 0;
    for (final p in everyPage) {
      switch (editorLevelFor(p, selected)) {
        case EditorLevel.edit:
        case EditorLevel.custom:
          edit++;
        case EditorLevel.view:
          view++;
        case EditorLevel.none:
          break;
      }
    }
    final visibleGroups = [
      for (final g in groups)
        if (g.pages.any(_matches)) g,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Legend(),
        const SizedBox(height: AppSpacing.md),
        // What this role can open, at a glance.
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
          decoration: BoxDecoration(
            color: t.surface2,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: t.borderColor),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: '${edit + view} of ${everyPage.length} pages on', style: const TextStyle(fontWeight: FontWeight.w800)),
                    TextSpan(text: '  ·  $edit Edit  ·  $view View  ·  ${everyPage.length - edit - view} Hidden'),
                  ]),
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
              _SetAllMenu(
                label: 'Set all pages',
                onSelected: (l) => _setMany(everyPage, l),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        TextField(
          controller: _search,
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(
            hintText: 'Search pages, e.g. refunds',
            isDense: true,
            prefixIcon: const Icon(Icons.search, size: 20),
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    tooltip: 'Clear search',
                    onPressed: () => setState(() {
                      _search.clear();
                      _query = '';
                    }),
                  ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => setState(() {
              if (_open.length == groups.length) {
                _open.clear();
              } else {
                _open.addAll(groups.map((g) => g.label));
              }
            }),
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact, minimumSize: const Size(0, 32)),
            child: Text(_open.length == groups.length ? 'Collapse all' : 'Expand all', style: const TextStyle(fontSize: 12.5)),
          ),
        ),
        if (visibleGroups.isEmpty)
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Center(child: Text('No page matches "$_query".', style: AppTypography.secondary(context))),
          ),
        for (final group in visibleGroups) ...[
          _GroupCard(
            label: group.label,
            pages: group.pages,
            selected: selected,
            expanded: searching || _open.contains(group.label),
            onToggle: () => setState(() => _open.contains(group.label) ? _open.remove(group.label) : _open.add(group.label)),
            onAll: (level) => _setMany(group.pages, level),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final page in group.pages.where(_matches)) ...[
                  Divider(height: 1, color: t.borderColor.withValues(alpha: 0.6)),
                  _PageRow(
                    page: page,
                    level: editorLevelFor(page, selected),
                    selected: selected,
                    inPlan: _inPlan(page),
                    allowed: (l) => _allowed(page, l),
                    onLevel: (l) => _setLevel(page, l),
                    canGrant: widget.canGrant,
                    onToggle: _toggle,
                  ),
                ],
                if (group.label == 'Coaching') ...[
                  Divider(height: 1, color: t.borderColor.withValues(alpha: 0.6)),
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Coach login: only their own work', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                              const SizedBox(height: 2),
                              Text(
                                'Turn on for coaches. They then see only Coaching (their own programs and students) and Profile, with no payment '
                                'figures. Leave Schedule and Reports at None.',
                                style: AppTypography.caption(context),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: selected.contains(coachingOwnOnly),
                          onChanged: widget.canGrant(coachingOwnOnly) ? (_) => _toggle(coachingOwnOnly) : null,
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (unmanaged > 0)
          Text(
            '$unmanaged other permission${unmanaged == 1 ? '' : 's'} on this role (for features not shown here) are kept as they are.',
            style: AppTypography.caption(context),
          ),
      ],
    );
  }
}

/// The three words, once, in the same colours the switches use below.
class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget line(AccessLevel l, String word, String text) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                padding: const EdgeInsets.symmetric(vertical: 2),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: _levelFill(t, l), borderRadius: BorderRadius.circular(10)),
                child: Text(word, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: _levelText(t, l))),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(text, style: const TextStyle(fontSize: 12.5, height: 1.3))),
            ],
          ),
        );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(color: t.surface1, borderRadius: BorderRadius.circular(10), border: Border.all(color: t.borderColor)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          line(AccessLevel.none, 'None', 'The page is hidden completely.'),
          line(AccessLevel.view, 'View', 'Can look, but not change or export anything.'),
          line(AccessLevel.edit, 'Edit', 'Can also create, change, cancel, record payments and export.'),
        ],
      ),
    );
  }
}

Color _levelFill(AppColorTokens t, AccessLevel l) => switch (l) {
      AccessLevel.none => t.surface3,
      AccessLevel.view => t.info.withValues(alpha: 0.18),
      AccessLevel.edit => t.primary,
    };

Color _levelText(AppColorTokens t, AccessLevel l) => switch (l) {
      AccessLevel.none => t.textPrimary,
      AccessLevel.view => t.info,
      AccessLevel.edit => t.onPrimary,
    };

/// A "Set all" drop-down (None / View / Edit) used on the whole list and on each group.
class _SetAllMenu extends StatelessWidget {
  const _SetAllMenu({required this.label, required this.onSelected});

  final String label;
  final ValueChanged<AccessLevel> onSelected;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PopupMenuButton<AccessLevel>(
      tooltip: label,
      onSelected: onSelected,
      itemBuilder: (_) => const [
        PopupMenuItem(value: AccessLevel.none, child: Text('All None')),
        PopupMenuItem(value: AccessLevel.view, child: Text('All View')),
        PopupMenuItem(value: AccessLevel.edit, child: Text('All Edit')),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Set all', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: t.primary)),
            Icon(Icons.arrow_drop_down_rounded, color: t.primary),
          ],
        ),
      ),
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({
    required this.label,
    required this.pages,
    required this.selected,
    required this.expanded,
    required this.onToggle,
    required this.onAll,
    required this.child,
  });

  final String label;
  final List<AccessPage> pages;
  final Set<String> selected;
  final bool expanded;
  final VoidCallback onToggle;
  final ValueChanged<AccessLevel> onAll;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    var edit = 0, view = 0;
    for (final p in pages) {
      switch (editorLevelFor(p, selected)) {
        case EditorLevel.edit:
        case EditorLevel.custom:
          edit++;
        case EditorLevel.view:
          view++;
        case EditorLevel.none:
          break;
      }
    }
    final hidden = pages.length - edit - view;
    return Container(
      decoration: BoxDecoration(
        color: t.surface1,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: t.borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      // A transparent Material so the rows paint their ink inside the decorated card.
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              key: ValueKey('group-$label'),
              onTap: onToggle,
              child: Container(
                color: t.surface2,
                padding: const EdgeInsets.fromLTRB(AppSpacing.md, 6, 4, 6),
                child: Row(
                  children: [
                    Icon(expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: t.textSecondary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                          const SizedBox(height: 1),
                          Text(
                            '${pages.length} ${pages.length == 1 ? 'page' : 'pages'}  ·  Edit $edit  ·  View $view  ·  Hidden $hidden',
                            style: TextStyle(fontSize: 11.5, color: t.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    _SetAllMenu(label: 'Set every page in $label', onSelected: onAll),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              alignment: Alignment.topCenter,
              child: expanded ? child : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }
}

class _PageRow extends StatelessWidget {
  const _PageRow({
    required this.page,
    required this.level,
    required this.selected,
    required this.allowed,
    required this.inPlan,
    required this.onLevel,
    required this.canGrant,
    required this.onToggle,
  });

  final AccessPage page;
  final EditorLevel level;
  final Set<String> selected;
  final bool Function(AccessLevel) allowed;
  final bool inPlan;
  final ValueChanged<AccessLevel> onLevel;
  final bool Function(String) canGrant;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final current = switch (level) {
      EditorLevel.none => AccessLevel.none,
      EditorLevel.view => AccessLevel.view,
      EditorLevel.edit => AccessLevel.edit,
      EditorLevel.custom => null,
    };
    final title = page.key == accessPageHome ? 'Today (Home on web)' : page.label;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        const SizedBox(height: 2),
        Text(page.description, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, height: 1.3, color: t.textSecondary)),
        if (page.editLabel != null && page.canEdit)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text('Edit includes export.', style: TextStyle(fontSize: 11, color: t.textSecondary)),
          ),
        if (!inPlan)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text('Not in your plan, upgrade to Advanced to use this page.',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: t.primary)),
          ),
      ],
    );
    final picker = _LevelPicker(
      pageKey: page.key,
      current: current,
      canEdit: page.canEdit,
      allowed: allowed,
      onLevel: onLevel,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm + 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(builder: (context, c) {
            // A phone has room for the switch beside the text; a very narrow one puts it underneath.
            if (c.maxWidth < 330) {
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [text, const SizedBox(height: AppSpacing.sm), picker]);
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [Expanded(child: text), const SizedBox(width: AppSpacing.md), picker],
            );
          }),
          if (level == EditorLevel.custom) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Some, but not all, Edit rights are set here (from before this screen existed). Pick Edit to grant all of them, or View to remove them.',
              style: TextStyle(fontSize: 12, color: t.warning),
            ),
          ],
          if (level != EditorLevel.none)
            for (final key in page.extraKeys)
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: selected.contains(key),
                onChanged: canGrant(key) ? (_) => onToggle(key) : null,
                title: Text(_extraLabels[key] ?? key, style: const TextStyle(fontSize: 13)),
              ),
        ],
      ),
    );
  }
}

/// None | View | Edit in one bordered box. The chosen one is filled: grey for None, blue for View, the brand colour for
/// Edit. A choice the editor may not hand out (or the plan does not include) is greyed out and cannot be tapped.
class _LevelPicker extends StatelessWidget {
  const _LevelPicker({required this.pageKey, required this.current, required this.canEdit, required this.allowed, required this.onLevel});

  final String pageKey;
  final AccessLevel? current;
  final bool canEdit;
  final bool Function(AccessLevel) allowed;
  final ValueChanged<AccessLevel> onLevel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final levels = [AccessLevel.none, AccessLevel.view, if (canEdit) AccessLevel.edit];
    String word(AccessLevel l) => switch (l) { AccessLevel.none => 'None', AccessLevel.view => 'View', AccessLevel.edit => 'Edit' };
    return Container(
      key: ValueKey('level-$pageKey'),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: t.borderColor)),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < levels.length; i++) ...[
              if (i > 0) VerticalDivider(width: 1, thickness: 1, color: t.borderColor),
              Builder(builder: (context) {
                final l = levels[i];
                final on = current == l;
                final ok = allowed(l);
                return Semantics(
                  button: true,
                  selected: on,
                  enabled: ok,
                  label: word(l),
                  child: InkWell(
                    key: ValueKey('level-$pageKey-${l.name}'),
                    onTap: ok ? () => onLevel(l) : null,
                    child: Container(
                      width: 50,
                      height: 34,
                      alignment: Alignment.center,
                      color: on ? _levelFill(t, l) : Colors.transparent,
                      child: Text(
                        word(l),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                          color: on ? _levelText(t, l) : (ok ? t.textSecondary : t.textSecondary.withValues(alpha: 0.4)),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }
}
