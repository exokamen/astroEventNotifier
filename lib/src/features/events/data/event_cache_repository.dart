import 'dart:convert';

import 'package:hive/hive.dart';

import '../domain/astro_event.dart';

/// Persists the most recently computed event list to Hive so the
/// background worker can read it without Riverpod or Flutter engine.
class EventCacheRepository {
  static const String boxName = 'event_cache';
  static const String _key = 'cached_events';
  static const String _timestampKey = 'cached_at';

  final Box _box;

  EventCacheRepository(this._box);

  /// Save a snapshot of the current event list.
  Future<void> save(List<AstroEvent> events) async {
    final jsonList = events.map((e) => e.toJson()).toList();
    await _box.put(_key, jsonEncode(jsonList));
    await _box.put(_timestampKey, DateTime.now().toUtc().toIso8601String());
  }

  /// Load the cached event list, or an empty list if nothing is cached.
  List<AstroEvent> load() {
    final raw = _box.get(_key);
    if (raw == null) return [];
    try {
      final jsonList = (jsonDecode(raw as String) as List).cast<Map<String, dynamic>>();
      return jsonList.map((j) => AstroEvent.fromJson(j)).toList();
    } catch (_) {
      return [];
    }
  }

  /// When the cache was last written, or null if never.
  DateTime? get cachedAt {
    final raw = _box.get(_timestampKey) as String?;
    if (raw == null) return null;
    return DateTime.tryParse(raw);
  }
}
