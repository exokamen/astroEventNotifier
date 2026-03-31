import 'dart:convert';

import 'package:hive/hive.dart';

import '../../events/domain/astro_event.dart';
import '../../settings/domain/user_settings.dart';

/// Persists user-created custom observation targets & events to Hive.
class CustomTargetRepository {
  static const String boxName = 'custom_targets';
  static const String _key = 'targets';

  final Box _box;

  CustomTargetRepository(this._box);

  /// Load all stored custom targets.
  List<AstroEvent> loadAll() {
    final raw = _box.get(_key);
    if (raw == null) return [];
    try {
      final list =
          (jsonDecode(raw as String) as List).cast<Map<String, dynamic>>();
      return list.map((j) => AstroEvent.fromJson(j)).toList();
    } catch (_) {
      return [];
    }
  }

  /// Save the full list of custom targets (replaces previous data).
  Future<void> saveAll(List<AstroEvent> targets) async {
    final jsonList = targets.map((e) => e.toJson()).toList();
    await _box.put(_key, jsonEncode(jsonList));
  }

  /// Add a new custom target.
  Future<void> add(AstroEvent target) async {
    final targets = loadAll();
    targets.add(target);
    await saveAll(targets);
  }

  /// Remove a custom target by ID.
  Future<void> remove(String id) async {
    final targets = loadAll();
    targets.removeWhere((t) => t.id == id);
    await saveAll(targets);
  }

  /// Create an [AstroEvent] from user input.
  static AstroEvent createTarget({
    required String name,
    required DateTime dateTimeUtc,
    String description = '',
    double? raDeg,
    double? decDeg,
    double? magnitude,
    DateTime? endDateTimeUtc,
  }) {
    final id =
        'custom_${DateTime.now().microsecondsSinceEpoch}';
    return AstroEvent(
      id: id,
      title: name,
      description: description.isEmpty ? 'Custom observation target' : description,
      category: EventCategory.customTargets,
      dateTimeUtc: dateTimeUtc,
      endDateTimeUtc: endDateTimeUtc,
      raDeg: raDeg,
      decDeg: decDeg,
      magnitude: magnitude,
      targetName: name,
    );
  }
}
