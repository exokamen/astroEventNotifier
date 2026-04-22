import 'dart:math' as math;

import 'package:sweph/sweph.dart';

import '../../location/domain/geo_location.dart';

const double _secondsPerDay = 86400.0;
const double _metersPerAu = 149597870700.0;
const double _earthEquatorialRadiusMeters = 6378137.0;
const double _speedOfLightAuPerDay = 173.1446326846693;

class TimeCalculationResult {
  final DateTime utc;
  final DateTime tai;
  final DateTime tt;
  final double jdUtc;
  final double mjdUtc;
  final double hjdTt;
  final double bjdTdb;
  final double jdTdb;
  final double deltaTSeconds;
  final int taiMinusUtcSeconds;
  final GeoLocation? location;

  const TimeCalculationResult({
    required this.utc,
    required this.tai,
    required this.tt,
    required this.jdUtc,
    required this.mjdUtc,
    required this.hjdTt,
    required this.bjdTdb,
    required this.jdTdb,
    required this.deltaTSeconds,
    required this.taiMinusUtcSeconds,
    required this.location,
  });
}

class TimeCalculatorService {
  const TimeCalculatorService();

  TimeCalculationResult calculate({
    required DateTime utc,
    required double targetRaHours,
    required double targetDecDeg,
    GeoLocation? location,
  }) {
    final utcInstant = utc.toUtc();
    final jdUtc = _dateTimeToJd(utcInstant);
    final taiMinusUtcSeconds = _taiMinusUtcSeconds(utcInstant);
    final tai = _shiftSeconds(utcInstant, taiMinusUtcSeconds.toDouble());
    final tt = _shiftSeconds(tai, 32.184);
    final jdTt = jdUtc + (taiMinusUtcSeconds + 32.184) / _secondsPerDay;
    final deltaTSeconds = Sweph.swe_deltat(jdUtc);
    final jdTdb = jdTt + _tdbMinusTtSeconds(jdTt) / _secondsPerDay;

    final targetUnit = _targetUnitVector(targetRaHours * 15.0, targetDecDeg);
    final topocentricOffset = location == null
        ? const _Vector3.zero()
        : _observerOffsetAu(location, jdUtc);
    final heliocentricObserver = _earthObserverVector(
      jdTt,
      SwephFlag.SEFLG_HELCTR,
    ).add(topocentricOffset);
    final barycentricObserver = _earthObserverVector(
      jdTt,
      SwephFlag.SEFLG_BARYCTR,
    ).add(topocentricOffset);

    final hjdTt = jdTt + heliocentricObserver.dot(targetUnit) / _speedOfLightAuPerDay;
    final bjdTdb = jdTdb + barycentricObserver.dot(targetUnit) / _speedOfLightAuPerDay;

    return TimeCalculationResult(
      utc: utcInstant,
      tai: tai,
      tt: tt,
      jdUtc: jdUtc,
      mjdUtc: jdUtc - 2400000.5,
      hjdTt: hjdTt,
      bjdTdb: bjdTdb,
      jdTdb: jdTdb,
      deltaTSeconds: deltaTSeconds,
      taiMinusUtcSeconds: taiMinusUtcSeconds,
      location: location,
    );
  }

  double _dateTimeToJd(DateTime dt) {
    final utc = dt.toUtc();
    final hour = utc.hour +
        utc.minute / 60.0 +
        utc.second / 3600.0 +
        utc.millisecond / 3600000.0 +
        utc.microsecond / 3600000000.0;
    return Sweph.swe_julday(
      utc.year,
      utc.month,
      utc.day,
      hour,
      CalendarType.SE_GREG_CAL,
    );
  }

  DateTime _shiftSeconds(DateTime dt, double seconds) {
    return dt.add(Duration(microseconds: (seconds * 1000000).round()));
  }

  int _taiMinusUtcSeconds(DateTime utc) {
    for (final entry in _leapSecondTable.reversed) {
      if (!utc.isBefore(entry.effectiveUtc)) {
        return entry.taiMinusUtc;
      }
    }
    return 10;
  }

  double _tdbMinusTtSeconds(double jdTt) {
    final g = (357.53 + 0.9856003 * (jdTt - 2451545.0)) * math.pi / 180.0;
    return 0.001657 * math.sin(g) + 0.000022 * math.sin(2 * g);
  }

