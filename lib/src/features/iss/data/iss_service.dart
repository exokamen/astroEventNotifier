import 'package:dio/dio.dart';
import 'package:hive/hive.dart';
import 'package:sgp4_sdp4/sgp4_sdp4.dart';

import '../../location/domain/geo_location.dart';
import '../domain/iss_pass.dart';

/// Service for fetching ISS TLEs and computing passes.
///
/// TLE data is cached in a Hive box and only re-fetched when the cache is
/// stale (older than [staleDays] days) or when [forceRefresh] is set.
class IssService {
  final Dio _dio;

  /// Hive box used to persist the cached TLE.
  static const String cacheBoxName = 'iss_tle';

  static const String _nameLine = 'tle_name';
  static const String _line1Key = 'tle_line1';
  static const String _line2Key = 'tle_line2';
  static const String _timestampKey = 'fetched_at';

  /// Cache is considered stale after this many hours.
  ///
  /// ISS TLE data drifts slowly — refreshing every 12 hours keeps predictions
  /// accurate to within a few seconds.
  static const int staleHours = 12;

  IssService({Dio? dio}) : _dio = dio ?? Dio();

  /// Fetch the latest ISS TLE from CelesTrak, with Hive caching.
  ///
  /// Returns a cached TLE when available and fresh, otherwise fetches a new
  /// one. On network failure, falls back to the cached TLE if available.
  Future<TLE> fetchIssTle({bool forceRefresh = false}) async {
    final box = await Hive.openBox(cacheBoxName);

    if (!forceRefresh && !_isStale(box)) {
      final cached = _loadCached(box);
      if (cached != null) return cached;
    }

    try {
      final tle = await _fetchFromNetwork();
      await _persist(box, tle);
      return tle;
    } catch (_) {
      // Network failure — return cached TLE if any.
      final cached = _loadCached(box);
      if (cached != null) return cached;
      rethrow;
    }
  }

  /// Returns the timestamp of the last successful TLE fetch, or null.
  Future<DateTime?> lastFetchedAt() async {
    final box = await Hive.openBox(cacheBoxName);
    final ts = box.get(_timestampKey) as String?;
    if (ts == null) return null;
    return DateTime.tryParse(ts);
  }

  // -----------------------------------------------------------------------
  // Network
  // -----------------------------------------------------------------------

  Future<TLE> _fetchFromNetwork() async {
    final response = await _dio.get<String>(
      'https://celestrak.org/NORAD/elements/stations.txt',
      options: Options(
        receiveTimeout: const Duration(seconds: 30),
        sendTimeout: const Duration(seconds: 10),
      ),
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
      if (line1.startsWith('1 ') &&
          line2.startsWith('2 ') &&
          (name.toUpperCase().contains('ISS') ||
              name.toUpperCase().contains('ZARYA'))) {
        return TLE(name, line1, line2);
      }
    }

    throw Exception('ISS TLE not found in CelesTrak stations catalog.');
  }

  // -----------------------------------------------------------------------
  // Cache helpers
  // -----------------------------------------------------------------------

  bool _isStale(Box box) {
    final ts = box.get(_timestampKey) as String?;
    if (ts == null) return true;
    final fetched = DateTime.tryParse(ts);
    if (fetched == null) return true;
    return DateTime.now().toUtc().difference(fetched).inHours >= staleHours;
  }

  TLE? _loadCached(Box box) {
    final name = box.get(_nameLine) as String?;
    final l1 = box.get(_line1Key) as String?;
    final l2 = box.get(_line2Key) as String?;
    if (name == null || l1 == null || l2 == null) return null;
    try {
      return TLE(name, l1, l2);
    } catch (_) {
      return null;
    }
  }

  Future<void> _persist(Box box, TLE tle) async {
    await box.put(_nameLine, tle.getName());
    await box.put(_line1Key, tle.getLine1());
    await box.put(_line2Key, tle.getLine2());
    await box.put(_timestampKey, DateTime.now().toUtc().toIso8601String());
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
