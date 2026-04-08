import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../ephemeris/data/ephemeris_service.dart';
import '../../settings/domain/user_settings.dart';
import '../domain/bright_star.dart';
import '../domain/constellation_bounds.dart';
import '../domain/constellation_lines.dart';

/// Color palette for the finder chart, driven by the app theme.
class ChartColors {
  final Color sky;
  final Color star;
  final Color starFaded; // dim star labels
  final Color grid;
  final Color constellation;
  final Color boundary;
  final Color horizon;
  final Color horizonFill;
  final Color target;
  final Color targetUncertain;
  final Color targetLabel;
  final Color radiantCenter;
  final Color radiantEdge;
  final Color compass;       // N arrow, scale bar
  final Color compassSecondary; // E indicator
  final Color moonDisc;
  final Color moonShadow;

  const ChartColors({
    required this.sky,
    required this.star,
    required this.starFaded,
    required this.grid,
    required this.constellation,
    required this.boundary,
    required this.horizon,
    required this.horizonFill,
    required this.target,
    required this.targetUncertain,
    required this.targetLabel,
    required this.radiantCenter,
    required this.radiantEdge,
    required this.compass,
    required this.compassSecondary,
    required this.moonDisc,
    required this.moonShadow,
  });

  static const dark = ChartColors(
    sky: Colors.black,
    star: Colors.white,
    starFaded: Colors.white54,
    grid: Color(0x55FFFFFF),
    constellation: Color(0xAA42A5F5),
    boundary: Color(0x33FFFFFF),
    horizon: Color(0x9966BB6A),    // green 60%
    horizonFill: Color(0x1466BB6A), // green 8%
    target: Colors.redAccent,
    targetUncertain: Colors.orangeAccent,
    targetLabel: Colors.amber,
    radiantCenter: Color(0x59FFC107), // amber 35%
    radiantEdge: Color(0x00FFC107),
    compass: Colors.white70,
    compassSecondary: Colors.white38,
    moonDisc: Color(0x80FFFFFF),
    moonShadow: Color(0xB3000000),
  );

  static const light = ChartColors(
    sky: Color(0xFFCCDDEE),        // light blue-grey sky
    star: Color(0xFF111111),
    starFaded: Color(0x88333333),
    grid: Color(0x44666666),
    constellation: Color(0xAA1565C0),
    boundary: Color(0x33888888),
    horizon: Color(0x992E7D32),
    horizonFill: Color(0x142E7D32),
    target: Color(0xFFD32F2F),
    targetUncertain: Color(0xFFE65100),
    targetLabel: Color(0xFFE65100),
    radiantCenter: Color(0x59FF8F00),
    radiantEdge: Color(0x00FF8F00),
    compass: Color(0xB3333333),
    compassSecondary: Color(0x66333333),
    moonDisc: Color(0x80EEEEEE),
    moonShadow: Color(0xB3555555),
  );

  static const observatory = ChartColors(
    sky: Colors.black,
    star: Color(0xFFCC0000),
    starFaded: Color(0x88880000),
    grid: Color(0x44880000),
    constellation: Color(0xAACC0000),
    boundary: Color(0x33880000),
    horizon: Color(0x99AA0000),
    horizonFill: Color(0x14AA0000),
    target: Color(0xFFCC0000),
    targetUncertain: Color(0xFFAA0000),
    targetLabel: Color(0xFFCC0000),
    radiantCenter: Color(0x59CC0000),
    radiantEdge: Color(0x00CC0000),
    compass: Color(0xB3CC0000),
    compassSecondary: Color(0x66880000),
    moonDisc: Color(0x80CC0000),
    moonShadow: Color(0xB3000000),
  );

  static ChartColors forTheme(AppThemeMode mode) => switch (mode) {
    AppThemeMode.system => dark, // resolved at a higher level; fallback to dark
    AppThemeMode.dark => dark,
    AppThemeMode.light => light,
    AppThemeMode.observatory => observatory,
  };
}

/// Stereographic projection painter that renders a patch of sky
/// centred on a target RA/Dec with background stars, constellation
/// stick figures, a North arrow, a scale bar, horizon, and Moon.
class FinderChartPainter extends CustomPainter {
  final double centreRa;
  final double centreDec;
  final double targetRa;
  final double targetDec;
  final double fovDeg;
  final List<BrightStar> stars;
  final List<List<double>> mediumStars; // [ra, dec, mag]
  final List<List<double>> deepStars;   // [ra, dec, mag]
  final List<ConstellationLines> constellations;
  final List<ConstellationBounds> boundaries;
  final bool uncertainPosition;
  final bool isRadiant;
  final List<({double raDeg, double decDeg})>? horizonPoints;
  final MoonChartData? moonData;
  final String? targetLabel;
  final ChartColors colors;

