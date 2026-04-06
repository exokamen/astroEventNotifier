import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sweph/sweph.dart';

import '../../location/domain/geo_location.dart';

// ---------------------------------------------------------------------------
// Result types
// ---------------------------------------------------------------------------

/// Horizontal (alt/az) position of a celestial body.
class HorizontalPosition {
  /// Azimuth in degrees, navigation convention (0 = North, 90 = East).
  final double azimuthDeg;

  /// True geometric altitude in degrees above the horizon.
  final double altitudeDeg;

  /// Apparent altitude (refraction-corrected) in degrees.
  final double apparentAltitudeDeg;

  const HorizontalPosition({
    required this.azimuthDeg,
    required this.altitudeDeg,
    required this.apparentAltitudeDeg,
  });
}

/// Rise / set / upper-meridian transit times of a celestial body.
class RiseSetTransitTimes {
  final DateTime? rise;
  final DateTime? set;
  final DateTime? transit;

  const RiseSetTransitTimes({this.rise, this.set, this.transit});
}

/// Moon position and phase data for rendering on a finder chart.
class MoonChartData {
  final double raDeg;
  final double decDeg;
  final double illumination; // 0–1
  final double angularDiameterDeg;
  /// Position angle of the bright limb in degrees (from celestial N through E).
  final double brightLimbPositionAngleDeg;

  const MoonChartData({
    required this.raDeg,
    required this.decDeg,
    required this.illumination,
    required this.angularDiameterDeg,
    required this.brightLimbPositionAngleDeg,
  });
}

/// Principal lunar phases.
enum LunarPhaseType {
  newMoon('New Moon'),
  firstQuarter('First Quarter'),
  fullMoon('Full Moon'),
  lastQuarter('Last Quarter');

  final String displayName;
  const LunarPhaseType(this.displayName);
}

/// A single predicted lunar-phase event.
class LunarPhaseEvent {
  final LunarPhaseType type;
  final DateTime dateTimeUtc;
  final double illumination;

  const LunarPhaseEvent({
    required this.type,
    required this.dateTimeUtc,
    required this.illumination,
  });
}

/// Asset loader backed by Flutter's rootBundle.
class _RootBundleLoader with AssetLoader {
  @override
  Future<Uint8List> load(String assetPath) async {
    return (await rootBundle.load(assetPath)).buffer.asUint8List();
  }
}

// ---------------------------------------------------------------------------
// EphemerisService
// ---------------------------------------------------------------------------

/// Wrapper around the `sweph` package (Swiss Ephemeris) for astronomical
/// computations.
///
/// Call [initialize] once at app startup before any computation.
class EphemerisService {
  bool _initialized = false;

  /// Standard atmospheric pressure (mbar) for refraction.
  static const double _atmPress = 1013.25;

  /// Standard temperature (°C) for refraction.
  static const double _atmTemp = 15.0;

  /// Planets the app tracks for rise/set/transit & visibility.
  static const List<HeavenlyBody> trackedPlanets = [
    HeavenlyBody.SE_SUN,
    HeavenlyBody.SE_MOON,
    HeavenlyBody.SE_MERCURY,
    HeavenlyBody.SE_VENUS,
    HeavenlyBody.SE_MARS,
    HeavenlyBody.SE_JUPITER,
    HeavenlyBody.SE_SATURN,
    HeavenlyBody.SE_URANUS,
    HeavenlyBody.SE_NEPTUNE,
  ];

  /// Human-readable names for tracked bodies.
  static final Map<HeavenlyBody, String> planetNames = {
    HeavenlyBody.SE_SUN: 'Sun',
    HeavenlyBody.SE_MOON: 'Moon',
    HeavenlyBody.SE_MERCURY: 'Mercury',
    HeavenlyBody.SE_VENUS: 'Venus',
    HeavenlyBody.SE_MARS: 'Mars',
    HeavenlyBody.SE_JUPITER: 'Jupiter',
    HeavenlyBody.SE_SATURN: 'Saturn',
    HeavenlyBody.SE_URANUS: 'Uranus',
    HeavenlyBody.SE_NEPTUNE: 'Neptune',
  };