  _Vector3 _targetUnitVector(double raDeg, double decDeg) {
    final raRad = raDeg * math.pi / 180.0;
    final decRad = decDeg * math.pi / 180.0;
    final cosDec = math.cos(decRad);
    return _Vector3(
      cosDec * math.cos(raRad),
      cosDec * math.sin(raRad),
      math.sin(decRad),
    );
  }

  _Vector3 _earthObserverVector(double jdTt, SwephFlag centerFlag) {
    final coords = Sweph.swe_calc(
      jdTt,
      HeavenlyBody.SE_EARTH,
      SwephFlag.SEFLG_SWIEPH | SwephFlag.SEFLG_XYZ | centerFlag,
    );
    return _Vector3(coords.longitude, coords.latitude, coords.distance);
  }

  _Vector3 _observerOffsetAu(GeoLocation location, double jdUtc) {
    final latRad = location.latitude * math.pi / 180.0;
    final lstDeg = (Sweph.swe_sidtime(jdUtc) * 15.0 + location.longitude) % 360.0;
    final lstRad = lstDeg * math.pi / 180.0;
    final radiusAu =
        (_earthEquatorialRadiusMeters + location.altitude) / _metersPerAu;
    final cosLat = math.cos(latRad);
    return _Vector3(
      radiusAu * cosLat * math.cos(lstRad),
      radiusAu * cosLat * math.sin(lstRad),
      radiusAu * math.sin(latRad),
    );
  }
}

class _LeapSecondEntry {
  final DateTime effectiveUtc;
  final int taiMinusUtc;

  const _LeapSecondEntry(this.effectiveUtc, this.taiMinusUtc);
}

final _leapSecondTable = <_LeapSecondEntry>[
  _LeapSecondEntry(DateTime.utc(1972, 1, 1), 10),
  _LeapSecondEntry(DateTime.utc(1972, 7, 1), 11),
  _LeapSecondEntry(DateTime.utc(1973, 1, 1), 12),
  _LeapSecondEntry(DateTime.utc(1974, 1, 1), 13),
  _LeapSecondEntry(DateTime.utc(1975, 1, 1), 14),
  _LeapSecondEntry(DateTime.utc(1976, 1, 1), 15),
  _LeapSecondEntry(DateTime.utc(1977, 1, 1), 16),
  _LeapSecondEntry(DateTime.utc(1978, 1, 1), 17),
  _LeapSecondEntry(DateTime.utc(1979, 1, 1), 18),
  _LeapSecondEntry(DateTime.utc(1980, 1, 1), 19),
  _LeapSecondEntry(DateTime.utc(1981, 7, 1), 20),
  _LeapSecondEntry(DateTime.utc(1982, 7, 1), 21),
  _LeapSecondEntry(DateTime.utc(1983, 7, 1), 22),
  _LeapSecondEntry(DateTime.utc(1985, 7, 1), 23),
  _LeapSecondEntry(DateTime.utc(1988, 1, 1), 24),
  _LeapSecondEntry(DateTime.utc(1990, 1, 1), 25),
  _LeapSecondEntry(DateTime.utc(1991, 1, 1), 26),
  _LeapSecondEntry(DateTime.utc(1992, 7, 1), 27),
  _LeapSecondEntry(DateTime.utc(1993, 7, 1), 28),
  _LeapSecondEntry(DateTime.utc(1994, 7, 1), 29),
  _LeapSecondEntry(DateTime.utc(1996, 1, 1), 30),
  _LeapSecondEntry(DateTime.utc(1997, 7, 1), 31),
  _LeapSecondEntry(DateTime.utc(1999, 1, 1), 32),
  _LeapSecondEntry(DateTime.utc(2006, 1, 1), 33),
  _LeapSecondEntry(DateTime.utc(2009, 1, 1), 34),
  _LeapSecondEntry(DateTime.utc(2012, 7, 1), 35),
  _LeapSecondEntry(DateTime.utc(2015, 7, 1), 36),
  _LeapSecondEntry(DateTime.utc(2017, 1, 1), 37),
];

class _Vector3 {
  final double x;
  final double y;
  final double z;

  const _Vector3(this.x, this.y, this.z);

  const _Vector3.zero()
      : x = 0,
        y = 0,
        z = 0;

  double dot(_Vector3 other) => x * other.x + y * other.y + z * other.z;

  _Vector3 add(_Vector3 other) => _Vector3(x + other.x, y + other.y, z + other.z);
}