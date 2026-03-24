import 'package:hive/hive.dart';

/// Persists a set of favorited event IDs.
///
/// Events are ephemeral (recomputed each session), so favorites are stored
/// as a simple Set of event IDs (not full event objects).
class FavoriteRepository {
  static const String boxName = 'favorites';
  static const String _key = 'event_ids';
  static const int _maxFavorites = 100;

  final Box _box;

  FavoriteRepository(this._box);

  Set<String> loadAll() {
    final raw = _box.get(_key);
    if (raw == null) return {};
    return Set<String>.from(raw as List);
  }

  Future<void> toggle(String eventId) async {
    final ids = loadAll();
    if (ids.contains(eventId)) {
      ids.remove(eventId);
    } else {
      // Enforce cap: remove the oldest (first inserted) when at limit.
      if (ids.length >= _maxFavorites) {
        ids.remove(ids.first);
      }
      ids.add(eventId);
    }
    await _box.put(_key, ids.toList());
  }

  bool isFavorite(String eventId) => loadAll().contains(eventId);
}
