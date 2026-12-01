import 'package:flutter/material.dart';

/// Where the elements a tour can point at are on the screen. A screen wraps a section in [TourTarget] with an id; the tour looks the id
/// up here, scrolls the section into view and lights it. A screen that is not open has no entry, so its steps are simply dropped.
class TourTargets {
  TourTargets._();

  static final Map<String, Set<GlobalKey>> _byId = {};

  static void _register(String id, GlobalKey key) => (_byId[id] ??= {}).add(key);

  static void _unregister(String id, GlobalKey key) {
    final keys = _byId[id];
    if (keys == null) return;
    keys.remove(key);
    if (keys.isEmpty) _byId.remove(id);
  }

  /// The id of the screen's floating action button (its main "add / create" action). Found in the widget tree, so no screen needs tagging.
  static const fabId = 'page.fab';

  static BuildContext? _findFab() {
    final root = WidgetsBinding.instance.rootElement;
    if (root == null) return null;
    BuildContext? found;
    void visit(Element e) {
      if (found != null) return;
      if (e.widget is FloatingActionButton) {
        final box = e.findRenderObject();
        if (box is RenderBox && box.hasSize && box.attached && box.size.width > 2) found = e;
        return;
      }
      e.visitChildren(visit);
    }

    root.visitChildren(visit);
    return found;
  }

  /// The element for [id] that is on the screen right now, or null.
  static BuildContext? contextFor(String id) {
    if (id == fabId) return _findFab();
    final keys = _byId[id];
    if (keys == null) return null;
    for (final k in keys) {
      final ctx = k.currentContext;
      if (ctx == null || !ctx.mounted) continue;
      final box = ctx.findRenderObject();
      if (box is RenderBox && box.hasSize && box.attached && box.size.width > 2 && box.size.height > 2) return ctx;
    }
    return null;
  }

  /// The element's rectangle in screen coordinates, or null when it is not there.
  static Rect? rectFor(String id) {
    final ctx = contextFor(id);
    final box = ctx?.findRenderObject();
    if (box is! RenderBox || !box.attached) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  /// Is the element on the screen at all (laid out, with some part inside [screen])?
  static bool isShown(String id, Size screen) {
    final r = rectFor(id);
    if (r == null) return false;
    return r.overlaps(Offset.zero & screen);
  }

  /// Scrolls the element into view if it sits inside a scrollable (a no-op otherwise).
  static Future<void> reveal(String id) async {
    final ctx = contextFor(id);
    if (ctx == null) return;
    await Scrollable.ensureVisible(ctx, alignment: 0.35, duration: const Duration(milliseconds: 260), curve: Curves.easeInOut);
  }
}

/// Marks a section of a screen as something the tour can explain. Costs nothing when no tour is running.
class TourTarget extends StatefulWidget {
  const TourTarget({super.key, required this.id, required this.child});

  final String id;
  final Widget child;

  @override
  State<TourTarget> createState() => _TourTargetState();
}

class _TourTargetState extends State<TourTarget> {
  final GlobalKey _key = GlobalKey();

  @override
  void initState() {
    super.initState();
    TourTargets._register(widget.id, _key);
  }

  @override
  void didUpdateWidget(TourTarget old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) {
      TourTargets._unregister(old.id, _key);
      TourTargets._register(widget.id, _key);
    }
  }

  @override
  void dispose() {
    TourTargets._unregister(widget.id, _key);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => KeyedSubtree(key: _key, child: widget.child);
}
