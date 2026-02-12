import 'package:dio/dio.dart';
import 'package:sgp4_sdp4/sgp4_sdp4.dart';

import '../../location/domain/geo_location.dart';
import '../domain/iss_pass.dart';

/// Service for fetching ISS TLEs and computing passes.
class IssService {
  final Dio _dio;

  IssService({Dio? dio}) : _dio = dio ?? Dio();

  /// Fetch the latest ISS TLE from CelesTrak.
  ///
  /// Uses the stations catalog and extracts the ISS (ZARYA) entry.
  Future<TLE> fetchIssTle() async {
    final response = await _dio.get<String>(
      'https://celestrak.org/NORAD/elements/stations.txt',
    );
    final data = response.data ?? '';
    final lines = data
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trimRight())
        .where((l) => l.isNotEmpty)
        .toList();

    for (var i = 0; i < lines.length - 2; i++) {
      final name = lines[i];
      final line1 = lines[i + 1];
      final line2 = lines[i + 2];
      if (line1.startsWith('1 ') && line2.startsWith('2 ') &&
          (name.toUpperCase().contains('ISS') || name.toUpperCase().contains('ZARYA'))) {
        return TLE(name, line1, line2);
      }
    }

    throw Exception('ISS TLE not found in CelesTrak stations catalog.');
  }

  /// Compute visible ISS passes over [location] within [hours] from [startUtc].
  ///
  /// [minElevationDeg] filters low passes.
  List<IssPass> computePasses({
    required TLE tle,
    required GeoLocation location,
    required DateTime startUtc,
    required int hours,
    double minElevationDeg = 10.0,
  }) {
    final orbit = Orbit(tle);
    final site = Site.fromLatLngAlt(
      location.latitude,
      location.longitude,
      location.altitude / 1000.0,
    );

    final totalSteps = hours * 360; // 10-second intervals
    final passes = <IssPass>[];

    bool inPass = false;
    DateTime? passStart;
    DateTime? maxTime;
    double maxEl = -90.0;
    double maxAz = 0.0;

    for (var s = 0; s <= totalSteps; s++) {
      final dt = startUtc.add(Duration(seconds: s * 10));
      final fractionalHour = dt.hour +
          dt.minute / 60.0 +
          dt.second / 3600.0 +
          dt.millisecond / 3600000.0;
      final jd = Julian.fromFullDate(
        dt.year,
        dt.month,
        dt.day,
        fractionalHour.truncate(),
        ((fractionalHour - fractionalHour.truncate()) * 60).truncate(),
      ).getDate() +
          (dt.second + dt.millisecond / 1000.0) / 86400.0;

      final minutesSinceEpoch = (jd - orbit.epoch().getDate()) * MIN_PER_DAY;
      final eci = orbit.getPosition(minutesSinceEpoch);
      final topo = site.getLookAngle(eci);

      final elDeg = rad2deg(topo.el);
      final azDeg = _norm360(rad2deg(topo.az));

      if (elDeg >= minElevationDeg) {
        if (!inPass) {
          inPass = true;
          passStart = dt;
          maxEl = elDeg;
          maxTime = dt;
          maxAz = azDeg;
        } else if (elDeg > maxEl) {
          maxEl = elDeg;
          maxTime = dt;
          maxAz = azDeg;
        }
      } else if (inPass) {
        final passEnd = dt;
        if (passStart != null && maxTime != null) {
          passes.add(IssPass(
            startUtc: passStart,
            endUtc: passEnd,
            maxUtc: maxTime,
            maxElevationDeg: maxEl,
            maxAzimuthDeg: maxAz,
          ));
        }
        inPass = false;
        passStart = null;
        maxTime = null;
        maxEl = -90.0;
        maxAz = 0.0;
      }
    }

    return passes;
  }

  static double _norm360(double deg) {
    var d = deg % 360.0;
    if (d < 0) d += 360.0;
    return d;
  }
}