  FinderChartPainter({
    required this.centreRa,
    required this.centreDec,
    required this.targetRa,
    required this.targetDec,
    required this.fovDeg,
    required this.stars,
    this.mediumStars = const [],
    this.deepStars = const [],
    required this.constellations,
    required this.boundaries,
    this.uncertainPosition = false,
    this.isRadiant = false,
    this.horizonPoints,
    this.moonData,
    this.targetLabel,
    this.colors = ChartColors.dark,
  });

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
    if (cosC < 0) return null; // back hemisphere — never visible

    final k = 2.0 / (1.0 + cosC);
    final x = -k * cosDec * math.sin(dRa);
    final y = k * (cosDec0 * sinDec - sinDec0 * cosDec * cosDRa);

    final halfFovRad = _deg2rad(fovDeg / 2.0);
    final scale = 2.0 * math.tan(halfFovRad / 2.0);
    // No circle clamp — let the widget's ClipRRect handle canvas bounds,
    // allowing the chart to fill the full rectangular pane.
    return Offset(x / scale, -(y / scale));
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
    canvas.drawRect(Offset.zero & size, Paint()..color = colors.sky);

    // --- Coordinate grid ---
    _drawGrid(canvas, cx, cy, radius);

    // --- Constellation boundaries ---
    _drawBoundaries(canvas, cx, cy, radius);

    // --- Constellation lines ---
    _drawConstellations(canvas, cx, cy, radius);

    // --- Stars ---
    _drawStars(canvas, cx, cy, radius);

    // --- Horizon line ---
    if (horizonPoints != null && horizonPoints!.isNotEmpty) {
      _drawHorizon(canvas, cx, cy, radius);
    }

    // --- Moon ---
    if (moonData != null) _drawMoon(canvas, cx, cy, radius);

    // --- Target marker ---
    _drawTarget(canvas, cx, cy, radius);

    // --- North arrow ---
    _drawNorthArrow(canvas, cx, cy, radius);

