import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sweph/sweph.dart';

import '../../ephemeris/application/ephemeris_provider.dart';
import '../../ephemeris/data/ephemeris_service.dart';
import '../../location/application/location_provider.dart';
import '../../location/domain/geo_location.dart';
import '../domain/astro_event.dart';
import '../domain/night_profile.dart';

/// Sampling interval for the altitude curve.
const _step = Duration(minutes: 10);

/// Computes a [NightProfile] for [event] at the user's current location.
///
/// Works for:
/// - Planets / Sun / Moon (via [HeavenlyBody] mapping)
/// - Any event with known RA/Dec (exoplanet transits, variable stars,
///   comets, asteroids) — uses fixed-coordinate altitude computation.
///
/// Returns `null` only when location / ephemeris data is unavailable or the
/// event has no position data at all.
final nightProfileProvider =
    FutureProvider.family<NightProfile?, AstroEvent>((ref, event) async {
  // Wait for ephemeris.
  final initState = ref.watch(ephemerisInitProvider);
  if (!initState.hasValue) return null;

  final locState = ref.watch(locationProvider);
  final location = locState.value;
  if (location == null) return null;

  final body = _resolveBody(event);

  // Fallback: use fixed RA/Dec if no HeavenlyBody mapping.
  if (body == null) {
    if (event.raDeg == null || event.decDeg == null) return null;
    final service = ref.read(ephemerisServiceProvider);
    return _computeProfileFromRaDec(
        service, event.raDeg!, event.decDeg!, event, location);
  }

  final service = ref.read(ephemerisServiceProvider);
  return _computeProfile(service, body, event, location);
});

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

NightProfile _computeProfile(
  EphemerisService service,
  HeavenlyBody body,
  AstroEvent event,
  GeoLocation location,
) {
  // 1. Find the surrounding night: sunset before event, sunrise after event.
  final eventTime = event.dateTimeUtc;

  // Search for the most recent sunset before eventTime (start searching from
  // noon the same day).
  final noonBefore =
      DateTime.utc(eventTime.year, eventTime.month, eventTime.day, 12);
  final sunRst = service.riseSetTransit(
    HeavenlyBody.SE_SUN,
    noonBefore,
    location,
  );

  // Sunset: use the computed set time, falling back to noon if null
  // (polar regions).
  DateTime sunset = sunRst.set ?? noonBefore;
  // If sunset is after the event, look at the previous day.
  if (sunset.isAfter(eventTime)) {
    final prev = service.riseSetTransit(
      HeavenlyBody.SE_SUN,
      noonBefore.subtract(const Duration(days: 1)),
      location,
    );
    sunset = prev.set ?? noonBefore.subtract(const Duration(hours: 6));
  }

  // Sunrise after sunset.
  final sunRstAfter = service.riseSetTransit(
    HeavenlyBody.SE_SUN,
    sunset.add(const Duration(hours: 1)),
    location,
  );
  final sunrise =
      sunRstAfter.rise ?? sunset.add(const Duration(hours: 12));

  // 2. Define the plot window: sunset−30min → sunrise+30min.
  final windowStart = sunset.subtract(const Duration(minutes: 30));
  final windowEnd = sunrise.add(const Duration(minutes: 30));

  // 3. Sample altitudes.
  final objectPoints = <AltitudePoint>[];
  final moonPoints = <AltitudePoint>[];
  final sunPoints = <AltitudePoint>[];

  for (var t = windowStart;
      !t.isAfter(windowEnd);
      t = t.add(_step)) {
    final objPos = service.horizontalPosition(body, t, location);
    objectPoints.add(AltitudePoint(t, objPos.apparentAltitudeDeg));

    final moonPos = service.horizontalPosition(
        HeavenlyBody.SE_MOON, t, location);
    moonPoints.add(AltitudePoint(t, moonPos.apparentAltitudeDeg));

    final sunPos = service.horizontalPosition(
        HeavenlyBody.SE_SUN, t, location);
    sunPoints.add(AltitudePoint(t, sunPos.apparentAltitudeDeg));
  }

  // 4. Find event marker indices (closest sample to event times).
  final startTime = event.dateTimeUtc;
  final endTime = event.endDateTimeUtc ?? event.dateTimeUtc;
  final midTime = startTime
      .add(Duration(milliseconds: endTime.difference(startTime).inMilliseconds ~/ 2));

  int closestIdx(DateTime target) {
    var best = 0;
    var bestDiff = objectPoints[0].timeUtc.difference(target).abs();
    for (var i = 1; i < objectPoints.length; i++) {
      final diff = objectPoints[i].timeUtc.difference(target).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        best = i;
      }
    }
    return best;
  }

  // 5. Moon illumination at event time.
  final moonIllum = service.lunarIllumination(event.dateTimeUtc);

  return NightProfile(
    objectPoints: objectPoints,
    moonPoints: moonPoints,
    sunPoints: sunPoints,
    sunset: sunset,
    sunrise: sunrise,
    eventStartIdx: closestIdx(startTime),
    eventMidIdx: closestIdx(midTime),
    eventEndIdx: closestIdx(endTime),
    moonIllumination: moonIllum,
  );
}

