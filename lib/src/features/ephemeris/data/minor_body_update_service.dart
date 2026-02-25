import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:hive/hive.dart';

import '../domain/minor_body.dart';

// ---------------------------------------------------------------------------
// MinorBodyUpdateService
// ---------------------------------------------------------------------------

/// Fetches fresh comet orbital elements from the Minor Planet Center and
/// caches them locally in Hive.
///
/// On first launch or when the cache is stale (> [staleDays]), the service
/// downloads the MPC's `CometEls.txt` file, parses it, and filters to
/// comets whose estimated magnitude might reach the user's observability
/// threshold.
class MinorBodyUpdateService {
  final Dio _dio;

  /// Hive box used to persist the fetched elements.
  static const String boxName = 'minor_body_online';

  static const String _cometsKey = 'comets_json';
  static const String _timestampKey = 'fetched_at';

  /// Cache is considered stale after this many days.
  static const int staleDays = 7;

  /// MPC observable-comets URL (smaller, pre-filtered list).
  static const String _mpcUrl =
      'https://www.minorplanetcenter.net/iau/MPCORB/CometEls.txt';

  /// Maximum perihelion distance (AU) to include a comet.
  static const double _maxPerihelionAu = 5.0;

  /// Maximum estimated magnitude (H + 5·log₁₀(q)) to include a comet.
  static const double _maxEstimatedMag = 14.0;

  MinorBodyUpdateService({Dio? dio}) : _dio = dio ?? Dio();

  // -----------------------------------------------------------------------
  // Public API
  // -----------------------------------------------------------------------

  /// Returns online-fetched comets, falling back to the cached list or
  /// an empty list on failure.
  Future<List<CometElements>> fetchComets({bool forceRefresh = false}) async {
    final box = await Hive.openBox(boxName);

    if (!forceRefresh && !_isStale(box)) {
      return _loadCached(box);
    }

    try {
      final response = await _dio.get<String>(
        _mpcUrl,
        options: Options(
          receiveTimeout: const Duration(seconds: 30),
          sendTimeout: const Duration(seconds: 10),
        ),
      );
      final comets = _parseCometEls(response.data ?? '');
      await _persist(box, comets);
      return comets;
    } catch (_) {
      // Network failure – return cached data if any.
      return _loadCached(box);
    }
  }

  // -----------------------------------------------------------------------
  // Cache helpers
  // -----------------------------------------------------------------------

  bool _isStale(Box box) {
    final ts = box.get(_timestampKey) as String?;
    if (ts == null) return true;
    final fetched = DateTime.tryParse(ts);
    if (fetched == null) return true;
    return DateTime.now().toUtc().difference(fetched).inDays >= staleDays;
  }

