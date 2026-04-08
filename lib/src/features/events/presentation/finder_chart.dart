import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../ephemeris/application/ephemeris_provider.dart';
import '../../ephemeris/data/ephemeris_service.dart';
import '../../location/application/location_provider.dart';
import '../../settings/application/settings_provider.dart';
import '../../settings/domain/user_settings.dart';
import '../domain/astro_event.dart';
import '../domain/bright_star.dart';
import '../domain/constellation_bounds.dart';
import '../domain/constellation_lines.dart';
import 'finder_chart_painter.dart';

/// Provider that loads and caches the bright-star catalog from assets.
final brightStarCatalogProvider = FutureProvider<List<BrightStar>>((ref) async {
  final raw = await rootBundle.loadString('assets/data/bright_stars.json');
  final list = jsonDecode(raw) as List;
  return list.map((e) => BrightStar.fromJson(e as Map<String, dynamic>)).toList();
});

/// Medium-brightness stars (5.5 < mag ≤ 7.0) in compact [ra, dec, mag] format.
final mediumStarCatalogProvider = FutureProvider<List<List<double>>>((ref) async {
  final raw = await rootBundle.loadString('assets/data/stars_medium.json');
  final list = jsonDecode(raw) as List;
  return list
      .map((e) => (e as List).map((v) => (v as num).toDouble()).toList())
      .toList();
});

/// Faint stars (7.0 < mag ≤ 10.0) in compact [ra, dec, mag] format.
final deepStarCatalogProvider = FutureProvider<List<List<double>>>((ref) async {
  final raw = await rootBundle.loadString('assets/data/stars_deep.json');
  final list = jsonDecode(raw) as List;
  return list
      .map((e) => (e as List).map((v) => (v as num).toDouble()).toList())
      .toList();
});

/// Provider that loads and caches the constellation stick-figure lines.
final constellationLinesProvider =
    FutureProvider<List<ConstellationLines>>((ref) async {
  final raw =
      await rootBundle.loadString('assets/data/constellation_lines.json');
  final list = jsonDecode(raw) as List;
  return list
      .map((e) => ConstellationLines.fromJson(e as Map<String, dynamic>))
      .toList();
});

/// Provider that loads and caches the constellation boundary polygons.
final constellationBoundsProvider =
    FutureProvider<List<ConstellationBounds>>((ref) async {
  final raw =
      await rootBundle.loadString('assets/data/constellation_bounds.json');
  final list = jsonDecode(raw) as List;
  return list
      .map((e) => ConstellationBounds.fromJson(e as Map<String, dynamic>))
      .toList();
});

/// Interactive finder chart widget for an astronomical event.
///
/// Shows a stereographic star chart centred on the event's RA/Dec.
/// When [interactive] is `false` (default) the chart is static and tapping
/// opens a near-fullscreen view with pinch-to-zoom and pan.
/// When [interactive] is `true` gestures are handled directly.
class FinderChart extends ConsumerStatefulWidget {
  final AstroEvent event;
  final bool interactive;

  const FinderChart({super.key, required this.event, this.interactive = false});

  @override
  ConsumerState<FinderChart> createState() => _FinderChartState();
}

class _FinderChartState extends ConsumerState<FinderChart> {
  static const double _defaultFov = 40.0;

  double _fov = _defaultFov; // initial field of view in degrees
  double _panRa = 0; // pan offset in RA degrees
  double _panDec = 0; // pan offset in Dec degrees
  double _lastScale = 1.0;

  static const double _minFov = 1.0 / 60.0; // 1 arcminute
  static const double _maxFov = 120.0;

  double get _targetRa => widget.event.raDeg ?? 0;
  double get _targetDec => widget.event.decDeg ?? 0;
  double get _centreRa => _targetRa + _panRa;
  double get _centreDec => (_targetDec + _panDec).clamp(-90.0, 90.0);

  bool get _isPanned => _panRa != 0 || _panDec != 0 || _fov != _defaultFov;

  void _recenter() {
    setState(() {
      _panRa = 0;
      _panDec = 0;
      _fov = _defaultFov;
    });
  }