/// Compute a [NightProfile] for a fixed RA/Dec target (exoplanet host star,
/// variable star, comet, asteroid, etc.).
NightProfile _computeProfileFromRaDec(
  EphemerisService service,
  double raDeg,
  double decDeg,
  AstroEvent event,
  GeoLocation location,
) {
  final eventTime = event.dateTimeUtc;

  // Night window — same logic as _computeProfile.
  final noonBefore =
      DateTime.utc(eventTime.year, eventTime.month, eventTime.day, 12);
  final sunRst = service.riseSetTransit(
    HeavenlyBody.SE_SUN,
    noonBefore,
    location,
  );

  DateTime sunset = sunRst.set ?? noonBefore;
  if (sunset.isAfter(eventTime)) {
    final prev = service.riseSetTransit(
      HeavenlyBody.SE_SUN,
      noonBefore.subtract(const Duration(days: 1)),
      location,
    );
    sunset = prev.set ?? noonBefore.subtract(const Duration(hours: 6));
  }

  final sunRstAfter = service.riseSetTransit(
    HeavenlyBody.SE_SUN,
    sunset.add(const Duration(hours: 1)),
    location,
  );
  final sunrise =
      sunRstAfter.rise ?? sunset.add(const Duration(hours: 12));

  final windowStart = sunset.subtract(const Duration(minutes: 30));
  final windowEnd = sunrise.add(const Duration(minutes: 30));

  final objectPoints = <AltitudePoint>[];
  final moonPoints = <AltitudePoint>[];
  final sunPoints = <AltitudePoint>[];

  for (var t = windowStart; !t.isAfter(windowEnd); t = t.add(_step)) {
    final objPos =
        service.horizontalPositionFromRaDec(raDeg, decDeg, t, location);
    objectPoints.add(AltitudePoint(t, objPos.apparentAltitudeDeg));

    final moonPos =
        service.horizontalPosition(HeavenlyBody.SE_MOON, t, location);
    moonPoints.add(AltitudePoint(t, moonPos.apparentAltitudeDeg));

    final sunPos =
        service.horizontalPosition(HeavenlyBody.SE_SUN, t, location);
    sunPoints.add(AltitudePoint(t, sunPos.apparentAltitudeDeg));
  }

  final startTime = event.dateTimeUtc;
  final endTime = event.endDateTimeUtc ?? event.dateTimeUtc;
  final midTime = startTime.add(
      Duration(milliseconds: endTime.difference(startTime).inMilliseconds ~/ 2));

  int closestIdx(DateTime target) {
    var best = 0;
    var bestDiff = objectPoints[0].timeUtc.difference(target).abs();
    for (var i = 1; i < objectPoints.length; i++) {
      final diff = objectPoints[i].timeUtc.difference(target).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        best = i;
      }
    }
    return best;
  }

  final moonIllum = service.lunarIllumination(event.dateTimeUtc);

  return NightProfile(
    objectPoints: objectPoints,
    moonPoints: moonPoints,
    sunPoints: sunPoints,
    sunset: sunset,
    sunrise: sunrise,
    eventStartIdx: closestIdx(startTime),
    eventMidIdx: closestIdx(midTime),
    eventEndIdx: closestIdx(endTime),
    moonIllumination: moonIllum,
  );
}

/// Map an event's target name to a [HeavenlyBody].
///
/// Returns `null` for event types that cannot be tracked via the
/// planetary ephemeris (ISS, meteor showers, comets, asteroids,
/// exoplanet transits, variable stars).
HeavenlyBody? _resolveBody(AstroEvent event) {
  final name = (event.targetName ?? event.title).toLowerCase();
  for (final entry in EphemerisService.planetNames.entries) {
    if (name.contains(entry.value.toLowerCase())) return entry.key;
  }
  return null;
}
