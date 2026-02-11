import 'dart:convert';

import 'package:hive/hive.dart';

import '../domain/user_settings.dart';

/// Persists [UserSettings] to Hive local storage.
class SettingsRepository {
  static const String _boxKey = 'user_settings';
  final Box _box;

  SettingsRepository(this._box);

  UserSettings load() {
    final raw = _box.get(_boxKey);
    if (raw == null) return const UserSettings();
    try {
      final map = jsonDecode(raw as String) as Map<String, dynamic>;
      return UserSettings.fromJson(map);
    } catch (_) {
      return const UserSettings();
    }
  }

  Future<void> save(UserSettings settings) async {
    await _box.put(_boxKey, jsonEncode(settings.toJson()));
  }
}
