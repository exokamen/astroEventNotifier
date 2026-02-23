import 'dart:math';

import 'package:sweph/sweph.dart';

import '../../location/domain/geo_location.dart';
import '../domain/minor_body.dart';
import 'ephemeris_service.dart';

// ---------------------------------------------------------------------------
// Hyperbolic trig (not in dart:math)
// ---------------------------------------------------------------------------

double _sinh(double x) => (exp(x) - exp(-x)) / 2.0;
double _cosh(double x) => (exp(x) + exp(-x)) / 2.0;

// ---------------------------------------------------------------------------
// CometPositionService
// ---------------------------------------------------------------------------

/// Computes geocentric positions of comets from Keplerian orbital elements.
///
/// Heliocentric orbit is solved analytically (elliptic, near-parabolic, or
/// hyperbolic), then converted to geocentric equatorial coordinates using
/// the Sun's position from Swiss Ephemeris.
class CometPositionService {
  final EphemerisService _ephemeris;

  /// Gaussian gravitational constant (rad / day, AU, solar masses).
  static const double _k = 0.01720209895;

  /// Obliquity of the ecliptic at J2000.0 (radians).
  static const double _obliquity = 23.4392911 * pi / 180.0;

  CometPositionService(this._ephemeris);

  // -----------------------------------------------------------------------
  // Public API
  // -----------------------------------------------------------------------

  /// Geocentric equatorial position and estimated magnitude of [comet] at [dt].
  CometPosition computePosition(CometElements comet, DateTime dt) {
    final jd = _ephemeris.dateTimeToJd(dt);

    // 1. Heliocentric ecliptic Cartesian (J2000) from orbital elements.
    final helio = _heliocentricEcliptic(comet, jd);

    // 2. Sun's geocentric ecliptic position (of-date, ~0.4° frame offset
    //    from J2000 – acceptable for our precision targets).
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

    // 3. Geocentric ecliptic Cartesian: geo = helio + sun_geo
    //    (because Earth_helio = –Sun_geo).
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

    // 6. Comet total magnitude: m = H + 5·log₁₀(Δ) + 2.5·k·log₁₀(r).
    final mag = comet.absoluteMag +
        5.0 * log(geoDist) / ln10 +
        2.5 * comet.slopeParam * log(helio.r) / ln10;

    return CometPosition(
      raDeg: raDeg,
      decDeg: decDeg,
      distanceAu: geoDist,
      helioDistAu: helio.r,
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

  _HelioXYZ _heliocentricEcliptic(CometElements c, double jd) {
    final dt = jd - c.perihelionJd; // days since perihelion
    final e = c.eccentricity;

    double v; // true anomaly (rad)
    double r; // heliocentric distance (AU)

    if (e < 0.99) {
      // ---- Elliptical orbit ----
      final a = c.perihelionDist / (1.0 - e);
      final n = _k / pow(a, 1.5); // mean motion (rad/day)
      var M = n * dt;
      M = M % (2 * pi);
      if (M < 0) M += 2 * pi;

      final E = _solveKeplerElliptic(M, e);
      v = 2.0 * atan2(
        sqrt(1.0 + e) * sin(E / 2.0),
        sqrt(1.0 - e) * cos(E / 2.0),
      );
      r = a * (1.0 - e * cos(E));
    } else if (e > 1.01) {
      // ---- Hyperbolic orbit ----
      final a = c.perihelionDist / (e - 1.0); // |a|
      final n = _k / pow(a, 1.5);
      final M = n * dt;

      final H = _solveKeplerHyperbolic(M, e);
      v = 2.0 * atan2(
        sqrt(e + 1.0) * _sinh(H / 2.0),
        sqrt(e - 1.0) * _cosh(H / 2.0),
      );
      r = a * (e * _cosh(H) - 1.0);
    } else {
      // ---- Near-parabolic (0.99 ≤ e ≤ 1.01) ----
      final q = c.perihelionDist;
      final W = sqrt(2.0) * _k / pow(q, 1.5) * dt;
      final D = _solveBarker(W);

      v = 2.0 * atan(D);
      r = q * (1.0 + D * D);
    }

    // Rotate from orbital plane → J2000 ecliptic.
    final wRad = c.argPerihelion * pi / 180.0;
    final iRad = c.inclination * pi / 180.0;
    final oRad = c.ascNode * pi / 180.0;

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

  // -----------------------------------------------------------------------
  // Equation solvers
  // -----------------------------------------------------------------------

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

  /// Newton-Raphson for the hyperbolic Kepler equation: M = e·sinh(H) − H.
  double _solveKeplerHyperbolic(double M, double e) {
    var H = M.abs() < 1.0 ? M : M.sign * log(2.0 * M.abs() / e + 1.8);
    for (var i = 0; i < 30; i++) {
      final dH = (M - e * _sinh(H) + H) / (e * _cosh(H) - 1.0);
      H += dH;
      if (dH.abs() < 1e-12) break;
    }
    return H;
  }

  /// Newton-Raphson for Barker's equation: D + D³/3 = W.
  double _solveBarker(double W) {
    var D = W;
    for (var i = 0; i < 30; i++) {
      final f = D + D * D * D / 3.0 - W;
      final fp = 1.0 + D * D;
      final dD = -f / fp;
      D += dD;
      if (dD.abs() < 1e-12) break;
    }
    return D;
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
