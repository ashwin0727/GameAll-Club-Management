import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../shared/widgets/brand_logo.dart';
import '../tour/tour_models.dart';
import 'setup_progress.dart';
import 'setup_prompt_content.dart';

String _today() => DateTime.now().toIso8601String().substring(0, 10);
String _key(String facilityId) => 'gameall.setup-prompt.$facilityId';

/// "Closed" lasts for one sign-in on one day: the marker holds when the person signed in and the date, so signing out and in again, or a new
/// day, shows the popup again (for as long as the club still has set-up to do).
String _marker(String signedInAt) => '$signedInAt|${_today()}';

/// Opens the "get started" popup on Home when the club still has set-up to do (see [chooseSetupPrompts]): one popup per module, as slides when
/// there is more than one. Closing it (X or "Maybe Later") hides it until the next sign-in or the next day. Best-effort: any failure means no
/// popup. [tour] is the person's tour state — while the welcome tour is still to play it goes first, so the two never stack.
Future<void> maybeShowSetupPopup(BuildContext context, {required SupabaseClient client, required String facilityId, required bool coachLogin, TourState? tour}) async {
  if (coachLogin) return;
  if (tour != null && tour.active && !tour.seen.contains('welcome')) return;
  try {
    final progress = SetupProgress.fromJson(await client.rpc('get_setup_progress', params: {'p_facility_id': facilityId}));
    final prompts = chooseSetupPrompts(progress);
    if (prompts.isEmpty) return;
    final signedInAt = client.auth.currentUser?.lastSignInAt ?? '';
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_key(facilityId)) == _marker(signedInAt)) return;
    if (!context.mounted) return;
    final go = await showDialog<String>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => SetupPromptDialog(contents: [for (final p in prompts) promptContent(p)]),
    );
    await prefs.setString(_key(facilityId), _marker(signedInAt));
    if (go != null && context.mounted) context.push(go);
  } catch (_) {
    // a hint must never get in the way
  }
}

class SetupPromptDialog extends StatefulWidget {
  const SetupPromptDialog({super.key, required this.contents});
  final List<PromptContent> contents;

  @override
  State<SetupPromptDialog> createState() => _SetupPromptDialogState();
}

class _SetupPromptDialogState extends State<SetupPromptDialog> {
  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _goTo(int i) => _controller.animateToPage(i, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context);
    final dark = scheme.brightness == Brightness.dark;
    final many = widget.contents.length > 1;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      clipBehavior: Clip.antiAlias,
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 640),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: dark ? [scheme.cardColor, scheme.cardColor] : const [Colors.white, Color(0xFFF4EFFF)]),
          ),
          child: Stack(children: [
            Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 56, 0),
                child: Align(alignment: Alignment.centerLeft, child: BrandLogo(height: 28)),
              ),
              Flexible(
                child: many
                    // one page per popup, swipeable
                    ? _SlideHeight(
                        controller: _controller,
                        onChanged: (i) => setState(() => _page = i),
                        children: [for (final c in widget.contents) _Slide(content: c)],
                      )
                    : SingleChildScrollView(child: _Slide(content: widget.contents.first)),
              ),
              if (many)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    IconButton(
                      tooltip: 'Previous',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.chevron_left_rounded),
                      onPressed: _page > 0 ? () => _goTo(_page - 1) : null,
                    ),
                    for (var i = 0; i < widget.contents.length; i++)
                      AnimatedContainer(
                        key: ValueKey('setup-popup-dot-$i'),
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: i == _page ? 22 : 8,
                        height: 8,
                        decoration: BoxDecoration(color: i == _page ? AppColors.primary : AppColors.primary.withValues(alpha: 0.25), borderRadius: BorderRadius.circular(4)),
                      ),
                    IconButton(
                      tooltip: 'Next',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.chevron_right_rounded),
                      onPressed: _page < widget.contents.length - 1 ? () => _goTo(_page + 1) : null,
                    ),
                  ]),
                ),
              TextButton(onPressed: () => Navigator.of(context).pop(), child: Text('Maybe Later', style: TextStyle(color: scheme.hintColor, fontWeight: FontWeight.w600))),
              const SizedBox(height: 6),
            ]),
            Positioned(
              top: 6,
              right: 6,
              child: IconButton(tooltip: 'Close', icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.of(context).pop()),
            ),
          ]),
        ),
      ),
    );
  }
}

/// The slides: a PageView (which has no height of its own) sized to the TALLEST slide, so the popup hugs its content with no empty space under
/// the button and does not resize between slides. Each slide is laid out off-screen once to measure it; a slide taller than the screen scrolls.
class _SlideHeight extends StatefulWidget {
  const _SlideHeight({required this.controller, required this.onChanged, required this.children});
  final PageController controller;
  final ValueChanged<int> onChanged;
  final List<Widget> children;

  @override
  State<_SlideHeight> createState() => _SlideHeightState();
}

class _SlideHeightState extends State<_SlideHeight> {
  late List<GlobalKey> _keys = [for (final _ in widget.children) GlobalKey()];
  double _height = 420;

