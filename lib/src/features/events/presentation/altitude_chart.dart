import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../features/settings/domain/user_settings.dart';
import '../domain/astro_event.dart';
import '../domain/night_profile.dart';

/// Renders an altitude-over-time chart for the surrounding night, showing the
/// target curve, Moon curve, sunset/sunrise lines, twilight shading, and event
/// markers.  A toggle switches between altitude (°) and airmass (inverted Y)
/// views.
class AltitudeChart extends StatefulWidget {
  final NightProfile profile;
  final AstroEvent event;

  const AltitudeChart({super.key, required this.profile, required this.event});

  @override
  State<AltitudeChart> createState() => _AltitudeChartState();
}

class _AltitudeChartState extends State<AltitudeChart> {
  bool _showAirmass = false;

  // Airmass cap — objects at lower altitude are clamped to this value.
  static const double _maxAirmass = 2.5;

  NightProfile get profile => widget.profile;
  AstroEvent get event => widget.event;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final pts = profile.objectPoints;
    if (pts.length < 2) return const SizedBox.shrink();

    // X-axis: minutes since window start.
    final t0 = pts.first.timeUtc;
    double minutesSince(DateTime dt) => dt.difference(t0).inSeconds / 60.0;
    final maxX = minutesSince(pts.last.timeUtc);

    // --- Event marker detection ---
    final isPointEvent = profile.eventStartIdx == profile.eventMidIdx &&
        profile.eventMidIdx == profile.eventEndIdx;

    final markerIndices = {
      profile.eventStartIdx: Colors.green,
      if (!isPointEvent &&
          profile.eventMidIdx != profile.eventStartIdx &&
          profile.eventMidIdx != profile.eventEndIdx)
        profile.eventMidIdx: cs.tertiary,
      if (!isPointEvent && profile.eventEndIdx != profile.eventStartIdx)
        profile.eventEndIdx: Colors.redAccent,
    };

    // --- Shared x-axis features ---
    final sunsetX = minutesSince(profile.sunset);
    final sunriseX = minutesSince(profile.sunrise);
    final rangeAnnotations = _twilightAnnotations(t0);
    final extraLines = ExtraLinesData(
      verticalLines: [
        VerticalLine(
          x: sunsetX,
          color: cs.tertiary.withAlpha(120),
          strokeWidth: 1,
          dashArray: [4, 4],
          label: VerticalLineLabel(
            show: true,
            alignment: Alignment.topRight,
            style: TextStyle(color: cs.tertiary, fontSize: 9),
            labelResolver: (_) => 'Sunset',
          ),
        ),
        VerticalLine(
          x: sunriseX,
          color: cs.tertiary.withAlpha(120),
          strokeWidth: 1,
          dashArray: [4, 4],
          label: VerticalLineLabel(
            show: true,
            alignment: Alignment.topLeft,
            style: TextStyle(color: cs.tertiary, fontSize: 9),
            labelResolver: (_) => 'Sunrise',
          ),
        ),
        ..._eventVerticalLines(minutesSince, markerIndices, isPointEvent, cs),
      ],
    );

