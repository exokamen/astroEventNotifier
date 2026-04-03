import 'dart:convert';

import 'package:hive/hive.dart';

import '../domain/transient_alert.dart';

/// Persists received transient alerts to Hive local storage.
class AlertRepository {
  static const String boxName = 'transient_alerts';
  static const String _key = 'alerts';
  static const int _maxAlerts = 2000;

  Box _box;

  AlertRepository(this._box);

  /// Close and reopen the box so the main isolate picks up writes
  /// made by the background FCM handler (which runs in a separate isolate).
  Future<void> reopenBox() async {
    if (_box.isOpen) await _box.close();
    _box = await Hive.openBox(boxName);
  }

  /// Load all persisted alerts, newest first.
  List<TransientAlert> loadAll() {
    final raw = _box.get(_key);
    if (raw == null) return [];
    try {
      final list =
          (jsonDecode(raw as String) as List).cast<Map<String, dynamic>>();
      return list.map((j) => TransientAlert.fromJson(j)).toList();
    } catch (_) {
      return [];
    }
  }

  /// Add a new alert (prepended). Trims non-favorited to [_maxAlerts].
  /// Favorited alerts are never trimmed.
  Future<void> add(TransientAlert alert) async {
    final existing = loadAll();
    // Deduplicate by ID
    existing.removeWhere((a) => a.id == alert.id);
    existing.insert(0, alert);
    // Split favorited vs non-favorited; only trim the non-favorited portion.
    final favorited = existing.where((a) => a.favorited).toList();
    final nonFavorited = existing.where((a) => !a.favorited).toList();
    final trimmedNon = nonFavorited.length > _maxAlerts
        ? nonFavorited.sublist(0, _maxAlerts)
        : nonFavorited;
    // Merge back: favorited stay in original order, trimmed non-favorited after them.
    // Re-sort by receivedAt descending so newest stays first.
    final merged = [...favorited, ...trimmedNon]
      ..sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
    await _save(merged);
  }

  /// Mark an alert as read.
  Future<void> markRead(String alertId) async {
    final alerts = loadAll();
    final idx = alerts.indexWhere((a) => a.id == alertId);
    if (idx == -1) return;
    alerts[idx] = alerts[idx].copyWith(read: true);
    await _save(alerts);
  }

  /// Mark all alerts as read.
  Future<void> markAllRead() async {
    final alerts = loadAll();
    final updated = alerts.map((a) => a.copyWith(read: true)).toList();
    await _save(updated);
  }

  /// Toggle the favorited flag on an alert.
  Future<void> toggleFavorite(String alertId) async {
    final alerts = loadAll();
    final idx = alerts.indexWhere((a) => a.id == alertId);
    if (idx == -1) return;
    alerts[idx] = alerts[idx].copyWith(favorited: !alerts[idx].favorited);
    await _save(alerts);
  }

  /// Clear all alerts.
  Future<void> clearAll() async {
    await _box.delete(_key);
  }

  /// Clear all non-favorited alerts, keeping favorites.
  Future<void> clearNonFavorited() async {
    final alerts = loadAll();
    final favorites = alerts.where((a) => a.favorited).toList();
    if (favorites.isEmpty) {
      await _box.delete(_key);
    } else {
      await _save(favorites);
    }
  }

  /// Number of unread alerts.
  int unreadCount() {
    return loadAll().where((a) => !a.read).length;
  }

  Future<void> _save(List<TransientAlert> alerts) async {
    final jsonList = alerts.map((a) => a.toJson()).toList();
    await _box.put(_key, jsonEncode(jsonList));
  }
}