  List<CometElements> _loadCached(Box box) {
    final raw = box.get(_cometsKey) as String?;
    if (raw == null) return [];
    try {
      final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
      return list.map((e) => CometElements.fromJson(e)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _persist(Box box, List<CometElements> comets) async {
    final jsonList = comets.map((c) => _cometToJson(c)).toList();
    await box.put(_cometsKey, jsonEncode(jsonList));
    await box.put(_timestampKey, DateTime.now().toUtc().toIso8601String());
  }

  Map<String, dynamic> _cometToJson(CometElements c) => {
        'name': c.name,
        'designation': c.designation,
        'description': c.description,
        'perihelionDist': c.perihelionDist,
        'eccentricity': c.eccentricity,
        'inclination': c.inclination,
        'ascNode': c.ascNode,
        'argPerihelion': c.argPerihelion,
        'perihelionJd': c.perihelionJd,
        'absoluteMag': c.absoluteMag,
        'slopeParam': c.slopeParam,
      };

  // -----------------------------------------------------------------------
  // MPC CometEls.txt parser
  // -----------------------------------------------------------------------

  /// Parse the MPC fixed-width `CometEls.txt` format.
  ///
  /// Column layout (0-indexed character positions):
  /// ```
  ///   0-3   : Number / prefix (e.g. "0001" or "    ")
  ///  102-112 : Perihelion distance q (AU)
  ///  113-121 : Eccentricity e
  ///  122-130 : Argument of perihelion ω (deg)
  ///  131-139 : Longitude of ascending node Ω (deg)
  ///  140-148 : Inclination i (deg)
  ///  14-18   : Perihelion year
  ///  19-21   : Perihelion month
  ///  22-29   : Perihelion day (fractional)
  ///  91-95   : Absolute magnitude H
  ///  96-100  : Magnitude slope k
  ///  0-101   : Designation area (varies)
  ///  159-end : Name
  /// ```
  List<CometElements> _parseCometEls(String text) {
    final lines = text.split(RegExp(r'\r?\n'));
    final results = <CometElements>[];

    for (final line in lines) {
      if (line.length < 160) continue;

      // Skip header lines.
      if (line.trimLeft().startsWith('#') || line.trimLeft().startsWith('Num')) {
        continue;
      }

      try {
        // Perihelion date.
        final pYear = int.tryParse(line.substring(14, 18).trim());
        final pMonth = int.tryParse(line.substring(19, 21).trim());
        final pDayFrac = double.tryParse(line.substring(22, 30).trim());
        if (pYear == null || pMonth == null || pDayFrac == null) continue;

        // Convert perihelion date → JD.
        final pDay = pDayFrac.truncate();
        final fracDay = pDayFrac - pDay;
        final perihelionDt = DateTime.utc(pYear, pMonth, pDay);
        final perihelionJd = _dateToJd(perihelionDt) + fracDay;

        // Orbital elements.
        final q = double.tryParse(line.substring(30, 39).trim());
        final e = double.tryParse(line.substring(41, 49).trim());
        final w = double.tryParse(line.substring(51, 59).trim());
        final om = double.tryParse(line.substring(61, 69).trim());
        final i = double.tryParse(line.substring(71, 79).trim());
        if (q == null || e == null || w == null || om == null || i == null) {
          continue;
        }

        // Magnitudes – H and k.
        final H = double.tryParse(line.substring(91, 95).trim());
        final k = double.tryParse(line.substring(96, 100).trim());
        if (H == null || k == null) continue;

        // Designation and name.
        final designation = line.substring(102, 158).trim();
        final name = line.length > 159
            ? line.substring(159).trim()
            : designation;

        // Filters.
        if (q > _maxPerihelionAu) continue;
        // Rough magnitude estimate at perihelion (Δ ≈ q ± 1 AU).
        final estMag = H + 5.0 * _log10((q + 0.5).abs()) + 2.5 * k * _log10(q.abs().clamp(0.01, 100));
        if (estMag > _maxEstimatedMag) continue;

        results.add(CometElements(
          name: name.isNotEmpty ? name : designation,
          designation: designation,
          description: '',
          perihelionDist: q,
          eccentricity: e,
          inclination: i,
          ascNode: om,
          argPerihelion: w,
          perihelionJd: perihelionJd,
          absoluteMag: H,
          slopeParam: k,
        ));
      } catch (_) {
        // Skip malformed lines.
        continue;
      }
    }

    // Deduplicate by designation, keeping the entry with the latest epoch.
    final map = <String, CometElements>{};
    for (final c in results) {
      final existing = map[c.designation];
      if (existing == null || c.perihelionJd > existing.perihelionJd) {
        map[c.designation] = c;
      }
    }

    return map.values.toList();
  }

  // -----------------------------------------------------------------------
  // Helpers
  // -----------------------------------------------------------------------

  static double _log10(double x) {
    if (x <= 0) return 0;
    return log(x) / ln10;
  }

  static double _dateToJd(DateTime dt) {
    // Simplified Julian Day calculation for UTC dates.
    final y = dt.month <= 2 ? dt.year - 1 : dt.year;
    final m = dt.month <= 2 ? dt.month + 12 : dt.month;
    final d = dt.day;
    final A = (y / 100).floor();
    final B = 2 - A + (A / 4).floor();
    return (365.25 * (y + 4716)).floor() +
        (30.6001 * (m + 1)).floor() +
        d +
        B -
        1524.5;
  }
}