  // -----------------------------------------------------------------------
  // Initialisation
  // -----------------------------------------------------------------------

  /// Load bundled ephemeris data and initialise sweph.
  Future<void> initialize() async {
    if (_initialized) return;

    final supportDir = await getApplicationSupportDirectory();
    final epheFilesPath = '${supportDir.path}/ephe_files';

    await Sweph.init(
      epheAssets: const [
        'packages/sweph/assets/ephe/sepl_18.se1',
        'packages/sweph/assets/ephe/semo_18.se1',
        'packages/sweph/assets/ephe/seas_18.se1',
      ],
      epheFilesPath: epheFilesPath,
      assetLoader: _RootBundleLoader(),
    );

    _initialized = true;
  }

  // -----------------------------------------------------------------------
  // Julian Day helpers
  // -----------------------------------------------------------------------

  /// Convert a [DateTime] (UTC) to Julian Day (UT).
  double dateTimeToJd(DateTime dt) {
    final hour = dt.hour +
        dt.minute / 60.0 +
        dt.second / 3600.0 +
        dt.millisecond / 3600000.0;
    return Sweph.swe_julday(
      dt.year,
      dt.month,
      dt.day,
      hour,
      CalendarType.SE_GREG_CAL,
    );
  }

  /// Convert a Julian Day (UT) to [DateTime] (UTC).
  ///
  /// `Sweph.swe_revjul` already returns a fully precise UTC [DateTime]
  /// (hours, minutes, seconds, milliseconds, microseconds).
  DateTime jdToDateTime(double jd) {
    return Sweph.swe_revjul(jd, CalendarType.SE_GREG_CAL);
  }

  // -----------------------------------------------------------------------
  // Positions
  // -----------------------------------------------------------------------

  /// Ecliptic coordinates (lon, lat, distance) for [body] at [dt].
  CoordinatesWithSpeed eclipticPosition(HeavenlyBody body, DateTime dt) {
    _assertInit();
    return Sweph.swe_calc_ut(dateTimeToJd(dt), body, SwephFlag.SEFLG_SWIEPH);
  }

  /// Equatorial coordinates (RA, Dec, distance) for [body] at [dt].
  CoordinatesWithSpeed equatorialPosition(HeavenlyBody body, DateTime dt) {
    _assertInit();
    return Sweph.swe_calc_ut(
      dateTimeToJd(dt),
      body,
      SwephFlag.SEFLG_SWIEPH | SwephFlag.SEFLG_EQUATORIAL,
    );
  }

  /// Horizontal (alt / az) position of [body] at [dt] from [location].
  HorizontalPosition horizontalPosition(
    HeavenlyBody body,
    DateTime dt,
    GeoLocation location,
  ) {
    _assertInit();
    final jd = dateTimeToJd(dt);

    // Equatorial coords needed by swe_azalt in EQU2HOR mode.
    final eq = Sweph.swe_calc_ut(
      jd,
      body,
      SwephFlag.SEFLG_SWIEPH | SwephFlag.SEFLG_EQUATORIAL,
    );

    final geoPos = GeoPosition(
      location.longitude,
      location.latitude,
      location.altitude,
    );

    final aa = Sweph.swe_azalt(
      jd,
      AzAltMode.SE_EQU2HOR,
      geoPos,
      _atmPress,
      _atmTemp,
      Coordinates(eq.longitude, eq.latitude, eq.distance),
    );

    return HorizontalPosition(
      azimuthDeg: _toNavAz(aa.azimuth),
      altitudeDeg: aa.trueAltitude,
      apparentAltitudeDeg: aa.apparentAltitude,
    );
  }

