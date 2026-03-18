import 'dart:convert';

import 'package:hive/hive.dart';

import '../domain/transient_alert.dart';

/// Persists received transient alerts to Hive local storage.
class AlertRepository {
  static const String boxName = 'transient_alerts';
  static const String _key = 'alerts';
  static const int _maxAlerts = 500;

  final Box _box;

  AlertRepository(this._box);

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

  /// Add a new alert (prepended). Trims to [_maxAlerts].
  Future<void> add(TransientAlert alert) async {
    final existing = loadAll();
    // Deduplicate by ID
    existing.removeWhere((a) => a.id == alert.id);
    existing.insert(0, alert);
    // Trim oldest
    final trimmed =
        existing.length > _maxAlerts ? existing.sublist(0, _maxAlerts) : existing;
    await _save(trimmed);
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

  /// Clear all alerts.
  Future<void> clearAll() async {
    await _box.delete(_key);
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
