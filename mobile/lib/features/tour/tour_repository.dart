import 'package:supabase_flutter/supabase_flutter.dart';

import 'tour_models.dart';

/// Which guided tours the signed-in person has already seen, found by their sign-in email (migration 0218), so a tour shown on the web is
/// not shown again on the phone. A failure means "no tour": a tour must never get in the way.
class TourRepository {
  TourRepository(this._client);

  final SupabaseClient _client;

  Future<TourState> getState() async {
    try {
      return TourState.fromJson(await _client.rpc('get_my_tour_state'));
    } catch (_) {
      return TourState.none;
    }
  }

  Future<void> markSeen(String key) async {
    try {
      await _client.rpc('mark_tour_seen', params: {'p_key': key});
    } catch (_) {
      // best-effort: the tour was shown; at worst it is shown once more
    }
  }

  Future<void> dismissAll() async {
    try {
      await _client.rpc('dismiss_all_tours');
    } catch (_) {}
  }
}