  /// Horizontal (alt / az) position of a fixed RA/Dec target at [dt] from
  /// [location].  Useful for objects without a [HeavenlyBody] entry
  /// (exoplanet host stars, variable stars, etc.).
  HorizontalPosition horizontalPositionFromRaDec(
    double raDeg,
    double decDeg,
    DateTime dt,
    GeoLocation location,
  ) {
    _assertInit();
    final jd = dateTimeToJd(dt);
    final geoPos = GeoPosition(
      location.longitude,
      location.latitude,
      location.altitude,
    );
    final aa = Sweph.swe_azalt(
      jd,
      AzAltMode.SE_EQU2HOR,
      geoPos,
      _atmPress,
      _atmTemp,
      Coordinates(raDeg, decDeg, 1.0),
    );
    return HorizontalPosition(
      azimuthDeg: _toNavAz(aa.azimuth),
      altitudeDeg: aa.trueAltitude,
      apparentAltitudeDeg: aa.apparentAltitude,
    );
  }

  /// Convert horizontal (az, alt) to equatorial (RA, Dec) at [dt] from
  /// [location].  Azimuth is in navigation convention (0 = N, 90 = E).
  ({double raDeg, double decDeg}) equatorialFromHorizontal(
    double azimuthDeg,
    double altitudeDeg,
    DateTime dt,
    GeoLocation location,
  ) {
    _assertInit();
    final jd = dateTimeToJd(dt);
    final geoPos = GeoPosition(
      location.longitude,
      location.latitude,
      location.altitude,
    );
    // sweph uses South = 0° azimuth convention.
    final swAz = (azimuthDeg - 180.0) % 360.0;
    final result = Sweph.swe_azalt_rev(
      jd,
      // swe_azalt_rev mode: SE_HOR2EQU = 1  (AzAltRevMode constant but
      // the Dart wrapper typed it as AzAltMode; value is identical).
      const AzAltMode(1),
      geoPos,
      swAz < 0 ? swAz + 360 : swAz,
      altitudeDeg,
    );
    return (raDeg: result.longitude, decDeg: result.latitude);
  }

  /// Compute a list of (RA, Dec) points tracing the horizon (alt = 0°) at
  /// [dt] from [location].  Samples every [stepDeg] degrees of azimuth.
  List<({double raDeg, double decDeg})> horizonPoints(
    DateTime dt,
    GeoLocation location, {
    double stepDeg = 2.0,
  }) {
    final points = <({double raDeg, double decDeg})>[];
    for (var az = 0.0; az < 360.0; az += stepDeg) {
      points.add(equatorialFromHorizontal(az, 0.0, dt, location));
    }
    return points;
  }

  /// Moon position and phase data at [dt].
  MoonChartData moonChartData(DateTime dt) {
    _assertInit();
    final jd = dateTimeToJd(dt);

    // Moon equatorial position.
    final moonEq = Sweph.swe_calc_ut(
      jd,
      HeavenlyBody.SE_MOON,
      SwephFlag.SEFLG_SWIEPH | SwephFlag.SEFLG_EQUATORIAL,
    );

    // Sun equatorial position (for bright-limb PA).
    final sunEq = Sweph.swe_calc_ut(
      jd,
      HeavenlyBody.SE_SUN,
      SwephFlag.SEFLG_SWIEPH | SwephFlag.SEFLG_EQUATORIAL,
    );

    // Phenomenological data: phase angle, illumination, elongation, diameter.
    final pheno = Sweph.swe_pheno_ut(
      jd,
      HeavenlyBody.SE_MOON,
      SwephFlag.SEFLG_SWIEPH,
    );

    final illum = pheno[1]; // illuminated fraction 0–1
    final diamDeg = pheno[3]; // apparent diameter in degrees

    // Position angle of the bright limb (from celestial N through E).
    final moonRaRad = moonEq.longitude * 3.14159265 / 180;
    final moonDecRad = moonEq.latitude * 3.14159265 / 180;
    final sunRaRad = sunEq.longitude * 3.14159265 / 180;
    final sunDecRad = sunEq.latitude * 3.14159265 / 180;
    final dRa = sunRaRad - moonRaRad;
    final brightLimbPA = _atan2Deg(
      math.cos(sunDecRad) * math.sin(dRa),
      math.sin(sunDecRad) * math.cos(moonDecRad) -
          math.cos(sunDecRad) * math.sin(moonDecRad) * math.cos(dRa),
    );

    return MoonChartData(
      raDeg: moonEq.longitude,
      decDeg: moonEq.latitude,
      illumination: illum,
      angularDiameterDeg: diamDeg,
      brightLimbPositionAngleDeg: brightLimbPA,
    );
  }

