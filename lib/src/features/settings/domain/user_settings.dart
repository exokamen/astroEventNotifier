import '../../alerts/domain/alert_type.dart';

/// Theme mode for the app.
enum AppThemeMode {
  system('System', 'Follow Android light/dark setting'),
  dark('Dark', 'Deep indigo on black'),
  light('Light', 'Light sky with dark text'),
  observatory('Observatory', 'Red-only for dark adaptation');

  final String displayName;
  final String description;
  const AppThemeMode(this.displayName, this.description);
}

/// Categories of astronomical events the user can subscribe to.
enum EventCategory {
  meteorShowers('Meteor Showers', 'Peak dates for meteor showers'),
  planetRiseSet('Planet Rise/Set', 'Planet rise, set, and transit times'),
  issPasses('ISS Passes', 'Visible International Space Station passes'),
  eclipses('Eclipses', 'Solar and lunar eclipses'),
  comets('Comets', 'Bright and newly-discovered comets'),
  asteroids('Asteroids', 'Bright and near-Earth asteroids'),
  exoplanetTransits('Exoplanet Transits', 'Known exoplanet transit events'),
  variableStars('Variable Stars', 'Predicted maxima and minima of periodic variable stars'),
  customTargets('Custom Targets', 'User-defined observation targets and events');

  final String displayName;
  final String description;

  const EventCategory(this.displayName, this.description);
}

/// User preferences for notifications and event filtering.
class UserSettings {
  /// Which event categories the user wants to see / be notified about.
  final Set<EventCategory> enabledCategories;

  /// How many minutes before an event to send a notification.
  final List<int> notificationLeadMinutes;

  /// Minimum altitude (degrees) for an object to be considered "observable".
  final double minimumAltitude;

  /// Limiting magnitude for catalog events (comets, asteroids).
  final double limitingMagnitude;

  /// Maximum host-star V magnitude for exoplanet transit events.
  final double exoplanetMaxMagnitude;

  /// Whether to display times in UTC (true) or local / daylight-saving time.
  final bool useUtc;

  /// Whether notifications are enabled globally.
  final bool notificationsEnabled;

  /// Whether online catalog updates are allowed over mobile/cellular data.
  /// When false (default), updates only proceed on WiFi or unmetered connections.
  final bool allowMobileData;

  /// How often (in hours) the background worker reschedules notifications.
  /// 0 means background refresh is disabled.
  final int backgroundRefreshHours;

  /// Which transient alert types the user wants to receive via FCM.
  /// Defaults to all types enabled.
  final Set<AlertType> enabledAlertTypes;

  /// Client-side magnitude threshold for transient alerts.
  /// Alerts fainter than this are hidden. Null means no filtering.
  final double? alertMagnitudeThreshold;

  /// Visual theme: dark (default), light, or observatory (red-only).
  final AppThemeMode themeMode;

  /// Remembers the user's non-observatory mode so quick toggle can restore it.
  final AppThemeMode lastNonObservatoryThemeMode;

  const UserSettings({
    this.enabledCategories = const {
      EventCategory.meteorShowers,
      EventCategory.planetRiseSet,
      EventCategory.issPasses,
      EventCategory.eclipses,
      EventCategory.comets,
      EventCategory.asteroids,
      EventCategory.exoplanetTransits,
      EventCategory.variableStars,
      EventCategory.customTargets,
    },
    this.notificationLeadMinutes = const [60, 15],
    this.minimumAltitude = 10.0,
    this.limitingMagnitude = 6.0,
    this.exoplanetMaxMagnitude = 12.5,
    this.useUtc = false,
    this.notificationsEnabled = true,
    this.allowMobileData = false,
    this.backgroundRefreshHours = 6,
    this.enabledAlertTypes = const {
      AlertType.grb,
      AlertType.gw,
      AlertType.frb,
      AlertType.supernova,
      AlertType.solarFlare,
      AlertType.geomagnetic,
      AlertType.alerceSn,
      AlertType.alerceNova,
    },
    this.alertMagnitudeThreshold,
    this.themeMode = AppThemeMode.system,
    this.lastNonObservatoryThemeMode = AppThemeMode.system,
  });

  UserSettings copyWith({
    Set<EventCategory>? enabledCategories,
    List<int>? notificationLeadMinutes,
    double? minimumAltitude,
    double? limitingMagnitude,
    double? exoplanetMaxMagnitude,
    bool? useUtc,
    bool? notificationsEnabled,
    bool? allowMobileData,
    int? backgroundRefreshHours,
    Set<AlertType>? enabledAlertTypes,
    double? Function()? alertMagnitudeThreshold,
    AppThemeMode? themeMode,
    AppThemeMode? lastNonObservatoryThemeMode,
  }) {
    return UserSettings(
      enabledCategories: enabledCategories ?? this.enabledCategories,
      notificationLeadMinutes:
          notificationLeadMinutes ?? this.notificationLeadMinutes,
      minimumAltitude: minimumAltitude ?? this.minimumAltitude,
      limitingMagnitude: limitingMagnitude ?? this.limitingMagnitude,
      exoplanetMaxMagnitude:
          exoplanetMaxMagnitude ?? this.exoplanetMaxMagnitude,
      useUtc: useUtc ?? this.useUtc,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      allowMobileData: allowMobileData ?? this.allowMobileData,
      backgroundRefreshHours:
          backgroundRefreshHours ?? this.backgroundRefreshHours,
      enabledAlertTypes: enabledAlertTypes ?? this.enabledAlertTypes,
      alertMagnitudeThreshold: alertMagnitudeThreshold != null
          ? alertMagnitudeThreshold()
          : this.alertMagnitudeThreshold,
      themeMode: themeMode ?? this.themeMode,
      lastNonObservatoryThemeMode:
          lastNonObservatoryThemeMode ?? this.lastNonObservatoryThemeMode,
    );
  }

