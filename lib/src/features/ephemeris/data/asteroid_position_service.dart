import 'dart:math';

import 'package:sweph/sweph.dart';

import '../../location/domain/geo_location.dart';
import '../domain/minor_body.dart';
import 'ephemeris_service.dart';

// ---------------------------------------------------------------------------
// AsteroidPositionService
// ---------------------------------------------------------------------------

/// Computes geocentric positions of asteroids from Keplerian orbital elements
/// using the H-G magnitude system.
///
/// Heliocentric orbit is solved analytically (mean anomaly at epoch),
/// then converted to geocentric equatorial coordinates using the Sun's
/// position from Swiss Ephemeris.
class AsteroidPositionService {
  final EphemerisService _ephemeris;

  /// Gaussian gravitational constant (rad / day, AU, solar masses).
  static const double _k = 0.01720209895;

  /// Obliquity of the ecliptic at J2000.0 (radians).
  static const double _obliquity = 23.4392911 * pi / 180.0;

  // H-G magnitude system coefficients.
  static const double _a1 = 3.332;
  static const double _b1 = 0.631;
  static const double _a2 = 1.862;
  static const double _b2 = 1.218;

  AsteroidPositionService(this._ephemeris);

  // -----------------------------------------------------------------------
  // Public API
  // -----------------------------------------------------------------------

  /// Geocentric equatorial position and H-G magnitude of [asteroid] at [dt].
  AsteroidPosition computePosition(AsteroidElements asteroid, DateTime dt) {
    final jd = _ephemeris.dateTimeToJd(dt);

    // 1. Heliocentric ecliptic Cartesian (J2000) from orbital elements.
    final helio = _heliocentricEcliptic(asteroid, jd);

    // 2. Sun's geocentric ecliptic position.
    final sunEcl = Sweph.swe_calc_ut(
      jd,
      HeavenlyBody.SE_SUN,
      SwephFlag.SEFLG_SWIEPH,
    );
    final sR = sunEcl.distance;
    final sLon = sunEcl.longitude * pi / 180.0;
    final sLat = sunEcl.latitude * pi / 180.0;
    final sx = sR * cos(sLat) * cos(sLon);
    final sy = sR * cos(sLat) * sin(sLon);
    final sz = sR * sin(sLat);

    // 3. Geocentric ecliptic Cartesian: geo = helio + sun_geo.
    final gx = helio.x + sx;
    final gy = helio.y + sy;
    final gz = helio.z + sz;
    final geoDist = sqrt(gx * gx + gy * gy + gz * gz);

    // 4. Ecliptic → equatorial rotation (J2000 obliquity).
    final eqX = gx;
    final eqY = gy * cos(_obliquity) - gz * sin(_obliquity);
    final eqZ = gy * sin(_obliquity) + gz * cos(_obliquity);

    // 5. Cartesian → spherical RA/Dec.
    var raDeg = atan2(eqY, eqX) * 180.0 / pi;
    if (raDeg < 0) raDeg += 360.0;
    final decDeg = asin(eqZ / geoDist) * 180.0 / pi;

    // 6. Phase angle (Sun–asteroid–Earth).
    final r = helio.r;
    final delta = geoDist;
    final phaseAngle = _computePhaseAngle(r, delta, helio, sx, sy, sz);

    // 7. H-G magnitude.
    final mag = _hgMagnitude(asteroid.absoluteMag, asteroid.slopeParam, r,
        delta, phaseAngle);

    return AsteroidPosition(
      raDeg: raDeg,
      decDeg: decDeg,
      distanceAu: geoDist,
      helioDistAu: r,
      magnitude: mag,
    );
  }

  /// Convert pre-computed equatorial coordinates to horizontal (alt/az).
  HorizontalPosition horizontalFromEquatorial(
    double raDeg,
    double decDeg,
    double distAu,
    DateTime dt,
    GeoLocation location,
  ) {
    final jd = _ephemeris.dateTimeToJd(dt);
    final geo = GeoPosition(
      location.longitude,
      location.latitude,
      location.altitude,
    );

    final aa = Sweph.swe_azalt(
      jd,
      AzAltMode.SE_EQU2HOR,
      geo,
      1013.25,
      15.0,
      Coordinates(raDeg, decDeg, distAu),
    );

    return HorizontalPosition(
      azimuthDeg: (aa.azimuth + 180.0) % 360.0,
      altitudeDeg: aa.trueAltitude,
      apparentAltitudeDeg: aa.apparentAltitude,
    );
  }

  // -----------------------------------------------------------------------
  // Keplerian orbit solver
  // -----------------------------------------------------------------------

