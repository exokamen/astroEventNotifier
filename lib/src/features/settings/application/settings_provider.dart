import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';

import '../../alerts/domain/alert_type.dart';
import '../data/settings_repository.dart';
import '../domain/user_settings.dart';

/// Set to `true` to auto-expand the Location accordion next time Settings is
/// visible. Automatically reset to `false` after expanding.
final expandLocationProvider =
    NotifierProvider<ExpandLocationNotifier, bool>(ExpandLocationNotifier.new);

class ExpandLocationNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void request() => state = true;
  void reset() => state = false;
}

/// Set to `true` to auto-expand the Data & Updates accordion next time
/// Settings is visible. Automatically reset to `false` after expanding.
final expandDataUpdatesProvider =
    NotifierProvider<ExpandDataUpdatesNotifier, bool>(
  ExpandDataUpdatesNotifier.new,
);

class ExpandDataUpdatesNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void request() => state = true;
  void reset() => state = false;
}

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  final box = Hive.box('settings');
  return SettingsRepository(box);
});

final settingsProvider =
    NotifierProvider<SettingsNotifier, UserSettings>(SettingsNotifier.new);

class SettingsNotifier extends Notifier<UserSettings> {
  @override
  UserSettings build() {
    final repo = ref.watch(settingsRepositoryProvider);
    return repo.load();
  }

  /// Toggle a single event category on or off.
  Future<void> toggleCategory(EventCategory category) async {
    final repo = ref.read(settingsRepositoryProvider);
    final current = Set<EventCategory>.from(state.enabledCategories);
    if (current.contains(category)) {
      current.remove(category);
    } else {
      current.add(category);
    }
    state = state.copyWith(enabledCategories: current);
    await repo.save(state);
  }

  /// Update minimum altitude threshold.
  Future<void> setMinimumAltitude(double altitude) async {
    final repo = ref.read(settingsRepositoryProvider);
    state = state.copyWith(minimumAltitude: altitude);
    await repo.save(state);
  }

  /// Update limiting magnitude.
  Future<void> setLimitingMagnitude(double magnitude) async {
    final repo = ref.read(settingsRepositoryProvider);
    state = state.copyWith(limitingMagnitude: magnitude);
    await repo.save(state);
  }

  /// Update max host-star magnitude for exoplanet transits.
  Future<void> setExoplanetMaxMagnitude(double magnitude) async {
    final repo = ref.read(settingsRepositoryProvider);
    state = state.copyWith(exoplanetMaxMagnitude: magnitude);
    await repo.save(state);
  }

  /// Update notification lead times.
  Future<void> setNotificationLeadMinutes(List<int> minutes) async {
    final repo = ref.read(settingsRepositoryProvider);
    state = state.copyWith(notificationLeadMinutes: minutes);
    await repo.save(state);
  }

  /// Toggle between UTC and local / daylight-saving time display.
  Future<void> setUseUtc(bool utc) async {
    final repo = ref.read(settingsRepositoryProvider);
    state = state.copyWith(useUtc: utc);
    await repo.save(state);
  }

  /// Enable or disable notifications globally.
  Future<void> setNotificationsEnabled(bool enabled) async {
    final repo = ref.read(settingsRepositoryProvider);
    state = state.copyWith(notificationsEnabled: enabled);
    await repo.save(state);
  }

  /// Enable or disable catalog updates over mobile/cellular data.
  Future<void> setAllowMobileData(bool allowed) async {
    final repo = ref.read(settingsRepositoryProvider);
    state = state.copyWith(allowMobileData: allowed);
    await repo.save(state);
  }

  /// Update how often background refresh runs (hours). 0 = disabled.
  Future<void> setBackgroundRefreshHours(int hours) async {
    final repo = ref.read(settingsRepositoryProvider);
    state = state.copyWith(backgroundRefreshHours: hours);
    await repo.save(state);
  }

  /// Toggle a single transient alert type on or off.
  void toggleAlertType(AlertType type) {
    final repo = ref.read(settingsRepositoryProvider);
    final current = Set<AlertType>.from(state.enabledAlertTypes);
    final wasEnabled = current.contains(type);
    if (wasEnabled) {
      current.remove(type);
    } else {
      current.add(type);
    }
    state = state.copyWith(enabledAlertTypes: current);
    repo.save(state);
  }

  /// Enable all transient alert types.
  void enableAllAlertTypes() {
    final repo = ref.read(settingsRepositoryProvider);
    state = state.copyWith(enabledAlertTypes: Set.of(AlertType.values));
    repo.save(state);
  }

  /// Disable all transient alert types.
  void disableAllAlertTypes() {
    final repo = ref.read(settingsRepositoryProvider);
    state = state.copyWith(enabledAlertTypes: const {});
    repo.save(state);
  }

  /// Update the client-side magnitude threshold for transient alerts.
  Future<void> setAlertMagnitudeThreshold(double? threshold) async {
    final repo = ref.read(settingsRepositoryProvider);
    state = state.copyWith(alertMagnitudeThreshold: () => threshold);
    await repo.save(state);
  }

  /// Update the visual theme (dark, light, observatory).
  Future<void> setThemeMode(AppThemeMode mode) async {
    final repo = ref.read(settingsRepositoryProvider);
    if (mode == AppThemeMode.observatory) {
      final remembered = state.themeMode == AppThemeMode.observatory
          ? state.lastNonObservatoryThemeMode
          : state.themeMode;
      state = state.copyWith(
        themeMode: AppThemeMode.observatory,
        lastNonObservatoryThemeMode: remembered,
      );
    } else {
      state = state.copyWith(
        themeMode: mode,
        lastNonObservatoryThemeMode: mode,
      );
    }
    await repo.save(state);
  }

  /// Quick-toggle observatory mode while preserving the prior non-observatory
  /// mode (system/light/dark).
  Future<void> toggleObservatoryTheme() async {
    if (state.themeMode == AppThemeMode.observatory) {
      await setThemeMode(state.lastNonObservatoryThemeMode);
      return;
    }
    await setThemeMode(AppThemeMode.observatory);
  }
}
