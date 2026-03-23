import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../settings/domain/user_settings.dart';
import '../domain/astro_event.dart';
import 'finder_chart.dart';

/// Full-detail view for a single astronomical event, including a finder chart.
class EventDetailScreen extends ConsumerWidget {
  final AstroEvent event;

  const EventDetailScreen({super.key, required this.event});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: Text(event.title),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // --- Finder chart ---
          FinderChart(event: event),
          const SizedBox(height: 4),
          Center(
            child: Text(
              'Pinch to zoom · Drag to pan',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: Colors.white38),
            ),
          ),

          const SizedBox(height: 20),

          // --- Category chip ---
          Wrap(
            spacing: 8,
            children: [
              Chip(
                avatar: Icon(_categoryIcon(event.category), size: 16),
                label: Text(_categoryLabel(event.category)),
              ),
              if (event.magnitude != null)
                Chip(
                  label: Text(
                      'mag ${event.magnitude!.toStringAsFixed(1)}'),
                ),
            ],
          ),

          const SizedBox(height: 16),

          // --- Description ---
          Text(
            event.description,
            style: Theme.of(context).textTheme.bodyMedium,
          ),

          const SizedBox(height: 16),
          const Divider(),

          // --- Position data ---
          _SectionTitle('Position'),
          if (event.raDeg != null && event.decDeg != null) ...[
            _DetailRow('RA', _formatRA(event.raDeg!)),
            _DetailRow('Dec', _formatDec(event.decDeg!)),
          ],
          if (event.altitudeDeg != null)
            _DetailRow(
                'Altitude', '${event.altitudeDeg!.toStringAsFixed(1)}°'),
          if (event.azimuthDeg != null)
            _DetailRow(
                'Azimuth', '${event.azimuthDeg!.toStringAsFixed(1)}° (${_azDir(event.azimuthDeg!)})'),
          if (event.raDeg == null &&
              event.decDeg == null &&
              event.altitudeDeg == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: Text('No position data available.',
                  style: TextStyle(color: Colors.white38)),
            ),

          const SizedBox(height: 8),
          const Divider(),

          // --- Timing ---
          _SectionTitle('Timing'),
          _DetailRow('Event time (UTC)',
              _fmtFull(event.dateTimeUtc)),
          _DetailRow('Event time (local)',
              _fmtFull(event.dateTimeUtc.toLocal())),
          if (event.endDateTimeUtc != null) ...[
            _DetailRow('End time (UTC)',
                _fmtFull(event.endDateTimeUtc!)),
            _DetailRow('Duration',
                _fmtDuration(event.endDateTimeUtc!.difference(event.dateTimeUtc))),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  String _formatRA(double deg) {
    final h = deg / 15.0;
    final hours = h.floor();
    final m = (h - hours) * 60;
    final mins = m.floor();
    final s = (m - mins) * 60;
    return '${hours}h ${mins}m ${s.toStringAsFixed(1)}s';
  }

  String _formatDec(double deg) {
    final sign = deg >= 0 ? '+' : '';
    final absDeg = deg.abs();
    final d = absDeg.floor();
    final m = ((absDeg - d) * 60).floor();
    final s = ((absDeg - d) * 3600 - m * 60);
    return '$sign$d° $m\' ${s.toStringAsFixed(1)}"';
  }

  String _azDir(double az) {
    const dirs = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    final idx = ((az + 22.5) % 360 / 45).floor();
    return dirs[idx];
  }

  String _fmtFull(DateTime dt) {
    final y = dt.year;
    final mo = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final mi = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    final tz = dt.isUtc ? 'UTC' : '';
    return '$y-$mo-$d $h:$mi:$s $tz';
  }

  String _fmtDuration(Duration d) {
    if (d.inHours > 0) {
      final m = d.inMinutes % 60;
      return '${d.inHours}h ${m}m';
    }
    return '${d.inMinutes}m';
  }

  IconData _categoryIcon(EventCategory c) {
    switch (c) {
      case EventCategory.lunarPhases:
        return Icons.nightlight_round;
      case EventCategory.meteorShowers:
        return Icons.grain;
      case EventCategory.planetRiseSet:
        return Icons.public;
      case EventCategory.issPasses:
        return Icons.satellite_alt;
      case EventCategory.eclipses:
        return Icons.lens_blur;
      case EventCategory.variableStars:
        return Icons.auto_awesome;
      case EventCategory.comets:
        return Icons.blur_on;
      case EventCategory.asteroids:
        return Icons.circle_outlined;
      case EventCategory.exoplanetTransits:
        return Icons.trip_origin;
      case EventCategory.solarFlares:
        return Icons.wb_sunny;
      case EventCategory.transients:
        return Icons.flash_on;
    }
  }

  String _categoryLabel(EventCategory c) {
    switch (c) {
      case EventCategory.lunarPhases:
        return 'Lunar Phase';
      case EventCategory.meteorShowers:
        return 'Meteor Shower';
      case EventCategory.planetRiseSet:
        return 'Planet';
      case EventCategory.issPasses:
        return 'ISS Pass';
      case EventCategory.eclipses:
        return 'Eclipse';
      case EventCategory.variableStars:
        return 'Variable Star';
      case EventCategory.comets:
        return 'Comet';
      case EventCategory.asteroids:
        return 'Asteroid';
      case EventCategory.exoplanetTransits:
        return 'Exoplanet Transit';
      case EventCategory.solarFlares:
        return 'Solar Flare';
      case EventCategory.transients:
        return 'Transient';
    }
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Text(
        title,
        style: Theme.of(context)
            .textTheme
            .titleSmall
            ?.copyWith(color: Colors.white70),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  const _DetailRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(label,
                style: const TextStyle(color: Colors.white54)),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}
