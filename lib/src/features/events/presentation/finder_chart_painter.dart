import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../domain/bright_star.dart';
import '../domain/constellation_lines.dart';

/// Stereographic projection painter that renders a patch of sky
/// centred on a target RA/Dec with background stars, constellation
/// stick figures, a North arrow, and a scale bar.
class FinderChartPainter extends CustomPainter {
  final double centreRa;
  final double centreDec;
  final double targetRa;
  final double targetDec;
  final double fovDeg;
  final List<BrightStar> stars;
  final List<ConstellationLines> constellations;
  final bool uncertainPosition;
  final bool isRadiant;
  final double? horizonDecDeg;
  final String? targetLabel;

  FinderChartPainter({
    required this.centreRa,
    required this.centreDec,
    required this.targetRa,
    required this.targetDec,
    required this.fovDeg,
    required this.stars,
    required this.constellations,
    this.uncertainPosition = false,
    this.isRadiant = false,
    this.horizonDecDeg,
    this.targetLabel,
  });

  // Build a HIP → (ra, dec) lookup once per paint.
  late final Map<int, BrightStar> _hipIndex = {
    for (final s in stars) s.hip: s,
  };

  static double _deg2rad(double d) => d * math.pi / 180.0;

  Offset? _project(double raDeg, double decDeg) {
    final ra0 = _deg2rad(centreRa);
    final dec0 = _deg2rad(centreDec);
    final ra = _deg2rad(raDeg);
    final dec = _deg2rad(decDeg);

    final cosDec = math.cos(dec);
    final sinDec = math.sin(dec);
    final cosDec0 = math.cos(dec0);
    final sinDec0 = math.sin(dec0);
    final dRa = ra - ra0;
    final cosDRa = math.cos(dRa);

    final cosC = sinDec0 * sinDec + cosDec0 * cosDec * cosDRa;
    if (cosC < 0) return null;

    final k = 2.0 / (1.0 + cosC);
    final x = -k * cosDec * math.sin(dRa);
    final y = k * (cosDec0 * sinDec - sinDec0 * cosDec * cosDRa);

    final halfFovRad = _deg2rad(fovDeg / 2.0);
    final scale = 2.0 * math.tan(halfFovRad / 2.0);
    final nx = x / scale;
    final ny = y / scale;

    if (nx * nx + ny * ny > 1.0) return null;
    return Offset(nx, -ny);
  }

  /// Like [_project] but does not discard points outside the FOV circle.
  /// Returns null only for the back-hemisphere (cosC < 0).
  Offset? _projectUnclamped(double raDeg, double decDeg) {
    final ra0 = _deg2rad(centreRa);
    final dec0 = _deg2rad(centreDec);
    final ra = _deg2rad(raDeg);
    final dec = _deg2rad(decDeg);

    final cosDec = math.cos(dec);
    final sinDec = math.sin(dec);
    final cosDec0 = math.cos(dec0);
    final sinDec0 = math.sin(dec0);
    final dRa = ra - ra0;
    final cosDRa = math.cos(dRa);

    final cosC = sinDec0 * sinDec + cosDec0 * cosDec * cosDRa;
    if (cosC < 0) return null;

    final k = 2.0 / (1.0 + cosC);
    final x = -k * cosDec * math.sin(dRa);
    final y = k * (cosDec0 * sinDec - sinDec0 * cosDec * cosDRa);

    final halfFovRad = _deg2rad(fovDeg / 2.0);
    final scale = 2.0 * math.tan(halfFovRad / 2.0);
    return Offset(x / scale, -(y / scale));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final radius = math.min(cx, cy) - 16; // leave margin for labels

    // --- Background ---
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.black);

    // --- Chart circle ---
    canvas.drawCircle(
      Offset(cx, cy),
      radius,
      Paint()
        ..color = Colors.white24
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    // --- Coordinate grid ---
    _drawGrid(canvas, cx, cy, radius);

    // --- Constellation lines ---
    _drawConstellations(canvas, cx, cy, radius);

    // --- Stars ---
    _drawStars(canvas, cx, cy, radius);

    // --- Horizon line ---
    if (horizonDecDeg != null) _drawHorizon(canvas, cx, cy, radius);

    // --- Target marker ---
    _drawTarget(canvas, cx, cy, radius);

    // --- North arrow ---
    _drawNorthArrow(canvas, cx, cy, radius);

    // --- Scale bar ---
    _drawScaleBar(canvas, cx, cy, radius);
  }