  @override
  Widget build(BuildContext context) {
    final catalogAsync = ref.watch(brightStarCatalogProvider);
    final mediumAsync = ref.watch(mediumStarCatalogProvider);
    final deepAsync = ref.watch(deepStarCatalogProvider);
    final constAsync = ref.watch(constellationLinesProvider);
    final boundsAsync = ref.watch(constellationBoundsProvider);
    final themeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    final resolvedMode = themeMode == AppThemeMode.system
        ? (MediaQuery.platformBrightnessOf(context) == Brightness.light
            ? AppThemeMode.light
            : AppThemeMode.dark)
        : themeMode;
    final chartColors = ChartColors.forTheme(resolvedMode);
    final event = widget.event;

    // Determine marker type.
    final hasRaDec = event.raDeg != null && event.decDeg != null;
    final isMeteorShower = event.category == EventCategory.meteorShowers;
    final isUncertain = !hasRaDec && !isMeteorShower;

    if (!hasRaDec && !isMeteorShower) {
      // Events with only alt/az and no RA/Dec: show a message.
      if (event.altitudeDeg == null && event.azimuthDeg == null) {
        return _noChartMessage('No position data available for this event.');
      }
    }

    // Wait for both providers.
    final stars = catalogAsync.value;
    final constellations = constAsync.value;
    final bounds = boundsAsync.value;
    if (stars == null) {
      return const SizedBox(
        height: 300,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    // ── Moon position & phase at event time ──
    final ephemeris = ref.read(ephemerisServiceProvider);
    MoonChartData? moonData;
    try {
      moonData = ephemeris.moonChartData(event.dateTimeUtc);
    } catch (_) {
      // Ephemeris not initialized yet — skip Moon.
    }

    // ── Horizon line at event time from user location ──
    List<({double raDeg, double decDeg})>? horizonPts;
    final locState = ref.watch(locationProvider);
    locState.whenOrNull(data: (loc) {
      try {
        horizonPts = ephemeris.horizonPoints(event.dateTimeUtc, loc);
      } catch (_) {
        // Ephemeris not ready.
      }
    });

    return GestureDetector(
      onScaleStart: widget.interactive ? (_) {
        _lastScale = 1.0;
      } : null,
      onScaleUpdate: widget.interactive ? (details) {
        setState(() {
          // Pinch zoom.
          if (details.scale != 1.0) {
            final newFov = _fov / (details.scale / _lastScale);
            _fov = newFov.clamp(_minFov, _maxFov);
            _lastScale = details.scale;
          }
          // Pan (single finger drag).
          if (details.pointerCount == 1) {
            final sensitivity = _fov / 300.0;
            _panRa += details.focalPointDelta.dx * sensitivity;
            // Positive dy = drag down → viewport should pan down → center Dec
            // decreases, so content moves down.  Invert so 'drag up = pan up'.
            _panDec += details.focalPointDelta.dy * sensitivity;
          }
        });
      } : null,
      onTap: widget.interactive ? null : () => _openFullscreen(context),
      child: Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: widget.interactive ? double.infinity : 300,
              child: CustomPaint(
                size: Size(double.infinity, widget.interactive ? double.infinity : 300),
                painter: FinderChartPainter(
                  centreRa: _centreRa,
                  centreDec: _centreDec,
                  targetRa: _targetRa,
                  targetDec: _targetDec,
                  fovDeg: _fov,
                  stars: stars,
                  mediumStars: mediumAsync.value ?? [],
                  deepStars: deepAsync.value ?? [],
                  constellations: constellations ?? [],
                  boundaries: bounds ?? [],
                  uncertainPosition: isUncertain,
                  isRadiant: isMeteorShower,
                  horizonPoints: horizonPts,
                  moonData: moonData,
                  targetLabel: event.targetName ?? event.title,
                  colors: chartColors,
                ),
              ),
            ),
          ),
          if (_isPanned && widget.interactive)
            Positioned(
              top: 8,
              right: 8,
              child: GestureDetector(
                onTap: _recenter,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: const Icon(Icons.my_location, color: Colors.white70, size: 20),
                ),
              ),
            ),
          if (!widget.interactive)
            Positioned(
              bottom: 8,
              right: 8,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Icon(Icons.fullscreen, color: Colors.white54, size: 20),
              ),
            ),
        ],
      ),
    );
  }

  void _openFullscreen(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _FullscreenFinderChart(event: widget.event),
      ),
    );
  }

  Widget _noChartMessage(String message) {
    return Container(
      height: 300,
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Center(
        child: Text(
          message,
          style: const TextStyle(color: Colors.white54, fontSize: 14),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

/// Near-fullscreen finder chart with pan/zoom enabled.
class _FullscreenFinderChart extends StatelessWidget {
  final AstroEvent event;
  const _FullscreenFinderChart({required this.event});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          event.targetName ?? event.title,
          style: const TextStyle(fontSize: 16),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: FinderChart(event: event, interactive: true),
        ),
      ),
    );
  }
}
