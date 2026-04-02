import 'dart:math';

import 'package:sweph/sweph.dart';

import '../../events/domain/astro_event.dart';
import '../../events/domain/observability_score.dart';
import '../../location/domain/geo_location.dart';
import '../../settings/domain/user_settings.dart';
import 'ephemeris_service.dart';

/// Computes an [ObservabilityScore] for an [AstroEvent] by evaluating
/// altitude, Moon interference, twilight darkness, and cloud cover.
class ObservabilityService {
  final EphemerisService _ephemeris;

  ObservabilityService(this._ephemeris);

  /// Score the given [event] from the observer's [location].
  ///
  /// [cloudCoverByHour] maps UTC-hour-truncated DateTimes to cloud-cover
  /// percentages (0–100). Pass null or empty to skip weather scoring.
  ObservabilityScore score(
    AstroEvent event,
    GeoLocation location, [
    Map<DateTime, int>? cloudCoverByHour,
  ]) {
    final dt = event.dateTimeUtc;

    return ObservabilityScore(
      altitudeScore: _scoreAltitude(event.altitudeDeg),
      moonScore: _scoreMoon(event, dt, location),
      twilightScore: _scoreTwilight(dt, location),
      cloudScore: _scoreCloud(dt, cloudCoverByHour),
    );
  }

  // ---------------------------------------------------------------------------
  // Altitude  (0–40 pts)
  // ---------------------------------------------------------------------------

  /// Piecewise linear: 0 below 0°, 10 at 10°, 30 at 45°, 40 at 90°.
  double _scoreAltitude(double? altDeg) {
    if (altDeg == null || altDeg <= 0) return 0;
    if (altDeg >= 90) return 40;
    if (altDeg <= 10) return altDeg; // 0–10 → 0–10 pts
    if (altDeg <= 45) return 10 + (altDeg - 10) / 35 * 20; // 10–45 → 10–30 pts
    return 30 + (altDeg - 45) / 45 * 10; // 45–90 → 30–40 pts
  }

  // ---------------------------------------------------------------------------
  // Moon interference  (0–30 pts, higher = less interference)
  // ---------------------------------------------------------------------------

  double _scoreMoon(AstroEvent event, DateTime dt, GeoLocation location) {
    // Moon is the target — no proximity penalty.
    if (event.category == EventCategory.eclipses ||
        event.targetName?.toLowerCase() == 'moon') {
      return 30;
    }

    final moonIllum = _ephemeris.lunarIllumination(dt);

    // Moon below horizon → no interference regardless of illumination.
    final moonPos = _ephemeris.horizontalPosition(
      HeavenlyBody.SE_MOON, dt, location,
    );
    if (moonPos.apparentAltitudeDeg < 0) return 30;

    double separationDeg;
    if (event.altitudeDeg != null && event.azimuthDeg != null) {
      // Angular distance between event position and Moon on the sky.
      separationDeg = _angularSeparation(
        event.altitudeDeg!, event.azimuthDeg!,
        moonPos.apparentAltitudeDeg, moonPos.azimuthDeg,
      );
    } else {
      // No position data — assume worst-case proximity (0°).
      separationDeg = 0;
    }

    // Interference: a bright Moon that is close hurts more.
    final proximity = (1 - (separationDeg / 60).clamp(0, 1));
    final interference = moonIllum * proximity;
    return ((1 - interference) * 30).roundToDouble();
  }

  /// Great-circle angular distance between two alt/az points in degrees.
  static double _angularSeparation(
    double alt1, double az1, double alt2, double az2,
  ) {
    final toRad = pi / 180;
    final a1 = alt1 * toRad;
    final a2 = alt2 * toRad;
    final dAz = (az2 - az1) * toRad;
    final cosD = sin(a1) * sin(a2) + cos(a1) * cos(a2) * cos(dAz);
    return acos(cosD.clamp(-1, 1)) / toRad;
  }

  // ---------------------------------------------------------------------------
  // Twilight / darkness  (0–20 pts)
  // ---------------------------------------------------------------------------

  /// Based on Sun altitude at event time.
  double _scoreTwilight(DateTime dt, GeoLocation location) {
    final sunPos = _ephemeris.horizontalPosition(
      HeavenlyBody.SE_SUN, dt, location,
    );
    final sunAlt = sunPos.apparentAltitudeDeg;

    if (sunAlt <= -18) return 20; // Astronomical night
    if (sunAlt <= -12) return 15; // Nautical twilight
    if (sunAlt <= -6) return 8; // Civil twilight
    if (sunAlt <= 0) return 3; // Below horizon but bright
    return 0; // Daytime
  }

  // ---------------------------------------------------------------------------
  // Cloud cover  (0–10 pts)
  // ---------------------------------------------------------------------------

  double _scoreCloud(DateTime dt, Map<DateTime, int>? cloudByHour) {
    if (cloudByHour == null || cloudByHour.isEmpty) return -1; // unavailable
    // Look up the nearest hour.
    final key = DateTime.utc(dt.year, dt.month, dt.day, dt.hour);
    final pct = cloudByHour[key];
    if (pct == null) return -1; // no data for this hour
    return ((1 - pct / 100) * 10).roundToDouble();
  }
}