  void _drawGrid(Canvas canvas, double cx, double cy, double radius) {
    final gridPaint = Paint()
      ..color = const Color(0x55FFFFFF) // 33% opacity white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5;

    // Dec circles every 10°
    for (double dDec = -80; dDec <= 80; dDec += 10) {
      final path = Path();
      bool started = false;
      for (double ra = 0; ra < 360; ra += 1) {
        final p = _project(ra, dDec);
        if (p == null) continue;
        final px = cx + p.dx * radius;
        final py = cy + p.dy * radius;
        if (!started) {
          path.moveTo(px, py);
          started = true;
        } else {
          path.lineTo(px, py);
        }
      }
      canvas.drawPath(path, gridPaint);
    }

    // RA lines every 30° (2h)
    for (double ra = 0; ra < 360; ra += 30) {
      final path = Path();
      bool started = false;
      for (double dec = -90; dec <= 90; dec += 1) {
        final p = _project(ra, dec);
        if (p == null) continue;
        final px = cx + p.dx * radius;
        final py = cy + p.dy * radius;
        if (!started) {
          path.moveTo(px, py);
          started = true;
        } else {
          path.lineTo(px, py);
        }
      }
      canvas.drawPath(path, gridPaint);
    }
  }

  void _drawStars(Canvas canvas, double cx, double cy, double radius) {
    final starPaint = Paint()..color = Colors.white;

    for (final star in stars) {
      final p = _project(star.ra, star.dec);
      if (p == null) continue;

      final px = cx + p.dx * radius;
      final py = cy + p.dy * radius;

      // Size scales inversely with magnitude.
      // mag -1.5 → ~4px, mag 5.5 → ~0.8px
      final r = math.max(0.8, 4.0 - (star.vmag * 0.5));
      canvas.drawCircle(Offset(px, py), r, starPaint);

      // Label bright named stars.
      if (star.name.isNotEmpty && star.vmag <= 2.0) {
        final tp = TextPainter(
          text: TextSpan(
            text: star.name,
            style: const TextStyle(
              color: Colors.white54,
              fontSize: 9,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(px + r + 2, py - tp.height / 2));
      }
    }
  }

  void _drawTarget(Canvas canvas, double cx, double cy, double radius) {
    final p = _project(targetRa, targetDec);
    if (p == null) return;

    final px = cx + p.dx * radius;
    final py = cy + p.dy * radius;

    if (isRadiant) {
      // Meteor shower radiant: draw a shaded radial region (~5° radius).
      final radiantFrac = (5.0 / fovDeg) * 2.0;
      final radiantR = radiantFrac * radius;
      final gradient = RadialGradient(
        colors: [
          Colors.amber.withValues(alpha: 0.35),
          Colors.amber.withValues(alpha: 0.0),
        ],
      );
      final radiantPaint = Paint()
        ..shader = gradient.createShader(
          Rect.fromCircle(center: Offset(px, py), radius: radiantR),
        );
      canvas.drawCircle(Offset(px, py), radiantR, radiantPaint);

      // Label
      _paintLabel(canvas, px, py + radiantR + 4, targetLabel ?? 'Radiant');
    } else if (uncertainPosition) {
      // Uncertain position: dashed circle.
      final uncertainR = (10.0 / fovDeg) * 2.0 * radius;
      final dashPaint = Paint()
        ..color = Colors.orangeAccent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      _drawDashedCircle(canvas, Offset(px, py), uncertainR, dashPaint);
      _paintLabel(canvas, px, py + uncertainR + 4, targetLabel ?? '~Area');
    } else {
      // Precise position: crosshair.
      final crossPaint = Paint()
        ..color = Colors.redAccent
        ..strokeWidth = 1.5;
      const arm = 10.0;
      canvas.drawLine(Offset(px - arm, py), Offset(px + arm, py), crossPaint);
      canvas.drawLine(Offset(px, py - arm), Offset(px, py + arm), crossPaint);

      // Small circle at centre.
      final circlePaint = Paint()
        ..color = Colors.redAccent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      canvas.drawCircle(Offset(px, py), 6, circlePaint);

      if (targetLabel != null) {
        // Place label above-right, clear of the crosshair arms (arm=10) and circle (r=6).
        _paintLabel(canvas, px + 18, py - 20, targetLabel!);
      }
    }
  }

  void _paintLabel(Canvas canvas, double x, double y, String text) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          color: Colors.amber,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(x - tp.width / 2, y));
  }

