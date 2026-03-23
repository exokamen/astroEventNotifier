import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../settings/domain/user_settings.dart';
import '../domain/astro_event.dart';
import '../domain/bright_star.dart';
import '../domain/constellation_lines.dart';
import 'finder_chart_painter.dart';

/// Provider that loads and caches the bright-star catalog from assets.
final brightStarCatalogProvider = FutureProvider<List<BrightStar>>((ref) async {
  final raw = await rootBundle.loadString('assets/data/bright_stars.json');
  final list = jsonDecode(raw) as List;
  return list.map((e) => BrightStar.fromJson(e as Map<String, dynamic>)).toList();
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

/// Interactive finder chart widget for an astronomical event.
///
/// Shows a stereographic star chart centred on the event's RA/Dec with
/// pinch-to-zoom and pan. Black background, white stars, red crosshair
/// at the target.
class FinderChart extends ConsumerStatefulWidget {
  final AstroEvent event;

  const FinderChart({super.key, required this.event});

  @override
  ConsumerState<FinderChart> createState() => _FinderChartState();
}

class _FinderChartState extends ConsumerState<FinderChart> {
  double _fov = 40.0; // initial field of view in degrees
  double _panRa = 0; // pan offset in RA degrees
  double _panDec = 0; // pan offset in Dec degrees
  double _lastScale = 1.0;

  static const double _minFov = 5.0;
  static const double _maxFov = 120.0;

  double get _centreRa => (widget.event.raDeg ?? 0) + _panRa;
  double get _centreDec => (widget.event.decDeg ?? 0) + _panDec;

  @override
  Widget build(BuildContext context) {
    final catalogAsync = ref.watch(brightStarCatalogProvider);
    final constAsync = ref.watch(constellationLinesProvider);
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
    if (stars == null) {
      return const SizedBox(
        height: 300,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    // Determine horizon Dec if event altitude is low.
    double? horizonDec;
    if (event.altitudeDeg != null && event.altitudeDeg! < 20) {
      horizonDec = _centreDec - event.altitudeDeg!;
    }

    return GestureDetector(
      onScaleStart: (_) {
        _lastScale = 1.0;
      },
      onScaleUpdate: (details) {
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
            _panDec -= details.focalPointDelta.dy * sensitivity;
            _panDec = _panDec.clamp(-90.0, 90.0);
          }
        });
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          height: 300,
          child: CustomPaint(
            size: const Size(double.infinity, 300),
            painter: FinderChartPainter(
              centreRa: _centreRa,
              centreDec: _centreDec,
              fovDeg: _fov,
              stars: stars,
              constellations: constellations ?? [],
              uncertainPosition: isUncertain,
              isRadiant: isMeteorShower,
              horizonDecDeg: horizonDec,
              targetLabel: event.title,
            ),
          ),
        ),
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
