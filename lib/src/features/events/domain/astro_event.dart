import '../../../features/settings/domain/user_settings.dart';
import 'observability_score.dart';

/// Base model for all astronomical events displayed in the app.
class AstroEvent {
  /// Unique identifier for the event.
  final String id;

  /// Human-readable title.
  final String title;

  /// Longer description.
  final String description;

  /// Which category this event belongs to.
  final EventCategory category;

  /// When the event occurs (UTC).
  final DateTime dateTimeUtc;

  /// Optional: event end time for duration-based events (e.g., eclipses).
  final DateTime? endDateTimeUtc;

  /// Optional: altitude in degrees above horizon at peak, from the user's
  /// location. Null if not yet computed or not applicable.
  final double? altitudeDeg;

  /// Optional: azimuth in degrees (0=N, 90=E) at peak.
  final double? azimuthDeg;

  /// Optional: apparent magnitude.
  final double? magnitude;

  /// Optional: right ascension in degrees at event time.
  final double? raDeg;

  /// Optional: declination in degrees at event time.
  final double? decDeg;

  /// Optional: short object name shown on the finder chart (e.g. "HD 209458",
  /// "Jupiter", "Mira"). Falls back to [title] when null.
  final String? targetName;

  /// Optional: spectral type of the host star (e.g. "G0V", "M5e-M9e").
  final String? spectralType;

  /// Observability quality score, computed from altitude, Moon proximity,
  /// twilight phase, and cloud cover. Null until scoring runs.
  final ObservabilityScore? observabilityScore;

  /// Optional feature-specific data (e.g. exoplanet transit parameters).
  final Map<String, dynamic>? extraData;

  const AstroEvent({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.dateTimeUtc,
    this.endDateTimeUtc,
    this.altitudeDeg,
    this.azimuthDeg,
    this.magnitude,
    this.raDeg,
    this.decDeg,
    this.targetName,
    this.spectralType,
    this.observabilityScore,
    this.extraData,
  });

  /// Whether this event is in the future.
  bool get isUpcoming => dateTimeUtc.isAfter(DateTime.now().toUtc());

  /// Whether this event is currently in progress (started but not yet ended).
  bool get isInProgress {
    if (endDateTimeUtc == null) return false;
    final now = DateTime.now().toUtc();
    return !dateTimeUtc.isAfter(now) && endDateTimeUtc!.isAfter(now);
  }

  /// Whether this event has already ended (or, for instant events, is in the
  /// past).
  bool get isPast {
    final now = DateTime.now().toUtc();
    if (endDateTimeUtc != null) return !endDateTimeUtc!.isAfter(now);
    return !dateTimeUtc.isAfter(now);
  }

  /// Duration of the event, if it has an end time.
  Duration? get duration => endDateTimeUtc?.difference(dateTimeUtc);

  /// Returns a copy with the given fields replaced.
  AstroEvent copyWith({ObservabilityScore? observabilityScore}) {
    return AstroEvent(
      id: id,
      title: title,
      description: description,
      category: category,
      dateTimeUtc: dateTimeUtc,
      endDateTimeUtc: endDateTimeUtc,
      altitudeDeg: altitudeDeg,
      azimuthDeg: azimuthDeg,
      magnitude: magnitude,
      raDeg: raDeg,
      decDeg: decDeg,
      targetName: targetName,
      spectralType: spectralType,
      observabilityScore: observabilityScore ?? this.observabilityScore,
      extraData: extraData,
    );
  }

  // ---------------------------------------------------------------------------
  // JSON serialization (used for Hive event cache & background worker)
  // ---------------------------------------------------------------------------

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'category': category.name,
        'dateTimeUtc': dateTimeUtc.toIso8601String(),
        if (endDateTimeUtc != null)
          'endDateTimeUtc': endDateTimeUtc!.toIso8601String(),
        if (altitudeDeg != null) 'altitudeDeg': altitudeDeg,
        if (azimuthDeg != null) 'azimuthDeg': azimuthDeg,
        if (magnitude != null) 'magnitude': magnitude,
        if (raDeg != null) 'raDeg': raDeg,
        if (decDeg != null) 'decDeg': decDeg,
        if (targetName != null) 'targetName': targetName,
        if (spectralType != null) 'spectralType': spectralType,
        if (extraData != null) 'extraData': extraData,
      };

  factory AstroEvent.fromJson(Map<String, dynamic> json) {
    return AstroEvent(
      id: json['id'] as String,
      title: json['title'] as String,
      description: json['description'] as String,
      category: EventCategory.values.firstWhere(
        (c) => c.name == json['category'],
        orElse: () => EventCategory.customTargets,
      ),
      dateTimeUtc: DateTime.parse(json['dateTimeUtc'] as String),
      endDateTimeUtc: json['endDateTimeUtc'] != null
          ? DateTime.parse(json['endDateTimeUtc'] as String)
          : null,
      altitudeDeg: (json['altitudeDeg'] as num?)?.toDouble(),
      azimuthDeg: (json['azimuthDeg'] as num?)?.toDouble(),
      magnitude: (json['magnitude'] as num?)?.toDouble(),
      raDeg: (json['raDeg'] as num?)?.toDouble(),
      decDeg: (json['decDeg'] as num?)?.toDouble(),
      targetName: json['targetName'] as String?,
      spectralType: json['spectralType'] as String?,
      extraData: json['extraData'] != null
          ? Map<String, dynamic>.from(json['extraData'] as Map)
          : null,
    );
  }
}