    // --- Scale bar ---
    _drawScaleBar(canvas, cx, cy, radius);
  }

  void _drawGrid(Canvas canvas, double cx, double cy, double radius) {
    final gridPaint = Paint()
      ..color = colors.grid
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
    // ── Continuous magnitude limit based on FOV ──
    // Stars fade in gradually as you zoom in, rather than popping abruptly.
    final double magLim;
    if (fovDeg >= 8) {
      magLim = 6.0;
    } else if (fovDeg <= 0.3) {
      magLim = 10.5;
    } else {
      // Log-linear interpolation: 8° → mag 6.0,  0.3° → mag 10.5
      final logFov = math.log(fovDeg);
      final t = (logFov - math.log(8)) / (math.log(0.3) - math.log(8));
      magLim = 6.0 + t * 4.5;
    }
    final fadeStart = magLim - 1.0; // stars within 1 mag of limit fade in

    // ── Bounding box: account for rectangular canvas aspect ratio ──
    final margin = 1.15;
    final halfDecDeg = fovDeg / 2 * (cy / radius) * margin;
    final halfRaDeg = fovDeg / 2 * (cx / radius) * margin;
    final decMin = centreDec - halfDecDeg;
    final decMax = centreDec + halfDecDeg;
    final cosDec = math.cos(_deg2rad(centreDec.abs().clamp(0, 89)));
    final raHalf = cosDec > 0.01 ? halfRaDeg / cosDec : 180.0;

    // ── FOV-adaptive star sizing ──
    // Smaller dots when zoomed out, larger when zoomed in.
    final zoomFactor =
        math.pow(40.0 / fovDeg, 0.25).clamp(0.5, 2.0) as double;

    final fullPaint = Paint()..color = colors.star;

    // ── Common draw helper ──
    void plotStar(double ra, double dec, double vmag, {String? name}) {
      if (vmag > magLim) return;
      if (dec < decMin || dec > decMax) return;
      final dRa = (ra - centreRa + 540) % 360 - 180;
      if (dRa.abs() > raHalf) return;

      final p = _project(ra, dec);
      if (p == null) return;
      final px = cx + p.dx * radius;
      final py = cy + p.dy * radius;

      final r = math.max(0.4, (3.5 - vmag * 0.3) * zoomFactor);

      if (vmag > fadeStart) {
        final opacity = (magLim - vmag).clamp(0.0, 1.0);
        canvas.drawCircle(
            Offset(px, py), r,
            Paint()..color = colors.star.withValues(alpha: opacity));
      } else {
        canvas.drawCircle(Offset(px, py), r, fullPaint);
      }

      // Label bright named stars.
      if (name != null && name.isNotEmpty && vmag <= 2.0) {
        final tp = TextPainter(
          text: TextSpan(
            text: name,
            style: TextStyle(
              color: colors.starFaded,
              fontSize: 9,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(px + r + 2, py - tp.height / 2));
      }
    }

    // ── Bright stars (always eligible) ──
    for (final star in stars) {
      plotStar(star.ra, star.dec, star.vmag, name: star.name);
    }

    // ── Medium stars (only if mag limit reaches into their range) ──
    if (magLim > 5.5) {
      for (final s in mediumStars) {
        plotStar(s[0], s[1], s[2]);
      }
    }

    // ── Deep stars (only if mag limit reaches into their range) ──
    if (magLim > 7.0) {
      for (final s in deepStars) {
        plotStar(s[0], s[1], s[2]);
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
          colors.radiantCenter,
          colors.radiantEdge,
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
        ..color = colors.targetUncertain
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      _drawDashedCircle(canvas, Offset(px, py), uncertainR, dashPaint);
      _paintLabel(canvas, px, py + uncertainR + 4, targetLabel ?? '~Area');
    } else {
      // Precise position: crosshair.
      final crossPaint = Paint()
        ..color = colors.target
        ..strokeWidth = 1.5;
      const arm = 10.0;
      canvas.drawLine(Offset(px - arm, py), Offset(px + arm, py), crossPaint);
      canvas.drawLine(Offset(px, py - arm), Offset(px, py + arm), crossPaint);

      // Small circle at centre.
      final circlePaint = Paint()
        ..color = colors.target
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
        style: TextStyle(
          color: colors.targetLabel,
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

  void _drawBoundaries(Canvas canvas, double cx, double cy, double radius) {
    final paint = Paint()
      ..color = colors.boundary
      ..strokeWidth = 0.5
      ..style = PaintingStyle.stroke;

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, cx * 2, cy * 2));

    for (final bound in boundaries) {
      for (final ring in bound.rings) {
        if (ring.length < 2) continue;
        final path = Path();
        bool started = false;

        for (int i = 0; i < ring.length; i++) {
          final ra = ring[i][0];
          final dec = ring[i][1];
          final p = _projectUnclamped(ra, dec);
          if (p == null) {
            started = false;
            continue;
          }
          final px = cx + p.dx * radius;
          final py = cy + p.dy * radius;
          if (!started) {
            path.moveTo(px, py);
            started = true;
          } else {
            path.lineTo(px, py);
          }
        }
        canvas.drawPath(path, paint);
      }
    }

    canvas.restore();
  }

  void _drawConstellations(
      Canvas canvas, double cx, double cy, double radius) {
    final linePaint = Paint()
      ..color = colors.constellation
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    final labelStyle = TextStyle(
      color: colors.constellation,
      fontSize: 9,
      fontWeight: FontWeight.w500,
    );

    // Clip to the full canvas rectangle (parent ClipRRect provides the
    // rounded-corner shape; this guards against sub-pixel overdraw).
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, cx * 2, cy * 2));

    for (final con in constellations) {
      double sumX = 0, sumY = 0;
      int visible = 0;

      for (final polyline in con.lines) {
        for (int i = 0; i < polyline.length - 1; i++) {
          final ra1 = polyline[i][0];
          final dec1 = polyline[i][1];
          final ra2 = polyline[i + 1][0];
          final dec2 = polyline[i + 1][1];

          final p1 = _projectUnclamped(ra1, dec1);
          final p2 = _projectUnclamped(ra2, dec2);
          if (p1 == null || p2 == null) continue;

          final px1 = cx + p1.dx * radius;
          final py1 = cy + p1.dy * radius;
          final px2 = cx + p2.dx * radius;
          final py2 = cy + p2.dy * radius;

          canvas.drawLine(Offset(px1, py1), Offset(px2, py2), linePaint);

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
    // Draw in the top-left corner of the canvas.
    const arrowX = 24.0;
    const arrowY = 28.0;
    const arrowLen = 22.0;

    final paint = Paint()
      ..color = colors.compass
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
      ..color = colors.compass
      ..style = PaintingStyle.fill;
    final headPath = Path()
      ..moveTo(arrowX, arrowY - 2)
      ..lineTo(arrowX - 4, arrowY + 6)
      ..lineTo(arrowX + 4, arrowY + 6)
      ..close();
    canvas.drawPath(headPath, headPaint);

    // "N" label.
    final tp = TextPainter(
      text: TextSpan(
        text: 'N',
        style: TextStyle(
          color: colors.compass,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(arrowX - tp.width / 2, arrowY - tp.height - 4));

    // East indicator (left on sky chart).
    final ePaint = Paint()
      ..color = colors.compassSecondary
      ..strokeWidth = 1.0;
    canvas.drawLine(
      Offset(arrowX, arrowY + arrowLen / 2),
      Offset(arrowX - 12, arrowY + arrowLen / 2),
      ePaint,
    );
    final etp = TextPainter(
      text: TextSpan(
        text: 'E',
        style: TextStyle(color: colors.compassSecondary, fontSize: 9),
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

    // Position in bottom-right corner of the full canvas.
    final barY = cy * 2 - 16;
    final barX2 = cx * 2 - 16;
    final barX1 = barX2 - barLen;

    final paint = Paint()
      ..color = colors.compass
      ..strokeWidth = 1.5;

    // Horizontal bar.
    canvas.drawLine(Offset(barX1, barY), Offset(barX2, barY), paint);
    // End ticks.
    canvas.drawLine(Offset(barX1, barY - 3), Offset(barX1, barY + 3), paint);
    canvas.drawLine(Offset(barX2, barY - 3), Offset(barX2, barY + 3), paint);

    // Label.
    String label;
    if (scaleDeg >= 1) {
      label = '${scaleDeg.toStringAsFixed(0)}°';
    } else if (scaleDeg >= 1 / 60) {
      label = "${(scaleDeg * 60).toStringAsFixed(0)}'";
    } else {
      label = '${(scaleDeg * 3600).toStringAsFixed(0)}"';
    }
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(color: colors.compass, fontSize: 10),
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
    // Steps from arcseconds through degrees.
    const steps = [
      1 / 3600, 2 / 3600, 5 / 3600,  10 / 3600, 30 / 3600,  // arcsec
      1 / 60,   2 / 60,   5 / 60,    10 / 60,   30 / 60,     // arcmin
      0.5, 1.0, 2.0, 5.0, 10.0, 15.0, 20.0, 30.0, 45.0,      // degrees
    ];
    for (final s in steps) {
      if (s >= approx * 0.5) return s;
    }
    return 45;
  }

  void _drawHorizon(Canvas canvas, double cx, double cy, double radius) {
    if (horizonPoints == null || horizonPoints!.isEmpty) return;

    final horizonPaint = Paint()
      ..color = colors.horizon
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    final fillPaint = Paint()
      ..color = colors.horizonFill;

    // Project all horizon points.
    final projected = <Offset>[];
    for (final pt in horizonPoints!) {
      final p = _project(pt.raDeg, pt.decDeg);
      if (p != null) {
        projected.add(Offset(cx + p.dx * radius, cy + p.dy * radius));
      }
    }
    if (projected.length < 2) return;

    // Draw the horizon line.
    final path = Path()..moveTo(projected.first.dx, projected.first.dy);
    for (var i = 1; i < projected.length; i++) {
      // Skip huge jumps (wrap-around discontinuities).
      if ((projected[i] - projected[i - 1]).distance < radius * 2) {
        path.lineTo(projected[i].dx, projected[i].dy);
      } else {
        path.moveTo(projected[i].dx, projected[i].dy);
      }
    }
    // Close back to first if no discontinuity.
    if ((projected.last - projected.first).distance < radius * 2) {
      path.lineTo(projected.first.dx, projected.first.dy);
    }
    canvas.drawPath(path, horizonPaint);

    // Semi-transparent fill below horizon.
    // Build a closed polygon over the bottom edge of the canvas.
    final fillPath = Path()..moveTo(projected.first.dx, projected.first.dy);
    for (var i = 1; i < projected.length; i++) {
      if ((projected[i] - projected[i - 1]).distance < radius * 2) {
        fillPath.lineTo(projected[i].dx, projected[i].dy);
      } else {
        // Close to bottom edge, jump, and resume.
        fillPath.lineTo(projected[i - 1].dx, cy * 2);
        fillPath.lineTo(projected[i].dx, cy * 2);
        fillPath.lineTo(projected[i].dx, projected[i].dy);
      }
    }
    fillPath.lineTo(projected.last.dx, cy * 2);
    fillPath.lineTo(projected.first.dx, cy * 2);
    fillPath.close();
    canvas.drawPath(fillPath, fillPaint);

    // Label.
    final tp = TextPainter(
      text: TextSpan(
        text: 'Horizon',
        style: TextStyle(
          color: colors.horizon,
          fontSize: 9,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    // Place near the middle of the visible horizon segment.
    if (projected.length >= 2) {
      final mid = projected[projected.length ~/ 2];
      tp.paint(canvas, Offset(mid.dx - tp.width / 2, mid.dy - 12));
    }
  }

  void _drawMoon(Canvas canvas, double cx, double cy, double radius) {
    final moon = moonData!;
    final p = _project(moon.raDeg, moon.decDeg);
    if (p == null) return;

    final px = cx + p.dx * radius;
    final py = cy + p.dy * radius;

    // Angular diameter → pixel radius.
    final moonFrac = moon.angularDiameterDeg / fovDeg;
    // Enforce a visible minimum so it's always recognizable.
    final moonR = math.max(6.0, moonFrac * radius);

    // ── Draw illuminated disc ──
    // Full Moon disc at alpha 0.5.
    final discPaint = Paint()
      ..color = colors.moonDisc;
    canvas.drawCircle(Offset(px, py), moonR, discPaint);

    // ── Draw phase shadow ──
    // The bright limb PA tells us the direction from Moon center toward the
    // Sun (measured from celestial N through E on the sky).  On our chart,
    // celestial N is up and E is to the left (mirrored).
    // The shadow covers the hemisphere opposite the bright limb.
    if (moon.illumination < 0.99) {
      final paRad = _deg2rad(moon.brightLimbPositionAngleDeg);

      canvas.save();
      canvas.translate(px, py);
      // Celestial N = up, E = left → rotation: -PA (clockwise on canvas)
      // so that the bright limb points toward the Sun direction.
      canvas.rotate(-paRad);

      // After rotation the bright limb faces right (+x).
      // The terminator is an ellipse whose x semi-axis shrinks with phase:
      //   k = cos(phase_angle), where phase_angle = acos(2*illum - 1).
      final k = 2.0 * moon.illumination - 1.0; // -1 (new) to +1 (full)

      // Shadow region: we draw a half-disc on the dark side and adjust with
      // the terminator ellipse.
      final shadowPaint = Paint()
        ..color = colors.moonShadow;

      final shadowPath = Path();
      // Dark half: left semicircle (angles π/2 to 3π/2).
      shadowPath.addArc(
        Rect.fromCircle(center: Offset.zero, radius: moonR),
        math.pi / 2, // start angle
        math.pi,      // sweep
      );
      // Close with the terminator ellipse (from bottom to top).
      // The terminator goes from (0, moonR) to (0, -moonR) via
      // (k*moonR, 0) — an elliptical arc.
      // We approximate with a cubic Bézier.
      const cp = 0.5522847498; // circle approximation constant
      shadowPath.cubicTo(
        k * moonR, moonR * cp,
        k * moonR, -moonR * cp,
        0, -moonR,
      );
      shadowPath.close();

      canvas.drawPath(shadowPath, shadowPaint);
      canvas.restore();
    }

    // ── Moon label ──
    _paintLabel(canvas, px, py + moonR + 4, 'Moon');
  }

  @override
  bool shouldRepaint(covariant FinderChartPainter old) {
    return old.centreRa != centreRa ||
        old.centreDec != centreDec ||
        old.targetRa != targetRa ||
        old.targetDec != targetDec ||
        old.fovDeg != fovDeg ||
        old.stars != stars ||
        old.mediumStars != mediumStars ||
        old.deepStars != deepStars ||
        old.constellations != constellations ||
        old.boundaries != boundaries ||
        old.uncertainPosition != uncertainPosition ||
        old.isRadiant != isRadiant ||
        old.horizonPoints != horizonPoints ||
        old.moonData != moonData ||
        old.colors != colors;
  }
}
