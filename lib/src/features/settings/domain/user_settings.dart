/// Categories of astronomical events the user can subscribe to.
enum EventCategory {
  lunarPhases('Lunar Phases', 'Moon phases and key lunar events'),
  meteorShowers('Meteor Showers', 'Peak dates for meteor showers'),
  planetRiseSet('Planet Rise/Set', 'Planet rise, set, and transit times'),
  issPasses('ISS Passes', 'Visible International Space Station passes'),
  eclipses('Eclipses', 'Solar and lunar eclipses'),
  comets('Comets', 'Bright and newly-discovered comets'),
  asteroids('Asteroids', 'Bright and near-Earth asteroids'),
  exoplanetTransits('Exoplanet Transits', 'Known exoplanet transit events'),
  solarFlares('Solar Flares', 'X-class solar flares and space weather'),
  transients('Transients', 'Supernovae, GRBs, and other transient events');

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

  /// Whether to display times in UTC (true) or local / daylight-saving time.
  final bool useUtc;

  const UserSettings({
    this.enabledCategories = const {
      EventCategory.lunarPhases,
      EventCategory.meteorShowers,
      EventCategory.planetRiseSet,
      EventCategory.issPasses,
      EventCategory.eclipses,
    },
    this.notificationLeadMinutes = const [60, 15],
    this.minimumAltitude = 10.0,
    this.limitingMagnitude = 6.0,
    this.useUtc = false,
  });

  UserSettings copyWith({
    Set<EventCategory>? enabledCategories,
    List<int>? notificationLeadMinutes,
    double? minimumAltitude,
    double? limitingMagnitude,
    bool? useUtc,
  }) {
    return UserSettings(
      enabledCategories: enabledCategories ?? this.enabledCategories,
      notificationLeadMinutes:
          notificationLeadMinutes ?? this.notificationLeadMinutes,
      minimumAltitude: minimumAltitude ?? this.minimumAltitude,
      limitingMagnitude: limitingMagnitude ?? this.limitingMagnitude,
      useUtc: useUtc ?? this.useUtc,
    );
  }

  Map<String, dynamic> toJson() => {
        'enabledCategories':
            enabledCategories.map((c) => c.name).toList(),
        'notificationLeadMinutes': notificationLeadMinutes,
        'minimumAltitude': minimumAltitude,
        'limitingMagnitude': limitingMagnitude,
        'useUtc': useUtc,
      };

  factory UserSettings.fromJson(Map<String, dynamic> json) {
    final categoryNames =
        (json['enabledCategories'] as List?)?.cast<String>() ?? [];
    return UserSettings(
      enabledCategories: categoryNames
          .map((name) => EventCategory.values.firstWhere(
                (c) => c.name == name,
                orElse: () => EventCategory.lunarPhases,
              ))
          .toSet(),
      notificationLeadMinutes:
          (json['notificationLeadMinutes'] as List?)?.cast<int>() ??
              const [60, 15],
      minimumAltitude:
          (json['minimumAltitude'] as num?)?.toDouble() ?? 10.0,
      limitingMagnitude:
          (json['limitingMagnitude'] as num?)?.toDouble() ?? 6.0,
      useUtc: (json['useUtc'] as bool?) ?? false,
    );
  }
}