  static double _atan2Deg(double y, double x) =>
      math.atan2(y, x) * 180 / math.pi;

  // -----------------------------------------------------------------------
  // Rise / Set / Transit (plan step 7)
  // -----------------------------------------------------------------------

  /// Next rise, set, and upper-meridian transit of [body] after [afterUtc]
  /// observed from [location]. Any value may be null (circumpolar / never
  /// rises).
  RiseSetTransitTimes riseSetTransit(
    HeavenlyBody body,
    DateTime afterUtc,
    GeoLocation location,
  ) {
    _assertInit();
    final jd = dateTimeToJd(afterUtc);
    final geo = GeoPosition(
      location.longitude,
      location.latitude,
      location.altitude,
    );

    DateTime? calc(RiseSetTransitFlag flag) {
      try {
        final result = Sweph.swe_rise_trans(
          jd, body, SwephFlag.SEFLG_SWIEPH, flag, geo, _atmPress, _atmTemp,
        );
        return result != null ? jdToDateTime(result) : null;
      } catch (_) {
        return null; // circumpolar or computation error
      }
    }

    return RiseSetTransitTimes(
      rise: calc(RiseSetTransitFlag.SE_CALC_RISE),
      set: calc(RiseSetTransitFlag.SE_CALC_SET),
      transit: calc(RiseSetTransitFlag.SE_CALC_MTRANSIT),
    );
  }

  /// Compute rise/set/transit for each day in a [days]-day window starting
  /// from [startUtc].
  List<RiseSetTransitTimes> riseSetTransitWindow(
    HeavenlyBody body,
    GeoLocation location,
    DateTime startUtc,
    int days,
  ) {
    return List.generate(
      days,
      (d) => riseSetTransit(body, startUtc.add(Duration(days: d)), location),
    );
  }

  // -----------------------------------------------------------------------
  // Lunar phase (plan step 6a)
  // -----------------------------------------------------------------------

  /// Illuminated fraction of the Moon (0.0 – 1.0) at [dt].
  double lunarIllumination(DateTime dt) {
    _assertInit();
    final pheno = Sweph.swe_pheno_ut(
      dateTimeToJd(dt),
      HeavenlyBody.SE_MOON,
      SwephFlag.SEFLG_SWIEPH,
    );
    return pheno[1]; // illuminated fraction
  }

  /// Moon–Sun elongation in degrees [0, 360) at [dt].
  double lunarElongation(DateTime dt) {
    _assertInit();
    return _elongation(dateTimeToJd(dt));
  }

  /// Find the next [count] principal lunar phases after [afterUtc].
  ///
  /// Uses bisection on Moon–Sun elongation to locate 0° (new), 90° (1st Q),
  /// 180° (full), and 270° (last Q).
  List<LunarPhaseEvent> upcomingLunarPhases(
    DateTime afterUtc, {
    int count = 8,
  }) {
    _assertInit();

    final phases = <LunarPhaseEvent>[];
    var searchJd = dateTimeToJd(afterUtc);
    var curElong = _elongation(searchJd);

    for (var i = 0; i < count; i++) {
      final target = _nextTarget(curElong);
      final phaseType = _typeFor(target);

      // Rough estimate: Moon moves ~12.2° elongation/day.
      final remaining = _norm360(target - curElong);
      final estJd = searchJd + remaining / 12.2;

      // Bisection refinement ± 2 day margin.
      final phaseJd = _bisect(searchJd, estJd + 2, target);
      final dt = jdToDateTime(phaseJd);

      phases.add(LunarPhaseEvent(
        type: phaseType,
        dateTimeUtc: dt,
        illumination: lunarIllumination(dt),
      ));

      searchJd = phaseJd + 0.5; // advance past found phase
      curElong = _elongation(searchJd);
    }

    return phases;
  }

