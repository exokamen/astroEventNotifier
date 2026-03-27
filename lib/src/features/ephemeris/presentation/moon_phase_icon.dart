import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/ephemeris_provider.dart';

// ---------------------------------------------------------------------------
// Provider: current moon phase data (illumination + elongation)
// ---------------------------------------------------------------------------

/// (illumination 0‑1, elongation 0‑360°) for the current UTC instant.
final currentMoonPhaseProvider = Provider<(double, double)?>(
  (ref) {
    final initState = ref.watch(ephemerisInitProvider);
    return initState.whenOrNull(
      data: (_) {
        final svc = ref.read(ephemerisServiceProvider);
        final now = DateTime.now().toUtc();
        return (svc.lunarIllumination(now), svc.lunarElongation(now));
      },
    );
  },
);

// ---------------------------------------------------------------------------
// Widget
// ---------------------------------------------------------------------------

/// Displays the current moon phase as an icon in the AppBar.
class MoonPhaseIcon extends ConsumerWidget {
  const MoonPhaseIcon({super.key, this.size = 22});

  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phase = ref.watch(currentMoonPhaseProvider);
    if (phase == null) return const SizedBox.shrink();

    final (illumination, elongation) = phase;
    // elongation > 180 → waning
    final waning = elongation > 180;

    return Tooltip(
      message: '${(illumination * 100).toStringAsFixed(0)}% illuminated',
      child: CustomPaint(
        size: Size.square(size),
        painter: _MoonPhasePainter(
          illumination: illumination,
          waning: waning,
          color: Theme.of(context).colorScheme.onSurface,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Painter
// ---------------------------------------------------------------------------

class _MoonPhasePainter extends CustomPainter {
  _MoonPhasePainter({
    required this.illumination,
    required this.waning,
    required this.color,
  });

  final double illumination;
  final bool waning;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final c = Offset(r, r);

    // Draw the dark disk (outline).
    final outlinePaint = Paint()
      ..color = color.withAlpha(60)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(c, r, outlinePaint);

    // Draw the lit portion.
    final litPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final path = Path();

    // The terminator is an ellipse whose x-radius = r * |2*illumination - 1|.
    // When illumination < 0.5 it's a crescent; ≥ 0.5 it's gibbous.
    final k = (2 * illumination - 1).clamp(-1.0, 1.0);

    // Start with the lit half-circle (right side for waxing, left for waning).
    if (waning) {
      // Lit half is the left semicircle.
      path.addArc(Rect.fromCircle(center: c, radius: r), pi / 2, pi);
    } else {
      // Lit half is the right semicircle.
      path.addArc(Rect.fromCircle(center: c, radius: r), -pi / 2, pi);
    }

    // Terminator ellipse connecting the two poles.
    final terminatorRx = r * k.abs();
    final terminatorRect = Rect.fromCenter(
      center: c,
      width: terminatorRx * 2,
      height: r * 2,
    );

    if (illumination >= 0.5) {
      // Gibbous: the terminator bulges into the dark half → add it.
      if (waning) {
        // Add right bulge.
        path.addArc(terminatorRect, -pi / 2, pi);
      } else {
        // Add left bulge.
        path.addArc(terminatorRect, pi / 2, pi);
      }
    } else {
      // Crescent: carve the terminator out of the lit half.
      // We need to subtract → use Path.combine.
      final cutout = Path();
      if (waning) {
        cutout.addArc(terminatorRect, pi / 2, pi);
      } else {
        cutout.addArc(terminatorRect, -pi / 2, pi);
      }
      final combined =
          Path.combine(PathOperation.difference, path, cutout);
      canvas.drawPath(combined, litPaint);
      return;
    }

    canvas.drawPath(path, litPaint);
  }

  @override
  bool shouldRepaint(_MoonPhasePainter old) =>
      old.illumination != illumination ||
      old.waning != waning ||
      old.color != color;
}