  Map<String, dynamic> toJson() => {
        'enabledCategories':
            enabledCategories.map((c) => c.name).toList(),
        // Track all categories the user has seen so we can detect new ones on
        // future upgrades and auto-enable their defaults.
        '_knownCategories':
            EventCategory.values.map((c) => c.name).toList(),
        'notificationLeadMinutes': notificationLeadMinutes,
        'minimumAltitude': minimumAltitude,
        'limitingMagnitude': limitingMagnitude,
        'exoplanetMaxMagnitude': exoplanetMaxMagnitude,
        'useUtc': useUtc,
        'notificationsEnabled': notificationsEnabled,
        'allowMobileData': allowMobileData,
        'backgroundRefreshHours': backgroundRefreshHours,
        'enabledAlertTypes':
            enabledAlertTypes.map((t) => t.name).toList(),
        'alertMagnitudeThreshold': alertMagnitudeThreshold,
        'themeMode': themeMode.name,
        'lastNonObservatoryThemeMode': lastNonObservatoryThemeMode.name,
      };

  factory UserSettings.fromJson(Map<String, dynamic> json) {
    final categoryNames =
        (json['enabledCategories'] as List?)?.cast<String>() ?? [];
    final knownCategoryNames =
        (json['_knownCategories'] as List?)?.cast<String>();

    // Skip removed category names (e.g. lunarPhases).
    final validNames = EventCategory.values.map((c) => c.name).toSet();
    final categories = categoryNames
        .where((name) => validNames.contains(name))
        .map((name) => EventCategory.values.firstWhere((c) => c.name == name))
        .toSet();

    // If a category is in the current defaults but wasn't known when the user
    // last saved settings, auto-enable it (it's a newly added category).
    const defaults = UserSettings();
    if (knownCategoryNames != null) {
      for (final cat in defaults.enabledCategories) {
        if (!knownCategoryNames.contains(cat.name)) {
          categories.add(cat);
        }
      }
    } else {
      // Legacy settings saved before _knownCategories existed.
      // Categories that existed in the original defaults:
      const legacyNames = {
        'meteorShowers', 'planetRiseSet', 'issPasses',
        'eclipses', 'comets', 'asteroids',
      };
      for (final cat in defaults.enabledCategories) {
        if (!legacyNames.contains(cat.name)) {
          categories.add(cat);
        }
      }
    }

    return UserSettings(
      enabledCategories: categories,
      notificationLeadMinutes:
          (json['notificationLeadMinutes'] as List?)?.cast<int>() ??
              const [60, 15],
      minimumAltitude:
          (json['minimumAltitude'] as num?)?.toDouble() ?? 10.0,
      limitingMagnitude:
          (json['limitingMagnitude'] as num?)?.toDouble() ?? 6.0,
      exoplanetMaxMagnitude:
          (json['exoplanetMaxMagnitude'] as num?)?.toDouble() ?? 12.5,
      useUtc: (json['useUtc'] as bool?) ?? false,
      notificationsEnabled: (json['notificationsEnabled'] as bool?) ?? true,
      allowMobileData: (json['allowMobileData'] as bool?) ?? false,
      backgroundRefreshHours: (json['backgroundRefreshHours'] as int?) ?? 6,
      enabledAlertTypes: _parseAlertTypes(json),
      alertMagnitudeThreshold:
          (json['alertMagnitudeThreshold'] as num?)?.toDouble(),
      themeMode: _parseThemeMode(json['themeMode'] as String?),
      lastNonObservatoryThemeMode:
          _parseThemeMode(json['lastNonObservatoryThemeMode'] as String?),
    );
  }

  static AppThemeMode _parseThemeMode(String? name) {
    if (name == null) return AppThemeMode.system;
    return AppThemeMode.values
        .where((m) => m.name == name)
        .firstOrNull ?? AppThemeMode.system;
  }

  static Set<AlertType> _parseAlertTypes(Map<String, dynamic> json) {
    final names =
        (json['enabledAlertTypes'] as List?)?.cast<String>();
    if (names == null) {
      // First run / migration — enable all types by default.
      return Set.of(AlertType.values);
    }
    // Resolve saved names, skipping any that no longer exist (removed types).
    final result = <AlertType>{};
    final knownNames = <String>{};
    for (final n in names) {
      knownNames.add(n);
      final match = AlertType.values.where((t) => t.name == n);
      if (match.isNotEmpty) {
        result.add(match.first);
      }
    }
    // Auto-enable any alert types added after the user last saved settings.
    for (final type in const UserSettings().enabledAlertTypes) {
      if (!knownNames.contains(type.name)) {
        result.add(type);
      }
    }
    return result;
  }
}