  // -----------------------------------------------------------------------
  // Magnitude
  // -----------------------------------------------------------------------

  /// Apparent magnitude of [body] at [dt], or null for Sun/Moon.
  double? apparentMagnitude(HeavenlyBody body, DateTime dt) {
    _assertInit();
    if (body == HeavenlyBody.SE_SUN || body == HeavenlyBody.SE_MOON) {
      return null;
    }
    try {
      final pheno = Sweph.swe_pheno_ut(
        dateTimeToJd(dt), body, SwephFlag.SEFLG_SWIEPH,
      );
      return pheno[4]; // apparent magnitude
    } catch (_) {
      return null;
    }
  }

  // -----------------------------------------------------------------------
  // Private helpers
  // -----------------------------------------------------------------------

  void _assertInit() {
    if (!_initialized) {
      throw StateError(
        'EphemerisService not initialized – call initialize() first.',
      );
    }
  }

  /// Sweph azimuth (0 = S, westward) → navigation (0 = N, eastward).
  static double _toNavAz(double swAz) {
    return (swAz + 180.0) % 360.0;
  }

  /// Normalise angle to [0, 360).
  static double _norm360(double d) {
    var v = d % 360.0;
    if (v < 0) v += 360.0;
    return v;
  }

  /// Moon–Sun elongation [0, 360) at Julian Day [jd].
  double _elongation(double jd) {
    final sun = Sweph.swe_calc_ut(jd, HeavenlyBody.SE_SUN, SwephFlag.SEFLG_SWIEPH);
    final moon = Sweph.swe_calc_ut(jd, HeavenlyBody.SE_MOON, SwephFlag.SEFLG_SWIEPH);
    return _norm360(moon.longitude - sun.longitude);
  }

  /// Next target elongation after [current].
  double _nextTarget(double current) {
    const targets = [0.0, 90.0, 180.0, 270.0, 360.0];
    for (final t in targets) {
      if (t > current + 0.5) return t == 360.0 ? 0.0 : t;
    }
    return 0.0;
  }

  LunarPhaseType _typeFor(double elong) {
    if (elong < 1 || elong > 359) return LunarPhaseType.newMoon;
    if ((elong - 90).abs() < 1) return LunarPhaseType.firstQuarter;
    if ((elong - 180).abs() < 1) return LunarPhaseType.fullMoon;
    return LunarPhaseType.lastQuarter;
  }

  /// Bisect to find JD where elongation == [target] in [jdA]..[jdB].
  double _bisect(double jdA, double jdB, double target) {
    var a = jdA;
    var b = jdB;

    double err(double jd) {
      var e = _norm360(_elongation(jd) - target);
      if (e > 180) e -= 360;
      return e;
    }

    var eA = err(a);
    var eB = err(b);

    // Extend window if both errors have the same sign.
    if (eA * eB > 0) {
      b = a + 35;
      eB = err(b);
    }

    for (var i = 0; i < 50; i++) {
      final mid = (a + b) / 2;
      final eMid = err(mid);
      if (eMid.abs() < 0.0001) return mid; // ~0.3 s accuracy
      if (eA * eMid < 0) {
        b = mid;
        eB = eMid;
      } else {
        a = mid;
        eA = eMid;
      }
    }
    return (a + b) / 2;
  }
}
