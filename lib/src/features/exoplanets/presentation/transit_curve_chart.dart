import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../domain/transit_curve_model.dart';

/// Renders an exoplanet transit light curve using [TransitCurveModel].
///
/// X-axis: time from mid-transit (hours).
/// Y-axis: relative flux (1.0 at out-of-transit, dip during transit).
class TransitCurveChart extends StatelessWidget {
  final TransitCurveModel model;

  const TransitCurveChart({super.key, required this.model});

  @override
  Widget build(BuildContext context) {
    final curve = model.computeCurve(nPoints: 400);
    if (curve.isEmpty) return const SizedBox.shrink();

    final spots = curve.map((pt) => FlSpot(pt.$1, pt.$2)).toList();

    // Determine axis ranges.
    final minFlux =
        curve.map((pt) => pt.$2).reduce(math.min);
    final depth = 1.0 - minFlux;

    // Y-axis: pad above 1.0 and below minimum.
    final yMin = (minFlux - depth * 0.3).clamp(0.0, 1.0);
    final yMax = 1.0 + depth * 0.15;

    final xMin = curve.first.$1;
    final xMax = curve.last.$1;

    // Depth annotation.
    final depthPpm = model.transitDepthPpm;
    final depthPct = depthPpm / 1e4;
    final depthText = depthPpm >= 1000
        ? '${depthPct.toStringAsFixed(2)}%'
        : '${depthPpm.toStringAsFixed(0)} ppm';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Text(
            'Transit Light Curve',
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(color: Colors.white70),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            'Transit depth: $depthText  •  Duration: ${_fmtDuration(model.transitDurationHours)}',
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
        ),
        SizedBox(
          height: 200,
          child: Padding(
            padding: const EdgeInsets.only(right: 16, top: 8),
            child: LineChart(
              LineChartData(
                minX: xMin,
                maxX: xMax,
                minY: yMin,
                maxY: yMax,
                clipData: const FlClipData.all(),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: true,
                  drawHorizontalLine: true,
                  horizontalInterval: _yInterval(depth),
                  verticalInterval: _xInterval(xMax - xMin),
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: Colors.white10,
                    strokeWidth: 0.5,
                  ),
                  getDrawingVerticalLine: (_) => FlLine(
                    color: Colors.white10,
                    strokeWidth: 0.5,
                  ),
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(
                    axisNameWidget: const Text(
                      'Hours from mid-transit',
                      style: TextStyle(color: Colors.white38, fontSize: 10),
                    ),
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: _xInterval(xMax - xMin),
                      reservedSize: 22,
                      getTitlesWidget: (value, meta) {
                        if (value == meta.min || value == meta.max) {
                          return const SizedBox.shrink();
                        }
                        return Text(
                          value.toStringAsFixed(1),
                          style: const TextStyle(
                              color: Colors.white38, fontSize: 10),
                        );
                      },
                    ),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: _yInterval(depth),
                      reservedSize: 48,
                      getTitlesWidget: (value, meta) {
                        if (value == meta.min || value == meta.max) {
                          return const SizedBox.shrink();
                        }
                        return Text(
                          value.toStringAsFixed(4),
                          style: const TextStyle(
                              color: Colors.white38, fontSize: 9),
                        );
                      },
                    ),
                  ),
                ),
                borderData: FlBorderData(
                  show: true,
                  border: Border.all(color: Colors.white12),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    curveSmoothness: 0.1,
                    color: Colors.cyanAccent,
                    barWidth: 2,
                    isStrokeCapRound: true,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(
                      show: true,
                      color: Colors.cyanAccent.withAlpha(20),
                    ),
                  ),
                ],
                extraLinesData: ExtraLinesData(
                  verticalLines: [
                    // Mid-transit marker.
                    VerticalLine(
                      x: 0,
                      color: Colors.amber.withAlpha(100),
                      strokeWidth: 1,
                      dashArray: [4, 4],
                      label: VerticalLineLabel(
                        show: true,
                        alignment: Alignment.topRight,
                        style: const TextStyle(
                            color: Colors.amber, fontSize: 9),
                        labelResolver: (_) => 'Mid',
                      ),
                    ),
                  ],
                  horizontalLines: [
                    // Baseline flux = 1.0.
                    HorizontalLine(
                      y: 1.0,
                      color: Colors.white24,
                      strokeWidth: 0.5,
                      dashArray: [6, 3],
                    ),
                  ],
                ),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipItems: (spots) => spots
                        .map(
                          (s) => LineTooltipItem(
                            't=${s.x.toStringAsFixed(2)}h\nF=${s.y.toStringAsFixed(5)}',
                            const TextStyle(
                                color: Colors.white, fontSize: 10),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ),
            ),
          ),
        ),
        // References
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'Mandel & Agol (2002) · Claret & Bloemen (2011) · exoplanet.eu',
            style: TextStyle(
              color: Colors.white.withAlpha(60),
              fontSize: 9,
              fontStyle: FontStyle.italic,
            ),
          ),
        ),
      ],
    );
  }

  double _xInterval(double range) {
    if (range <= 2) return 0.5;
    if (range <= 6) return 1.0;
    if (range <= 12) return 2.0;
    return 4.0;
  }

  double _yInterval(double depth) {
    if (depth <= 0.001) return 0.0002;
    if (depth <= 0.005) return 0.001;
    if (depth <= 0.02) return 0.005;
    return 0.01;
  }

  String _fmtDuration(double hours) {
    final h = hours.floor();
    final m = ((hours - h) * 60).round();
    if (h > 0) return '${h}h ${m}m';
    return '${m}m';
  }
}