    final chartData = _showAirmass
        ? _buildAirmassData(
            t0, minutesSince, maxX, rangeAnnotations, extraLines, markerIndices, cs)
        : _buildAltitudeData(
            t0, minutesSince, maxX, rangeAnnotations, extraLines, markerIndices, cs);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header row with mode toggle
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Row(
            children: [
              Text(
                _showAirmass ? 'Airmass Profile' : 'Altitude Profile',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const Spacer(),
              GestureDetector(
                onTap: () => setState(() => _showAirmass = !_showAirmass),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: cs.outlineVariant.withAlpha(30),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: cs.outlineVariant),
                  ),
                  child: Text(
                    _showAirmass ? 'Show altitude' : 'Show airmass',
                    style: TextStyle(color: cs.onSurfaceVariant, fontSize: 10),
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 260,
          child: LineChart(chartData),
        ),
        // Legend + Moon illumination
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            children: [
              _legendDot(cs.onSurface, 'Target'),
              const SizedBox(width: 12),
              _legendDot(Colors.amber, 'Moon'),
              const Spacer(),
              Text(
                'Moon: ${(profile.moonIllumination * 100).toStringAsFixed(0)}% illum',
                style: TextStyle(color: cs.outline, fontSize: 11),
              ),
            ],
          ),
        ),
        // Event marker legend
        Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 4),
          child: Row(
            children: [
              _legendDot(
                  Colors.green, isPointEvent ? _pointEventLabel() : 'Start'),
              const SizedBox(width: 12),
              if (!isPointEvent &&
                  profile.eventMidIdx != profile.eventStartIdx &&
                  profile.eventMidIdx != profile.eventEndIdx) ...[
                _legendDot(cs.tertiary, 'Mid'),
                const SizedBox(width: 12),
              ],
              if (!isPointEvent &&
                  profile.eventEndIdx != profile.eventStartIdx)
                _legendDot(Colors.redAccent, 'End'),
            ],
          ),
        ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Altitude chart data
  // -------------------------------------------------------------------------

  LineChartData _buildAltitudeData(
    DateTime t0,
    double Function(DateTime) minutesSince,
    double maxX,
    RangeAnnotations rangeAnnotations,
    ExtraLinesData extraLines,
    Map<int, Color> markerIndices,
    ColorScheme cs,
  ) {
    final pts = profile.objectPoints;
    double minAlt = 0, maxAlt = 90;
    for (final p in pts) {
      if (p.altitudeDeg < minAlt) minAlt = p.altitudeDeg;
      if (p.altitudeDeg > maxAlt) maxAlt = p.altitudeDeg;
    }
    for (final p in profile.moonPoints) {
      if (p.altitudeDeg > maxAlt) maxAlt = p.altitudeDeg;
    }
    minAlt = (minAlt / 10).floor() * 10.0;
    maxAlt = ((maxAlt / 10).ceil() * 10.0).clamp(30, 90);

    final objectSpots = pts
        .map((p) => FlSpot(minutesSince(p.timeUtc), p.altitudeDeg))
        .toList();
    final moonSpots = profile.moonPoints
        .map((p) => FlSpot(minutesSince(p.timeUtc), p.altitudeDeg))
        .toList();

    return LineChartData(
      minX: 0,
      maxX: maxX,
      minY: minAlt,
      maxY: maxAlt,
      clipData: const FlClipData.all(),
      gridData: FlGridData(
        show: true,
        drawVerticalLine: false,
        horizontalInterval: 15,
        getDrawingHorizontalLine: (value) {
          if (value == 0) {
            return FlLine(
                color: cs.outline, strokeWidth: 1.5, dashArray: [4, 4]);
          }
          return FlLine(color: cs.outlineVariant.withAlpha(30), strokeWidth: 0.5);
        },
      ),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(),
        rightTitles: const AxisTitles(),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 36,
            interval: 15,
            getTitlesWidget: (value, meta) => Text(
              '${value.toInt()}°',
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 10),
            ),
          ),
        ),
        bottomTitles: _buildTimeTitles(t0, maxX, cs),
      ),
      borderData: FlBorderData(show: false),
      rangeAnnotations: rangeAnnotations,
      extraLinesData: extraLines,
      lineBarsData: [
        // Target curve
        LineChartBarData(
          spots: objectSpots,
          isCurved: true,
          curveSmoothness: 0.2,
          color: cs.onSurface,
          barWidth: 2.5,
          isStrokeCapRound: true,
          dotData: FlDotData(
            show: true,
            checkToShowDot: (spot, barData) {
              final idx = barData.spots.indexOf(spot);
              return markerIndices.containsKey(idx);
            },
            getDotPainter: (spot, percent, barData, idx) {
              final color = markerIndices[idx] ?? cs.onSurface;
              return FlDotCirclePainter(
                radius: 4,
                color: color,
                strokeWidth: 1.5,
                strokeColor: cs.onSurface,
              );
            },
          ),
          belowBarData: BarAreaData(),
        ),
        // Moon curve
        LineChartBarData(
          spots: moonSpots,
          isCurved: true,
          curveSmoothness: 0.2,
          color: Colors.amber,
          barWidth: 2.0,
          isStrokeCapRound: true,
          dashArray: [6, 4],
          dotData: const FlDotData(show: false),
          belowBarData: BarAreaData(),
        ),
      ],
      lineTouchData: LineTouchData(
        handleBuiltInTouches: true,
        touchTooltipData: LineTouchTooltipData(
          getTooltipItems: (touchedSpots) {
            return touchedSpots.map((spot) {
              final dt = t0.add(Duration(seconds: (spot.x * 60).round()));
              final local = dt.toLocal();
              final hh = local.hour.toString().padLeft(2, '0');
              final mm = local.minute.toString().padLeft(2, '0');
              final label = spot.barIndex == 0 ? 'Target' : 'Moon';
              return LineTooltipItem(
                '$label: ${spot.y.toStringAsFixed(1)}°\n$hh:$mm',
                TextStyle(
                  color: spot.barIndex == 0 ? cs.onSurface : Colors.amber,
                  fontSize: 11,
                ),
              );
            }).toList();
          },
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Airmass chart data
  // Y-axis is inverted (airmass=1 at top, higher at bottom).  This is
  // achieved by plotting y = -airmass so fl_chart's natural ordering puts
  // the best value (-1) at the top of the axis.
  // -------------------------------------------------------------------------

  LineChartData _buildAirmassData(
    DateTime t0,
    double Function(DateTime) minutesSince,
    double maxX,
    RangeAnnotations rangeAnnotations,
    ExtraLinesData extraLines,
    Map<int, Color> markerIndices,
    ColorScheme cs,
  ) {
    // Build x-position → color map so we can match dots by time
    // (segments skip below-horizon points, so index-based lookup won't work).
    final markerXs = <double, Color>{};
    final allPts = profile.objectPoints;
    for (final entry in markerIndices.entries) {
      final idx = entry.key;
      if (idx >= 0 && idx < allPts.length) {
        markerXs[minutesSince(allPts[idx].timeUtc)] = entry.value;
      }
    }

    final objectSegs =
        _buildAirmassSegments(profile.objectPoints, minutesSince);
    final moonSegs = _buildAirmassSegments(profile.moonPoints, minutesSince);
    final numObjBars = objectSegs.length;

    // Y-axis caps at _maxAirmass; objects above that scroll off the top.
    final chartMax = _maxAirmass;

    return LineChartData(
      minX: 0,
      maxX: maxX,
      minY: -chartMax,
      maxY: -1.0,
      clipData: const FlClipData.all(),
      gridData: FlGridData(
        show: true,
        drawVerticalLine: false,
        horizontalInterval: 0.1,
        getDrawingHorizontalLine: (_) =>
            FlLine(color: cs.outlineVariant.withAlpha(30), strokeWidth: 0.5),
      ),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(),
        rightTitles: const AxisTitles(),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 36,
            interval: 0.2,
            getTitlesWidget: (value, meta) => Text(
              (-value).toStringAsFixed(1),
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 10),
            ),
          ),
        ),
        bottomTitles: _buildTimeTitles(t0, maxX, cs),
      ),
      borderData: FlBorderData(show: false),
      rangeAnnotations: rangeAnnotations,
      extraLinesData: extraLines,
      lineBarsData: [
        ...objectSegs.map(
          (spots) => LineChartBarData(
            spots: spots,
            isCurved: true,
            curveSmoothness: 0.2,
            color: cs.onSurface,
            barWidth: 2.5,
            isStrokeCapRound: true,
            dotData: markerXs.isEmpty
                ? const FlDotData(show: false)
                : FlDotData(
                    show: true,
                    checkToShowDot: (spot, _) =>
                        markerXs.containsKey(spot.x),
                    getDotPainter: (spot, percent, barData, idx) {
                      final color = markerXs[spot.x] ?? cs.onSurface;
                      return FlDotCirclePainter(
                        radius: 4,
                        color: color,
                        strokeWidth: 1.5,
                        strokeColor: cs.onSurface,
                      );
                    },
                  ),
            belowBarData: BarAreaData(),
          ),
        ),
        ...moonSegs.map(
          (spots) => LineChartBarData(
            spots: spots,
            isCurved: true,
            curveSmoothness: 0.2,
            color: Colors.amber,
            barWidth: 2.0,
            isStrokeCapRound: true,
            dashArray: [6, 4],
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(),
          ),
        ),
      ],
      lineTouchData: LineTouchData(
        handleBuiltInTouches: true,
        touchTooltipData: LineTouchTooltipData(
          getTooltipItems: (touchedSpots) {
            return touchedSpots.map((spot) {
              final dt = t0.add(Duration(seconds: (spot.x * 60).round()));
              final local = dt.toLocal();
              final hh = local.hour.toString().padLeft(2, '0');
              final mm = local.minute.toString().padLeft(2, '0');
              final isTarget = spot.barIndex < numObjBars;
              final label = isTarget ? 'Target' : 'Moon';
              return LineTooltipItem(
                '$label: ${(-spot.y).toStringAsFixed(2)}\n$hh:$mm',
                TextStyle(
                  color: isTarget ? cs.onSurface : Colors.amber,
                  fontSize: 11,
                ),
              );
            }).toList();
          },
        ),
      ),
    );
  }

  /// Splits [pts] into continuous above-horizon segments, converting each
  /// altitude to an inverted airmass FlSpot (y = -airmass).
  List<List<FlSpot>> _buildAirmassSegments(
      List<AltitudePoint> pts, double Function(DateTime) toMin) {
    final segments = <List<FlSpot>>[];
    List<FlSpot>? current;
    for (final p in pts) {
      if (p.altitudeDeg <= 0) {
        if (current != null && current.isNotEmpty) {
          segments.add(current);
          current = null;
        }
      } else {
        final am = 1.0 / math.sin(p.altitudeDeg * math.pi / 180.0);
        current ??= [];
        current.add(FlSpot(toMin(p.timeUtc), -am));
      }
    }
    if (current != null && current.isNotEmpty) segments.add(current);
    return segments;
  }

  // -------------------------------------------------------------------------
  // Shared helpers
  // -------------------------------------------------------------------------

  AxisTitles _buildTimeTitles(DateTime t0, double maxX, ColorScheme cs) {
    return AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 24,
        interval: _xLabelInterval(maxX),
        getTitlesWidget: (value, meta) {
          final dt = t0.add(Duration(seconds: (value * 60).round()));
          final local = dt.toLocal();
          final hh = local.hour.toString().padLeft(2, '0');
          final mm = local.minute.toString().padLeft(2, '0');
          return Text(
            '$hh:$mm',
            style: TextStyle(color: cs.onSurfaceVariant, fontSize: 10),
          );
        },
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Twilight shading
  // -------------------------------------------------------------------------

  RangeAnnotations _twilightAnnotations(DateTime t0) {
    final cs = Theme.of(context).colorScheme;
    // Use theme-aware twilight shading.
    // Observatory: dark red tints. Light: subtle grays. Dark: blue-purple.
    final isObservatory = (cs.primary.r * 255).round() > 150 && (cs.primary.g * 255).round() < 30;
    final isLight = Theme.of(context).brightness == Brightness.light;

    Color twilightColor(double sunAlt) {
      if (sunAlt > 0) return Colors.transparent;
      if (isObservatory) {
        if (sunAlt > -6) return const Color(0x30200000);
        if (sunAlt > -12) return const Color(0x50180000);
        if (sunAlt > -18) return const Color(0x70100000);
        return const Color(0x90080000);
      }
      if (isLight) {
        if (sunAlt > -6) return const Color(0x15000030);
        if (sunAlt > -12) return const Color(0x25000040);
        if (sunAlt > -18) return const Color(0x35000050);
        return const Color(0x45000060);
      }
      // Dark theme — original blue-purple tints.
      if (sunAlt > -6) return const Color(0x40304060);
      if (sunAlt > -12) return const Color(0x60182040);
      if (sunAlt > -18) return const Color(0x80101830);
      return const Color(0xA0080C20);
    }

    final bands = <VerticalRangeAnnotation>[];
    final sunPts = profile.sunPoints;
    for (var i = 0; i < sunPts.length - 1; i++) {
      final x1 = sunPts[i].timeUtc.difference(t0).inSeconds / 60.0;
      final x2 = sunPts[i + 1].timeUtc.difference(t0).inSeconds / 60.0;
      bands.add(VerticalRangeAnnotation(
        x1: x1, x2: x2, color: twilightColor(sunPts[i].altitudeDeg),
      ));
    }
    return RangeAnnotations(verticalRangeAnnotations: bands);
  }

  // -------------------------------------------------------------------------
  // Misc helpers
  // -------------------------------------------------------------------------

  static double _xLabelInterval(double maxX) {
    if (maxX <= 240) return 30;
    if (maxX <= 480) return 60;
    return 120;
  }

  /// Thin vertical lines at event start/mid/end positions.
  List<VerticalLine> _eventVerticalLines(
    double Function(DateTime) minutesSince,
    Map<int, Color> markerIndices,
    bool isPointEvent,
    ColorScheme cs,
  ) {
    final pts = profile.objectPoints;
    final lines = <VerticalLine>[];

    if (isPointEvent) {
      final idx = profile.eventStartIdx;
      if (idx >= 0 && idx < pts.length) {
        final color = markerIndices[idx] ?? cs.onSurfaceVariant;
        lines.add(VerticalLine(
          x: minutesSince(pts[idx].timeUtc),
          color: color.withAlpha(90),
          strokeWidth: 1,
          dashArray: [3, 3],
          label: VerticalLineLabel(
            show: true,
            alignment: Alignment.bottomRight,
            style: TextStyle(color: color, fontSize: 8),
            labelResolver: (_) => _pointEventLabel(),
          ),
        ));
      }
      return lines;
    }

    final labels = {
      profile.eventStartIdx: 'Start',
      if (profile.eventMidIdx != profile.eventStartIdx &&
          profile.eventMidIdx != profile.eventEndIdx)
        profile.eventMidIdx: 'Mid',
      if (profile.eventEndIdx != profile.eventStartIdx)
        profile.eventEndIdx: 'End',
    };
    for (final entry in labels.entries) {
      final idx = entry.key;
      if (idx < 0 || idx >= pts.length) continue;
      final color = markerIndices[idx] ?? cs.onSurfaceVariant;
      lines.add(VerticalLine(
        x: minutesSince(pts[idx].timeUtc),
        color: color.withAlpha(90),
        strokeWidth: 1,
        dashArray: [3, 3],
        label: VerticalLineLabel(
          show: true,
          alignment: Alignment.bottomRight,
          style: TextStyle(color: color, fontSize: 8),
          labelResolver: (_) => entry.value,
        ),
      ));
    }
    return lines;
  }

  String _pointEventLabel() {
    return switch (event.category) {
      EventCategory.exoplanetTransits => 'Mid-transit',
      EventCategory.variableStars => 'Extremum',
      EventCategory.eclipses => 'Maximum',
      EventCategory.meteorShowers => 'Peak',
      EventCategory.planetRiseSet => 'Transit',
      EventCategory.issPasses => 'Pass',
      EventCategory.comets => 'Closest Approach',
      EventCategory.asteroids => 'Closest Approach',
      EventCategory.customTargets => 'Event',
    };
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 11)),
      ],
    );
  }
}
