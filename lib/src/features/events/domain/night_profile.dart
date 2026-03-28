/// A single altitude sample at a specific time.
class AltitudePoint {
  final DateTime timeUtc;
  final double altitudeDeg;

  const AltitudePoint(this.timeUtc, this.altitudeDeg);
}

/// Full overnight altitude profile for an object plus context (Moon, Sun
/// twilight boundaries) needed to render the observability graph.
class NightProfile {
  /// Object altitude sampled every ~10 min over the night window.
  final List<AltitudePoint> objectPoints;

  /// Moon altitude sampled on the same time grid.
  final List<AltitudePoint> moonPoints;

  /// Sun altitude sampled on the same time grid (for twilight shading).
  final List<AltitudePoint> sunPoints;

  /// Sunset / sunrise (Sun crosses 0°).
  final DateTime sunset;
  final DateTime sunrise;

  /// Index into [objectPoints] closest to event start.
  final int eventStartIdx;

  /// Index closest to event midpoint (or the sole event moment).
  final int eventMidIdx;

  /// Index closest to event end (same as start for instantaneous events).
  final int eventEndIdx;

  /// Moon illumination fraction 0.0–1.0 at event time.
  final double moonIllumination;

  const NightProfile({
    required this.objectPoints,
    required this.moonPoints,
    required this.sunPoints,
    required this.sunset,
    required this.sunrise,
    required this.eventStartIdx,
    required this.eventMidIdx,
    required this.eventEndIdx,
    required this.moonIllumination,
  });
}