  void _measure() {
    if (!mounted) return;
    var tallest = 0.0;
    for (final k in _keys) {
      final box = k.currentContext?.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize && box.size.height > tallest) tallest = box.size.height;
    }
    if (tallest > 0 && (tallest - _height).abs() > 0.5) setState(() => _height = tallest);
  }

  @override
  Widget build(BuildContext context) {
    if (_keys.length != widget.children.length) _keys = [for (final _ in widget.children) GlobalKey()];
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    return LayoutBuilder(builder: (context, box) {
      return SizedBox(
        width: box.maxWidth,
        height: _height,
        child: Stack(children: [
          // Off-screen copies, only to learn each slide's height at the current width.
          for (var i = 0; i < widget.children.length; i++)
            Offstage(
              child: OverflowBox(
                alignment: Alignment.topLeft,
                minHeight: 0,
                maxHeight: double.infinity,
                child: SizedBox(width: box.maxWidth, child: KeyedSubtree(key: _keys[i], child: widget.children[i])),
              ),
            ),
          Positioned.fill(
            child: PageView(
              controller: widget.controller,
              onPageChanged: widget.onChanged,
              children: [for (final c in widget.children) SingleChildScrollView(child: c)],
            ),
          ),
        ]),
      );
    });
  }
}

class _Slide extends StatelessWidget {
  const _Slide({required this.content});
  final PromptContent content;

  @override
  Widget build(BuildContext context) {
    final c = content;
    final scheme = Theme.of(context);
    final dark = scheme.brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Art(kind: c.art),
        const SizedBox(height: 14),
        Text(c.title, textAlign: TextAlign.center, style: TextStyle(fontSize: 21, height: 1.25, fontWeight: FontWeight.w800, color: dark ? null : const Color(0xFF1B1340))),
        const SizedBox(height: 8),
        Text(c.body, textAlign: TextAlign.center, style: TextStyle(fontSize: 13.5, height: 1.4, color: scheme.hintColor)),
        const SizedBox(height: 16),
        Row(children: [
          for (var i = 0; i < c.perks.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: _Perk(icon: c.perks[i].$1, label: c.perks[i].$2)),
          ],
        ]),
        const SizedBox(height: 20),
        _MainButton(cta: c.cta),
      ]),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.child, this.width, required this.height, this.angle = 0});
  final Widget child;
  final double? width;
  final double height;
  final double angle;

  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: angle,
        child: Container(
          width: width,
          height: height,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF7B4DF0), Color(0xFF4817C2)]),
            boxShadow: const [BoxShadow(color: Color(0x4D4817C2), blurRadius: 14, offset: Offset(0, 6))],
          ),
          child: child,
        ),
      );
}

Widget _tileLabel(IconData icon, String? label, {Color? tone}) => Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 32, color: tone ?? Colors.white),
      if (label != null) Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 11)),
    ]);

/// The picture at the top: a tilted purple tile with the subject's icon, drawn from icons so no image has to load.
class _Art extends StatelessWidget {
  const _Art({required this.kind});
  final String kind;

  @override
  Widget build(BuildContext context) {
    final (icon, label, tone) = switch (kind) {
      'membership' => (Icons.workspace_premium_rounded, 'Membership', const Color(0xFFFFD966)),
      'coaching' => (Icons.school_rounded, 'Coaching', null),
      'member-card' => (Icons.person_add_alt_1_rounded, 'Membership', null),
      'coach' => (Icons.school_rounded, null, null),
      _ => (Icons.groups_rounded, null, null),
    };
    return SizedBox(height: 100, child: Center(child: _Tile(width: 150, height: 76, angle: -0.05, child: _tileLabel(icon, label, tone: tone))));
  }
}

class _Perk extends StatelessWidget {
  const _Perk({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
      decoration: BoxDecoration(
        color: dark ? Theme.of(context).scaffoldBackgroundColor : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: dark ? Theme.of(context).dividerColor : const Color(0xFFE4DAFB)),
      ),
      child: Column(children: [
        Icon(icon, size: 22, color: AppColors.primary),
        const SizedBox(height: 6),
        Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, height: 1.15)),
      ]),
    );
  }
}

class _MainButton extends StatelessWidget {
  const _MainButton({required this.cta});
  final PromptCta cta;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 50,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(25),
            gradient: const LinearGradient(colors: [Color(0xFF6D3BE0), Color(0xFF4817C2)]),
            boxShadow: const [BoxShadow(color: Color(0x4D4817C2), blurRadius: 14, offset: Offset(0, 6))],
          ),
          child: TextButton(
            key: ValueKey('setup-popup-cta-${cta.route}'),
            style: TextButton.styleFrom(foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25))),
            onPressed: () => Navigator.of(context).pop(cta.route),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Flexible(child: Text(cta.label, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
              const SizedBox(width: 8),
              const Icon(Icons.arrow_forward_rounded, size: 18),
            ]),
          ),
        ),
      );
}