  _HelioXYZ _heliocentricEcliptic(AsteroidElements a, double jd) {
    final dtDays = jd - a.epochJd;
    final e = a.eccentricity;
    final aAxis = a.semiMajorAxis;

    // Mean motion (rad/day).
    final n = _k / pow(aAxis, 1.5);

    // Mean anomaly at jd.
    var M = (a.meanAnomalyDeg * pi / 180.0) + n * dtDays;
    M = M % (2 * pi);
    if (M < 0) M += 2 * pi;

    // Solve Kepler's equation for eccentric anomaly E.
    final E = _solveKeplerElliptic(M, e);

    // True anomaly.
    final v = 2.0 * atan2(
      sqrt(1.0 + e) * sin(E / 2.0),
      sqrt(1.0 - e) * cos(E / 2.0),
    );

    // Heliocentric distance.
    final r = aAxis * (1.0 - e * cos(E));

    // Rotate from orbital plane → J2000 ecliptic.
    final wRad = a.argPerihelion * pi / 180.0;
    final iRad = a.inclination * pi / 180.0;
    final oRad = a.ascNode * pi / 180.0;

    final xp = r * cos(v);
    final yp = r * sin(v);

    final cosW = cos(wRad), sinW = sin(wRad);
    final cosI = cos(iRad), sinI = sin(iRad);
    final cosO = cos(oRad), sinO = sin(oRad);

    final x = (cosO * cosW - sinO * sinW * cosI) * xp +
        (-cosO * sinW - sinO * cosW * cosI) * yp;
    final y = (sinO * cosW + cosO * sinW * cosI) * xp +
        (-sinO * sinW + cosO * cosW * cosI) * yp;
    final z = (sinW * sinI) * xp + (cosW * sinI) * yp;

    return _HelioXYZ(x: x, y: y, z: z, r: r);
  }

  /// Newton-Raphson for Kepler's equation: M = E − e·sin(E).
  double _solveKeplerElliptic(double M, double e) {
    var E = M + e * sin(M);
    for (var i = 0; i < 30; i++) {
      final dE = (M - E + e * sin(E)) / (1.0 - e * cos(E));
      E += dE;
      if (dE.abs() < 1e-12) break;
    }
    return E;
  }

  // -----------------------------------------------------------------------
  // H-G magnitude system
  // -----------------------------------------------------------------------

  /// Compute the phase angle α between Sun, asteroid, and Earth.
  double _computePhaseAngle(double r, double delta, _HelioXYZ helio,
      double sx, double sy, double sz) {
    // Earth's heliocentric position = –Sun's geocentric position.
    final ex = -sx;
    final ey = -sy;
    final ez = -sz;

    // Vector from asteroid to Earth.
    final aeX = ex - helio.x;
    final aeY = ey - helio.y;
    final aeZ = ez - helio.z;

    // Vector from asteroid to Sun (= −helio).
    final asX = -helio.x;
    final asY = -helio.y;
    final asZ = -helio.z;

    final dot = aeX * asX + aeY * asY + aeZ * asZ;
    final magAE = sqrt(aeX * aeX + aeY * aeY + aeZ * aeZ);
    final magAS = r;

    if (magAE < 1e-15 || magAS < 1e-15) return 0.0;

    var cosAlpha = dot / (magAE * magAS);
    cosAlpha = cosAlpha.clamp(-1.0, 1.0);
    return acos(cosAlpha);
  }

  /// H-G asteroid magnitude system.
  ///
  /// V = H + 5·log₁₀(r·Δ) − 2.5·log₁₀((1−G)·Φ₁(α) + G·Φ₂(α))
  ///
  /// where Φᵢ(α) = exp(−Aᵢ·tan^Bᵢ(α/2)).
  double _hgMagnitude(double H, double G, double r, double delta, double alpha) {
    final halfAlpha = alpha / 2.0;
    final tanHalf = tan(halfAlpha).abs();

    // Guard against extreme phase angles (α → π).
    if (tanHalf > 1e6) {
      return H + 5.0 * log(r * delta) / ln10 + 10.0;
    }

    final phi1 = exp(-_a1 * pow(tanHalf, _b1));
    final phi2 = exp(-_a2 * pow(tanHalf, _b2));

    final combined = (1.0 - G) * phi1 + G * phi2;
    if (combined <= 0) {
      return H + 5.0 * log(r * delta) / ln10 + 10.0;
    }

    return H + 5.0 * log(r * delta) / ln10 - 2.5 * log(combined) / ln10;
  }
}

// ---------------------------------------------------------------------------
// Internal result type
// ---------------------------------------------------------------------------

class _HelioXYZ {
  final double x, y, z, r;
  const _HelioXYZ({
    required this.x,
    required this.y,
    required this.z,
    required this.r,
  });
}
