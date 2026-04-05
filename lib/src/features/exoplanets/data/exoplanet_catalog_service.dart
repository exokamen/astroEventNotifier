import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:hive/hive.dart';

import '../domain/exoplanet_target.dart';

/// Fetches the confirmed-transiting-exoplanet catalog from the NASA Exoplanet
/// Archive TAP API and caches it locally in Hive.
///
/// The bundled asset (`exoplanet_transits.json`) serves as a fallback when no
/// online catalog has been downloaded yet. Once the user triggers an update,
/// subsequent app launches prefer the Hive-cached version.
class ExoplanetCatalogService {
  final Dio _dio;

  /// Hive box used to persist the fetched catalog.
  static const String boxName = 'exoplanet_catalog';

  static const String _catalogKey = 'catalog_json';
  static const String _timestampKey = 'fetched_at';
  static const String _magLimitKey = 'mag_limit';
  static const String _countKey = 'planet_count';

  /// Cache is considered stale after this many days.
  static const int staleDays = 30;

  /// NASA Exoplanet Archive TAP synchronous endpoint.
  static const String _tapUrl =
      'https://exoplanetarchive.ipac.caltech.edu/TAP/sync';

  /// Columns to fetch from the `pscomppars` (Planetary Systems Composite
  /// Parameters) table. One row per planet with the "best" set of parameters.
  static const String _columns = 'pl_name,hostname,sy_vmag,pl_orbper,'
      'pl_tranmid,pl_trandur,ra,dec,st_spectype,pl_radj,st_rad,'
      'pl_orbincl,pl_orbsmax,pl_orbeccen,pl_orblper,pl_imppar,st_teff';

  ExoplanetCatalogService({Dio? dio}) : _dio = dio ?? Dio();

  // -----------------------------------------------------------------------
  // Public API
  // -----------------------------------------------------------------------

  /// Fetch the exoplanet catalog from the NASA Exoplanet Archive, caching the
  /// result in Hive. Falls back to the cached catalog on network failure.
  ///
  /// [maxMag] is the host-star V-magnitude upper limit for the TAP query.
  /// If [forceRefresh] is false and the cache is fresh and covers the
  /// requested magnitude range, the cached catalog is returned directly.
  Future<List<ExoplanetTarget>> fetchCatalog({
    required double maxMag,
    bool forceRefresh = false,
  }) async {
    final box = await Hive.openBox(boxName);

    if (!forceRefresh && !_isStale(box) && _magCovers(box, maxMag)) {
      final cached = _loadCached(box);
      if (cached != null && cached.isNotEmpty) return cached;
    }

    try {
      final planets = await _fetchFromArchive(maxMag);
      await _persist(box, planets, maxMag);
      return planets;
    } catch (_) {
      // Network failure — return cached data if any.
      final cached = _loadCached(box);
      if (cached != null) return cached;
      rethrow;
    }
  }

  /// Load the cached catalog without hitting the network. Returns null if
  /// no online catalog has been cached yet.
  Future<List<ExoplanetTarget>?> loadCached() async {
    final box = await Hive.openBox(boxName);
    return _loadCached(box);
  }

  /// Returns the timestamp of the last successful catalog fetch, or null.
  Future<DateTime?> lastFetchedAt() async {
    final box = await Hive.openBox(boxName);
    final ts = box.get(_timestampKey) as String?;
    if (ts == null) return null;
    return DateTime.tryParse(ts);
  }

  /// The V-magnitude limit used for the most recently cached catalog,
  /// or null if never fetched.
  Future<double?> cachedMagLimit() async {
    final box = await Hive.openBox(boxName);
    return box.get(_magLimitKey) as double?;
  }

  /// Number of planets in the most recently cached catalog, or null.
  Future<int?> cachedPlanetCount() async {
    final box = await Hive.openBox(boxName);
    return box.get(_countKey) as int?;
  }

  // -----------------------------------------------------------------------
  // Network
  // -----------------------------------------------------------------------

  Future<List<ExoplanetTarget>> _fetchFromArchive(double maxMag) async {
    final query = 'SELECT $_columns FROM pscomppars '
        'WHERE tran_flag=1 '
        'AND sy_vmag<$maxMag '
        'AND pl_tranmid is not null '
        'AND pl_orbper is not null '
        'AND ra is not null '
        'AND dec is not null';

    final response = await _dio.get<String>(
      _tapUrl,
      queryParameters: {'query': query, 'format': 'json'},
      options: Options(
        receiveTimeout: const Duration(seconds: 60),
        sendTimeout: const Duration(seconds: 15),
      ),
    );

    final rows = jsonDecode(response.data!) as List;
    final planets = rows
        .map((row) => _parseRow(row as Map<String, dynamic>))
        .toList()
      ..sort((a, b) => a.vMag.compareTo(b.vMag));
    return planets;
  }

