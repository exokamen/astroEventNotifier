import '../../../features/settings/domain/user_settings.dart';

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
  });

  /// Whether this event is in the future.
  bool get isUpcoming => dateTimeUtc.isAfter(DateTime.now().toUtc());

  /// Duration of the event, if it has an end time.
  Duration? get duration =>
      endDateTimeUtc?.difference(dateTimeUtc);
}