  void _drawDashedCircle(
      Canvas canvas, Offset center, double r, Paint paint) {
    const dashLen = 6.0;
    const gapLen = 4.0;
    final circumference = 2 * math.pi * r;
    final totalDashes = (circumference / (dashLen + gapLen)).floor();
    final anglePerDash = 2 * math.pi / totalDashes;

    for (int i = 0; i < totalDashes; i++) {
      final startAngle = i * anglePerDash;
      final sweepAngle = anglePerDash * (dashLen / (dashLen + gapLen));
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: r),
        startAngle,
        sweepAngle,
        false,
        paint,
      );
    }
  }

  void _drawConstellations(
      Canvas canvas, double cx, double cy, double radius) {
    final linePaint = Paint()
      ..color = const Color(0xAA42A5F5) // semi-translucent blue
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    final labelStyle = TextStyle(
      color: const Color(0xAA42A5F5),
      fontSize: 9,
      fontWeight: FontWeight.w500,
    );

    // Clip constellation lines to the chart circle so segments that
    // extend beyond the FOV are properly trimmed rather than hidden.
    canvas.save();
    canvas.clipPath(
        Path()..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: radius)));

    for (final con in constellations) {
      double sumX = 0, sumY = 0;
      int visible = 0;

      for (final seg in con.segments) {
        final s1 = _hipIndex[seg[0]];
        final s2 = _hipIndex[seg[1]];
        if (s1 == null || s2 == null) continue;

        // Use unclamped projection so a line is still drawn even when
        // one endpoint is outside the FOV — the canvas clip handles it.
        final p1 = _projectUnclamped(s1.ra, s1.dec);
        final p2 = _projectUnclamped(s2.ra, s2.dec);
        if (p1 == null || p2 == null) continue;

        final px1 = cx + p1.dx * radius;
        final py1 = cy + p1.dy * radius;
        final px2 = cx + p2.dx * radius;
        final py2 = cy + p2.dy * radius;

        canvas.drawLine(Offset(px1, py1), Offset(px2, py2), linePaint);

        // Only include points within the FOV for label placement.
        if (p1.dx * p1.dx + p1.dy * p1.dy <= 1.0) {
          sumX += px1;
          sumY += py1;
          visible++;
        }
        if (p2.dx * p2.dx + p2.dy * p2.dy <= 1.0) {
          sumX += px2;
          sumY += py2;
          visible++;
        }
      }

      // Label the constellation near its geometric centre.
      if (visible >= 2) {
        final lx = sumX / visible;
        final ly = sumY / visible;
        final tp = TextPainter(
          text: TextSpan(text: con.abbreviation, style: labelStyle),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(lx - tp.width / 2, ly - tp.height / 2));
      }
    }

    canvas.restore();
  }

  void _drawNorthArrow(
      Canvas canvas, double cx, double cy, double radius) {
    // Draw in top-left corner of the chart.
    final arrowX = cx - radius + 20;
    final arrowY = cy - radius + 20;
    const arrowLen = 22.0;

    final paint = Paint()
      ..color = Colors.white70
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    // Arrow shaft (points up = North).
    canvas.drawLine(
      Offset(arrowX, arrowY + arrowLen),
      Offset(arrowX, arrowY),
      paint,
    );
    // Arrowhead.
    final headPaint = Paint()
      ..color = Colors.white70
      ..style = PaintingStyle.fill;
    final headPath = Path()
      ..moveTo(arrowX, arrowY - 2)
      ..lineTo(arrowX - 4, arrowY + 6)
      ..lineTo(arrowX + 4, arrowY + 6)
      ..close();
    canvas.drawPath(headPath, headPaint);

    // "N" label.
    final tp = TextPainter(
      text: const TextSpan(
        text: 'N',
        style: TextStyle(
          color: Colors.white70,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(arrowX - tp.width / 2, arrowY - tp.height - 4));

    // East indicator (left on sky chart).
    final ePaint = Paint()
      ..color = Colors.white38
      ..strokeWidth = 1.0;
    canvas.drawLine(
      Offset(arrowX, arrowY + arrowLen / 2),
      Offset(arrowX - 12, arrowY + arrowLen / 2),
      ePaint,
    );
    final etp = TextPainter(
      text: const TextSpan(
        text: 'E',
        style: TextStyle(color: Colors.white38, fontSize: 9),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    etp.paint(
      canvas,
      Offset(arrowX - 12 - etp.width - 2, arrowY + arrowLen / 2 - etp.height / 2),
    );
  }

  void _drawScaleBar(
      Canvas canvas, double cx, double cy, double radius) {
    // Choose a nice scale length based on FOV.
    final scaleDeg = _niceScale(fovDeg / 4);
    final frac = scaleDeg / fovDeg; // fraction of diameter
    final barLen = frac * 2 * radius;

    // Position in bottom-right.
    final barY = cy + radius - 12;
    final barX2 = cx + radius - 12;
    final barX1 = barX2 - barLen;

    final paint = Paint()
      ..color = Colors.white60
      ..strokeWidth = 1.5;

    // Horizontal bar.
    canvas.drawLine(Offset(barX1, barY), Offset(barX2, barY), paint);
    // End ticks.
    canvas.drawLine(Offset(barX1, barY - 3), Offset(barX1, barY + 3), paint);
    canvas.drawLine(Offset(barX2, barY - 3), Offset(barX2, barY + 3), paint);

    // Label.
    final label = scaleDeg >= 1 ? '${scaleDeg.toStringAsFixed(0)}°' : "${(scaleDeg * 60).toStringAsFixed(0)}'";
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(color: Colors.white60, fontSize: 10),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset((barX1 + barX2) / 2 - tp.width / 2, barY - tp.height - 2),
    );
  }

  /// Pick a "nice" round number for the scale bar.
  double _niceScale(double approx) {
    const steps = [0.5, 1, 2, 5, 10, 15, 20, 30, 45];
    for (final s in steps) {
      if (s >= approx * 0.5) return s.toDouble();
    }
    return 45;
  }

  void _drawHorizon(Canvas canvas, double cx, double cy, double radius) {
    if (horizonDecDeg == null) return;

    final horizonPaint = Paint()
      ..color = Colors.green.withValues(alpha: 0.6)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    // Draw the horizon as a Dec circle at horizonDecDeg.
    final path = Path();
    bool started = false;
    for (double ra = 0; ra < 360; ra += 0.5) {
      final p = _project(ra, horizonDecDeg!);
      if (p == null) continue;
      final px = cx + p.dx * radius;
      final py = cy + p.dy * radius;
      if (!started) {
        path.moveTo(px, py);
        started = true;
      } else {
        path.lineTo(px, py);
      }
    }
    if (started) {
      canvas.drawPath(path, horizonPaint);

      // Label
      final tp = TextPainter(
        text: TextSpan(
          text: 'Horizon',
          style: TextStyle(
            color: Colors.green.withValues(alpha: 0.6),
            fontSize: 9,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      // Place label near the left edge of the horizon line.
      final firstP = _project(centreRa + fovDeg / 3, horizonDecDeg!);
      if (firstP != null) {
        tp.paint(
          canvas,
          Offset(cx + firstP.dx * radius, cy + firstP.dy * radius - 12),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant FinderChartPainter old) {
    return old.centreRa != centreRa ||
        old.centreDec != centreDec ||
        old.targetRa != targetRa ||
        old.targetDec != targetDec ||
        old.fovDeg != fovDeg ||
        old.stars != stars ||
        old.constellations != constellations ||
        old.uncertainPosition != uncertainPosition ||
        old.isRadiant != isRadiant;
  }
}
