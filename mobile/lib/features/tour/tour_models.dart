/// Venue product tour (phone). The same idea as the web tour: a WELCOME tour and one tour per page, each shown once to a person whose
/// sign-in email is new to the application (the database decides, so it holds across the web and the phone).
///
/// A step points at a [TourTarget] widget by id; a step with no id, or whose widget is not on the screen, is shown as a centred message
/// (when it has no id) or dropped (when its widget is missing), so a tour never points at nothing.
class TourStep {
  const TourStep({required this.id, required this.title, required this.body, this.targetId});
  final String id;
  final String title;
  final String body;
  final String? targetId;
}

class TourDef {
  const TourDef({required this.key, required this.steps});

  /// Stored once seen: 'welcome' or "page:" followed by the page name. The same keys as the web tour. Never rename one.
  final String key;
  final List<TourStep> steps;
}

class TourState {
  const TourState({required this.active, required this.seen});

  /// False = this email already knows the application (or chose "Skip all tours"): nothing is shown.
  final bool active;
  final Set<String> seen;

  static const none = TourState(active: false, seen: {});

  factory TourState.fromJson(dynamic data) {
    if (data is! Map) return none;
    final seen = data['seen'];
    return TourState(
      active: data['active'] == true,
      seen: seen is List ? seen.whereType<String>().toSet() : <String>{},
    );
  }

  TourState withSeen(String key) => TourState(active: active, seen: {...seen, key});
  TourState get inactive => TourState(active: false, seen: seen);
}