  static ExoplanetTarget _parseRow(Map<String, dynamic> row) {
    final name = row['pl_name'] as String;
    return ExoplanetTarget(
      planetName: name,
      hostStar: (row['hostname'] as String?) ?? name.split(' ').first,
      vMag: (row['sy_vmag'] as num).toDouble(),
      periodDays: (row['pl_orbper'] as num).toDouble(),
      transitEpochBjdTdb: (row['pl_tranmid'] as num).toDouble(),
      transitDurationHours: (row['pl_trandur'] as num?)?.toDouble(),
      raDeg: (row['ra'] as num).toDouble(),
      decDeg: (row['dec'] as num).toDouble(),
      spectralType: row['st_spectype'] as String?,
      planetRadiusRjup: (row['pl_radj'] as num?)?.toDouble(),
      starRadiusRsun: (row['st_rad'] as num?)?.toDouble(),
      inclinationDeg: (row['pl_orbincl'] as num?)?.toDouble(),
      semiMajorAxisAu: (row['pl_orbsmax'] as num?)?.toDouble(),
      eccentricity: (row['pl_orbeccen'] as num?)?.toDouble(),
      omegaDeg: (row['pl_orblper'] as num?)?.toDouble(),
      impactParameter: (row['pl_imppar'] as num?)?.toDouble(),
      starTeffK: (row['st_teff'] as num?)?.toDouble(),
    );
  }

  // -----------------------------------------------------------------------
  // Hive persistence
  // -----------------------------------------------------------------------

  Future<void> _persist(
    Box box,
    List<ExoplanetTarget> planets,
    double maxMag,
  ) async {
    // Store in the same compact JSON format as the bundled asset so that
    // ExoplanetTarget.fromJson can deserialize either source.
    final entries = planets.map(_toCompactJson).toList();
    await box.put(_catalogKey, jsonEncode(entries));
    await box.put(_timestampKey, DateTime.now().toUtc().toIso8601String());
    await box.put(_magLimitKey, maxMag);
    await box.put(_countKey, planets.length);
  }

  List<ExoplanetTarget>? _loadCached(Box box) {
    final raw = box.get(_catalogKey) as String?;
    if (raw == null) return null;
    try {
      final list = jsonDecode(raw) as List;
      return list
          .map((e) => ExoplanetTarget.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return null;
    }
  }

  bool _isStale(Box box) {
    final ts = box.get(_timestampKey) as String?;
    if (ts == null) return true;
    final dt = DateTime.tryParse(ts);
    if (dt == null) return true;
    return DateTime.now().toUtc().difference(dt).inDays >= staleDays;
  }

  /// Returns true if the cached catalog already covers the requested mag.
  bool _magCovers(Box box, double requestedMag) {
    final cached = box.get(_magLimitKey) as double?;
    if (cached == null) return false;
    return cached >= requestedMag;
  }

  static Map<String, dynamic> _toCompactJson(ExoplanetTarget p) {
    final entry = <String, dynamic>{
      'pl': p.planetName,
      'star': p.hostStar,
      'vmag': p.vMag,
      'per': p.periodDays,
      't0': p.transitEpochBjdTdb,
      'dur': p.transitDurationHours,
      'ra': p.raDeg,
      'dec': p.decDeg,
      'sp': p.spectralType,
    };
    if (p.planetRadiusRjup != null) entry['rp'] = p.planetRadiusRjup;
    if (p.starRadiusRsun != null) entry['rs'] = p.starRadiusRsun;
    if (p.inclinationDeg != null) entry['inc'] = p.inclinationDeg;
    if (p.semiMajorAxisAu != null) entry['a'] = p.semiMajorAxisAu;
    if (p.eccentricity != null) entry['ecc'] = p.eccentricity;
    if (p.omegaDeg != null) entry['w'] = p.omegaDeg;
    if (p.impactParameter != null) entry['b'] = p.impactParameter;
    if (p.starTeffK != null) entry['teff'] = p.starTeffK;
    return entry;
  }
}
