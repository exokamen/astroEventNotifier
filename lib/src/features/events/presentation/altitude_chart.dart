import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../features/settings/domain/user_settings.dart';
import '../domain/astro_event.dart';
import '../domain/night_profile.dart';

/// Renders an altitude-over-time chart for the surrounding night, showing the
/// target object curve, Moon curve, sunset/sunrise lines, twilight shading,
/// and event start/mid/end markers.
class AltitudeChart extends StatelessWidget {
  final NightProfile profile;
  final AstroEvent event;

  const AltitudeChart({super.key, required this.profile, required this.event});

  @override
  Widget build(BuildContext context) {
    final pts = profile.objectPoints;
    if (pts.length < 2) return const SizedBox.shrink();

    // X-axis: minutes since window start.
    final t0 = pts.first.timeUtc;
    double minutesSince(DateTime dt) =>
        dt.difference(t0).inSeconds / 60.0;

    final maxX = minutesSince(pts.last.timeUtc);

    // Y-axis: clamp to sensible range.
    double minAlt = 0;
    double maxAlt = 90;
    for (final p in pts) {
      if (p.altitudeDeg < minAlt) minAlt = p.altitudeDeg;
      if (p.altitudeDeg > maxAlt) maxAlt = p.altitudeDeg;
    }
    for (final p in profile.moonPoints) {
      if (p.altitudeDeg > maxAlt) maxAlt = p.altitudeDeg;
    }
    // Round to nice bounds.
    minAlt = (minAlt / 10).floor() * 10.0;
    maxAlt = ((maxAlt / 10).ceil() * 10.0).clamp(30, 90);

    // --- Build line data ---
    final objectSpots = pts
        .map((p) => FlSpot(minutesSince(p.timeUtc), p.altitudeDeg))
        .toList();

    final moonSpots = profile.moonPoints
        .map((p) => FlSpot(minutesSince(p.timeUtc), p.altitudeDeg))
        .toList();

    // --- Twilight shading via rangeAnnotations ---
    // We'll shade vertical bands based on Sun altitude from sunPoints.
    final rangeAnnotations = _twilightAnnotations(t0, minAlt, maxAlt);

    // --- Vertical lines for sunset / sunrise ---
    final sunsetX = minutesSince(profile.sunset);
    final sunriseX = minutesSince(profile.sunrise);

    // --- Event marker dots ---
    // Determine if this is a point event (single time) or a duration.
    final isPointEvent = profile.eventStartIdx == profile.eventMidIdx &&
        profile.eventMidIdx == profile.eventEndIdx;

    final markerIndices = {
      profile.eventStartIdx: Colors.green,
      if (!isPointEvent &&
          profile.eventMidIdx != profile.eventStartIdx &&
          profile.eventMidIdx != profile.eventEndIdx)
        profile.eventMidIdx: Colors.amber,
      if (!isPointEvent && profile.eventEndIdx != profile.eventStartIdx)
        profile.eventEndIdx: Colors.redAccent,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Text(
            'Altitude Profile',
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(color: Colors.white70),
          ),
        ),
        SizedBox(
          height: 260,
          child: LineChart(
            LineChartData(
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
                    return const FlLine(
                      color: Colors.white38,
                      strokeWidth: 1.5,
                      dashArray: [4, 4],
                    );
                  }
                  return FlLine(
                    color: Colors.white10,
                    strokeWidth: 0.5,
                  );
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
                    getTitlesWidget: (value, meta) {
                      return Text(
                        '${value.toInt()}°',
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 10,
                        ),
                      );
                    },
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 24,
                    interval: _xLabelInterval(maxX),
                    getTitlesWidget: (value, meta) {
                      final dt = t0.add(
                        Duration(seconds: (value * 60).round()),
                      );
                      final local = dt.toLocal();
                      final hh = local.hour.toString().padLeft(2, '0');
                      final mm = local.minute.toString().padLeft(2, '0');
                      return Text(
                        '$hh:$mm',
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 10,
                        ),
                      );
                    },
                  ),
                ),
              ),
              borderData: FlBorderData(show: false),
              rangeAnnotations: rangeAnnotations,
              extraLinesData: ExtraLinesData(
                verticalLines: [
                  VerticalLine(
                    x: sunsetX,
                    color: Colors.orange.withAlpha(120),
                    strokeWidth: 1,
                    dashArray: [4, 4],
                    label: VerticalLineLabel(
                      show: true,
                      alignment: Alignment.topRight,
                      style: const TextStyle(
                        color: Colors.orange,
                        fontSize: 9,
                      ),
                      labelResolver: (_) => 'Sunset',
                    ),
                  ),
                  VerticalLine(
                    x: sunriseX,
                    color: Colors.orange.withAlpha(120),
                    strokeWidth: 1,
                    dashArray: [4, 4],
                    label: VerticalLineLabel(
                      show: true,
                      alignment: Alignment.topLeft,
                      style: const TextStyle(
                        color: Colors.orange,
                        fontSize: 9,
                      ),
                      labelResolver: (_) => 'Sunrise',
                    ),
                  ),
                  // Event time markers on x-axis.
                  ..._eventVerticalLines(
                      minutesSince, markerIndices, isPointEvent),
                ],
              ),
              lineBarsData: [
                // Object curve.
                LineChartBarData(
                  spots: objectSpots,
                  isCurved: true,
                  curveSmoothness: 0.2,
                  color: Colors.white,
                  barWidth: 2.5,
                  isStrokeCapRound: true,
                  dotData: FlDotData(
                    show: true,
                    checkToShowDot: (spot, barData) {
                      final idx = barData.spots.indexOf(spot);
                      return markerIndices.containsKey(idx);
                    },
                    getDotPainter: (spot, percent, barData, idx) {
                      final color = markerIndices[idx] ?? Colors.white;
                      return FlDotCirclePainter(
                        radius: 4,
                        color: color,
                        strokeWidth: 1.5,
                        strokeColor: Colors.white,
                      );
                    },
                  ),
                  belowBarData: BarAreaData(),
                ),
                // Moon curve.
                LineChartBarData(
                  spots: moonSpots,
                  isCurved: true,
                  curveSmoothness: 0.2,
                  color: Colors.amber.withAlpha(100),
                  barWidth: 1.2,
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
                      final dt = t0.add(
                        Duration(seconds: (spot.x * 60).round()),
                      );
                      final local = dt.toLocal();
                      final hh = local.hour.toString().padLeft(2, '0');
                      final mm = local.minute.toString().padLeft(2, '0');
                      final label = spot.barIndex == 0 ? 'Object' : 'Moon';
                      return LineTooltipItem(
                        '$label: ${spot.y.toStringAsFixed(1)}°\n$hh:$mm',
                        TextStyle(
                          color: spot.barIndex == 0
                              ? Colors.white
                              : Colors.amber,
                          fontSize: 11,
                        ),
                      );
                    }).toList();
                  },
                ),
              ),
            ),
          ),
        ),
        // Legend + Moon illumination
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            children: [
              _legendDot(Colors.white, 'Object'),
              const SizedBox(width: 12),
              _legendDot(Colors.amber.withAlpha(150), 'Moon'),
              const Spacer(),
              Text(
                'Moon: ${(profile.moonIllumination * 100).toStringAsFixed(0)}% illum',
                style: const TextStyle(color: Colors.white38, fontSize: 11),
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
                _legendDot(Colors.amber, 'Mid'),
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
  // Twilight shading
  // -------------------------------------------------------------------------

  RangeAnnotations _twilightAnnotations(
    DateTime t0,
    double minAlt,
    double maxAlt,
  ) {
    // Walk sun points and build vertical colour bands.
    // Band colour depends on Sun altitude:
    //   > 0°  → transparent (daytime)
    //  -6°..0° → civil twilight (light blue-grey)
    // -12°..-6° → nautical twilight (darker)
    // -18°..-12° → astronomical twilight (even darker)
    //  < -18° → night (darkest)
    final bands = <VerticalRangeAnnotation>[];
    final sunPts = profile.sunPoints;

    for (var i = 0; i < sunPts.length - 1; i++) {
      final sunAlt = sunPts[i].altitudeDeg;
      final x1 = sunPts[i].timeUtc.difference(t0).inSeconds / 60.0;
      final x2 = sunPts[i + 1].timeUtc.difference(t0).inSeconds / 60.0;

      Color color;
      if (sunAlt > 0) {
        color = Colors.transparent;
      } else if (sunAlt > -6) {
        color = const Color(0x40304060); // civil
      } else if (sunAlt > -12) {
        color = const Color(0x60182040); // nautical
      } else if (sunAlt > -18) {
        color = const Color(0x80101830); // astronomical
      } else {
        color = const Color(0xA0080C20); // full night
      }

      bands.add(VerticalRangeAnnotation(
        x1: x1,
        x2: x2,
        color: color,
      ));
    }

    return RangeAnnotations(verticalRangeAnnotations: bands);
  }

  // -------------------------------------------------------------------------
  // Misc helpers
  // -------------------------------------------------------------------------

  static double _xLabelInterval(double maxX) {
    if (maxX <= 240) return 30; // ≤4h → every 30 min
    if (maxX <= 480) return 60; // ≤8h → every hour
    return 120; // >8h → every 2 hours
  }

  /// Thin vertical lines at event start/mid/end positions.
  List<VerticalLine> _eventVerticalLines(
    double Function(DateTime) minutesSince,
    Map<int, Color> markerIndices,
    bool isPointEvent,
  ) {
    final pts = profile.objectPoints;
    final lines = <VerticalLine>[];
    
    // For point events, only show the single marker with an appropriate label.
    if (isPointEvent) {
      final idx = profile.eventStartIdx;
      if (idx >= 0 && idx < pts.length) {
        final color = markerIndices[idx] ?? Colors.white54;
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
    
    // For duration events, show start/mid/end.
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
      final color = markerIndices[idx] ?? Colors.white54;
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

  /// Get an appropriate label for a single-time event based on its category.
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
        Text(label, style: const TextStyle(color: Colors.white54, fontSize: 11)),
      ],
    );
  }
}
