import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../custom_targets/application/custom_targets_provider.dart';
import '../../exoplanets/domain/transit_curve_model.dart';
import '../../exoplanets/presentation/transit_curve_chart.dart';
import '../../settings/application/settings_provider.dart';
import '../../settings/domain/user_settings.dart';
import '../../weather/application/weather_provider.dart';
import '../../weather/domain/hourly_weather.dart';
import '../application/night_profile_provider.dart';
import '../domain/astro_event.dart';
import '../domain/observability_score.dart';
import 'altitude_chart.dart';
import 'finder_chart.dart';
import '../../references/domain/references.dart';
import '../../time/application/time_coordinate_provider.dart';

/// Full-detail view for a single astronomical event, including a finder chart.
class EventDetailScreen extends ConsumerWidget {
  final AstroEvent event;

  const EventDetailScreen({super.key, required this.event});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final forecastMap = ref.watch(hourlyForecastProvider).value ?? {};
    final nightProfileAsync = ref.watch(nightProfileProvider(event));
    final useUtc = ref.watch(settingsProvider).useUtc;

    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: Text(event.title),
      actions: [
          if (event.raDeg != null && event.decDeg != null)
            IconButton(
              icon: const Icon(Icons.schedule),
              tooltip: 'Use in Time Calculator',
              onPressed: () {
                ref
                    .read(timeCoordinateTargetProvider.notifier)
                    .select(TimeCoordTarget(
                  name: event.targetName ?? event.title,
                  raDeg: event.raDeg!,
                  decDeg: event.decDeg!,
                ));
                context.go('/time');
              },
            ),
          if (event.category == EventCategory.customTargets)
            IconButton(
              icon: const Icon(Icons.delete),
              tooltip: 'Delete custom event',
              onPressed: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Delete event?'),
                    content: const Text(
                        'This custom event will be permanently removed.'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(false),
                        child: const Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(true),
                        child: const Text('Delete'),
                      ),
                    ],
                  ),
                );
                if (confirmed == true) {
                  ref
                      .read(customTargetsProvider.notifier)
                      .remove(event.id);
                  if (context.mounted) Navigator.of(context).pop();
                }
              },
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // --- Finder chart ---
          FinderChart(event: event),
          const SizedBox(height: 4),
          Center(
            child: Text(
              'Tap to expand',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: Theme.of(context).colorScheme.outline),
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
              if (event.spectralType != null)
                Chip(
                  label: Text('Sp: ${event.spectralType}'),
                ),
            ],
          ),

          const SizedBox(height: 16),

          // --- Description ---
          Text(
            event.description,
            style: Theme.of(context).textTheme.bodyMedium,
          ),

          // --- Transit light curve (exoplanet transits only) ---
          if (event.category == EventCategory.exoplanetTransits)
            _TransitSection(event: event, useUtc: useUtc),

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
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text('No position data available.',
                  style: TextStyle(color: Theme.of(context).colorScheme.outline)),
            ),

          const SizedBox(height: 8),
          const Divider(),

          // --- Timing ---
          _SectionTitle('Timing'),
          _DetailRow('Event time',
              _fmtFull(useUtc ? event.dateTimeUtc : event.dateTimeUtc.toLocal())),
          if (event.endDateTimeUtc != null) ...[
            _DetailRow('End time',
                _fmtFull(useUtc ? event.endDateTimeUtc! : event.endDateTimeUtc!.toLocal())),
            _DetailRow('Duration',
                _fmtDuration(event.endDateTimeUtc!.difference(event.dateTimeUtc))),
          ],

          // --- Weather ---
          if (forecastMap.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Divider(),
            _WeatherSection(
              forecastMap: forecastMap,
              eventTimeUtc: event.dateTimeUtc,
            ),
          ],

          // --- Observability score ---
          if (event.observabilityScore != null) ...[
            const SizedBox(height: 8),
            const Divider(),
            _SectionTitle('Observability'),
            _ObservabilityBreakdown(score: event.observabilityScore!),
          ],
          // --- Altitude profile chart ---
          if (nightProfileAsync.hasValue &&
              nightProfileAsync.value != null) ...[  
            const SizedBox(height: 8),
            const Divider(),
            AltitudeChart(profile: nightProfileAsync.value!, event: event),
          ],

          // --- Data sources ---
          const SizedBox(height: 8),
          const Divider(),
          _ReferencesFooter(
            refs: referencesForCategory(event.category),
            extra: const [
              Reference('Swiss Ephemeris (Astrodienst AG)',
                  url: 'https://www.astro.com/swisseph/',
                  note: 'Ephemeris engine'),
              Reference('Open-Meteo', url: 'https://open-meteo.com/',
                  note: 'Weather data'),
            ],
          ),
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
      case EventCategory.customTargets:
        return Icons.my_location;
    }
  }

  String _categoryLabel(EventCategory c) {
    switch (c) {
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
      case EventCategory.customTargets:
        return 'Custom Target';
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
        style: Theme.of(context).textTheme.titleSmall,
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
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}

class _WeatherSection extends StatelessWidget {
  final Map<DateTime, HourlyWeather> forecastMap;
  final DateTime eventTimeUtc;

  const _WeatherSection({
    required this.forecastMap,
    required this.eventTimeUtc,
  });

  @override
  Widget build(BuildContext context) {
    final nowUtc = DateTime.now().toUtc();
    final nowKey = DateTime.utc(nowUtc.year, nowUtc.month, nowUtc.day, nowUtc.hour);
    final eventKey = DateTime.utc(
      eventTimeUtc.year,
      eventTimeUtc.month,
      eventTimeUtc.day,
      eventTimeUtc.hour,
    );

    final current = forecastMap[nowKey];
    final atEvent = forecastMap[eventKey];

    if (current == null && atEvent == null) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Text(
            'Weather',
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        if (current != null) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text('Now', style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 13)),
          ),
          _weatherRow(current),
        ],
        if (atEvent != null && eventKey != nowKey) ...[
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text('At event time', style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 13)),
          ),
          _weatherRow(atEvent),
        ],
      ],
    );
  }

  Widget _weatherRow(HourlyWeather w) {
    return Wrap(
      spacing: 16,
      runSpacing: 4,
      children: [
        _chip(Icons.thermostat, '${w.temperatureC.toStringAsFixed(1)} °C'),
        _chip(Icons.water_drop_outlined, '${w.humidityPct} %'),
        _chip(Icons.air, '${w.windSpeedKmh.toStringAsFixed(0)} km/h ${w.windDirection}'),
        _chip(Icons.cloud_outlined, '${w.cloudCoverPct} %'),
      ],
    );
  }

  Widget _chip(IconData icon, String text) {
    return Builder(builder: (context) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(width: 4),
          Text(text, style: const TextStyle(fontSize: 13)),
        ],
      );
    });
  }
}

class _ObservabilityBreakdown extends StatelessWidget {
  final ObservabilityScore score;
  const _ObservabilityBreakdown({required this.score});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Star rating + total
        Row(
          children: [
            ...List.generate(5, (i) {
              final pos = i + 1;
              final IconData icon;
              if (score.starRating >= pos) {
                icon = Icons.star;
              } else if (score.starRating >= pos - 0.5) {
                icon = Icons.star_half;
              } else {
                icon = Icons.star_border;
              }
              final isLight = Theme.of(context).brightness == Brightness.light;
              final fillColor = isLight
                  ? const Color(0xFFB26A00)
                  : Theme.of(context).colorScheme.tertiary;
              final outlineColor = isLight
                  ? Theme.of(context).colorScheme.onSurfaceVariant
                  : Theme.of(context).colorScheme.tertiary;
              return Icon(
                icon,
                size: 20,
                color: icon == Icons.star_border ? outlineColor : fillColor,
              );
            }),
            const SizedBox(width: 8),
            Text(
              '${score.total.toStringAsFixed(0)} / 100',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
        const SizedBox(height: 8),
        _ScoreRow('Altitude', score.altitudeScore, 40),
        _ScoreRow('Moon', score.moonScore, 30),
        _ScoreRow('Dark sky', score.twilightScore, 20),
        _ScoreRow('Cloud cover', score.cloudScore, 10,
            unavailable: !score.hasWeather),
      ],
    );
  }
}

class _ScoreRow extends StatelessWidget {
  final String label;
  final double value;
  final int max;
  final bool unavailable;
  const _ScoreRow(this.label, this.value, this.max,
      {this.unavailable = false});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fraction = (!unavailable && max > 0) ? value / max : 0.0;
    final dimmed = unavailable;
    return Opacity(
      opacity: dimmed ? 0.35 : 1.0,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            SizedBox(
              width: 100,
              child: Text(label,
                  style: TextStyle(color: cs.onSurfaceVariant)),
            ),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: fraction,
                  minHeight: 8,
                  backgroundColor: cs.outlineVariant.withAlpha(40),
                  valueColor: AlwaysStoppedAnimation(
                      dimmed ? cs.outlineVariant : _barColor(fraction, cs)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 48,
              child: Text(
                dimmed ? 'N/A' : '${value.toStringAsFixed(0)}/$max',
                textAlign: TextAlign.end,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Color _barColor(double fraction, ColorScheme cs) {
    // Observatory mode: all-red palette.
    if ((cs.primary.r * 255).round() > 150 && (cs.primary.g * 255).round() < 30) {
      if (fraction >= 0.75) return cs.primary;
      if (fraction >= 0.45) return cs.secondary;
      return cs.error;
    }
    if (fraction >= 0.75) return Colors.green;
    if (fraction >= 0.45) return Colors.amber;
    return Colors.redAccent;
  }
}

// ---------------------------------------------------------------------------
// Exoplanet transit section: light curve, parameters, NASA Exoplanet Archive link
// ---------------------------------------------------------------------------

class _TransitSection extends StatelessWidget {
  final AstroEvent event;
  final bool useUtc;
  const _TransitSection({required this.event, required this.useUtc});

  @override
  Widget build(BuildContext context) {
    final data = event.extraData;
    if (data == null) return const SizedBox.shrink();

    final hasCurve = data['hasTransitCurveParams'] == true;
    final rpRjup = (data['planetRadiusRjup'] as num?)?.toDouble();
    final rsRsun = (data['starRadiusRsun'] as num?)?.toDouble();
    final incDeg = (data['inclinationDeg'] as num?)?.toDouble();
    final aAu = (data['semiMajorAxisAu'] as num?)?.toDouble();
    final ecc = (data['eccentricity'] as num?)?.toDouble() ?? 0.0;
    final wDeg = (data['omegaDeg'] as num?)?.toDouble();
    final bParam = (data['impactParameter'] as num?)?.toDouble();
    final teff = (data['starTeffK'] as num?)?.toDouble();
    final period = (data['periodDays'] as num?)?.toDouble();
    final archiveUrl = data['archiveUrl'] as String?;
    final midMsEpoch = data['midTransitUtcMs'] as int?;
    final midTransitUtc = midMsEpoch != null
        ? DateTime.fromMillisecondsSinceEpoch(midMsEpoch, isUtc: true)
        : null;

    // Build the transit curve model if parameters are available.
    TransitCurveModel? model;
    if (hasCurve && rpRjup != null && rsRsun != null && incDeg != null && aAu != null && period != null) {
      final candidate = TransitCurveModel.fromPhysical(
        planetRadiusRjup: rpRjup,
        starRadiusRsun: rsRsun,
        inclinationDeg: incDeg,
        semiMajorAxisAu: aAu,
        periodDays: period,
        starTeffK: teff,
        ecc: ecc,
        omegaDeg: wDeg,
        impactParameter: bParam,
      );
      if (candidate.isValid) model = candidate;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        const Divider(),

        // --- Transit light curve ---
        if (model != null && midTransitUtc != null)
          TransitCurveChart(
            model: model,
            midTransitUtc: midTransitUtc,
            useUtc: useUtc,
          )
        else if (model != null)
          TransitCurveChart(
            model: model,
            midTransitUtc: event.dateTimeUtc,
            useUtc: useUtc,
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Insufficient data for transit curve '
              '(need planet radius, star radius, inclination).',
              style: TextStyle(color: Theme.of(context).colorScheme.outline, fontSize: 12),
            ),
          ),

        const SizedBox(height: 8),
        const Divider(),

        // --- Transit Parameters ---
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Text(
            'Transit Parameters',
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        if (model != null) ...[
          _DetailRow('Rp/Rs', model.rpRs.toStringAsFixed(4)),
          _DetailRow('Transit depth', '${model.transitDepthPpm.toStringAsFixed(0)} ppm '
              '(${(model.transitDepthPpm / 1e4).toStringAsFixed(3)}%)'),
          _DetailRow('a/Rs', model.aRs.toStringAsFixed(2)),
        ],
        if (rpRjup != null) ...[
          _DetailRow('Planet radius',
              '${rpRjup.toStringAsFixed(3)} R\u2C7C  '
              '(${(rpRjup * 11.209).toStringAsFixed(2)} R\u2295)'),
        ],
        if (rsRsun != null)
          _DetailRow('Star radius', '${rsRsun.toStringAsFixed(3)} R\u2609'),
        if (incDeg != null)
          _DetailRow('Inclination', '${incDeg.toStringAsFixed(2)}°'),
        if (bParam != null)
          _DetailRow('Impact param', bParam.toStringAsFixed(3)),
        if (aAu != null)
          _DetailRow('Semi-major axis', '${aAu.toStringAsFixed(5)} AU'),
        if (ecc > 0.0)
          _DetailRow('Eccentricity', ecc.toStringAsFixed(4)),
        if (wDeg != null && ecc > 0.001)
          _DetailRow('ω (arg. periastron)', '${wDeg.toStringAsFixed(1)}°'),
        if (teff != null)
          _DetailRow('Star Teff', '${teff.toStringAsFixed(0)} K'),
        if (period != null)
          _DetailRow('Orbital period', '${period.toStringAsFixed(6)} d'),

        // --- NASA Exoplanet Archive link ---
        if (archiveUrl != null) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('View on NASA Exoplanet Archive'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.primary,
                side: BorderSide(color: Theme.of(context).colorScheme.primary, width: 0.5),
              ),
              onPressed: () => launchUrl(
                Uri.parse(archiveUrl),
                mode: LaunchMode.externalApplication,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Compact reference footer for data-source attribution.
// ---------------------------------------------------------------------------

class _ReferencesFooter extends StatelessWidget {
  final List<Reference> refs;
  final List<Reference> extra;
  const _ReferencesFooter({required this.refs, this.extra = const []});

  @override
  Widget build(BuildContext context) {
    final all = [...refs, ...extra];
    if (all.isEmpty) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Data Sources',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          ...all.map((r) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 1),
                child: GestureDetector(
                  onTap: r.url != null
                      ? () => launchUrl(Uri.parse(r.url!),
                          mode: LaunchMode.externalApplication)
                      : null,
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(
                        text: r.label,
                        style: TextStyle(
                          fontSize: 11,
                          color: r.url != null
                              ? cs.primary
                              : cs.outline,
                          decoration: r.url != null
                              ? TextDecoration.underline
                              : TextDecoration.none,
                          decorationColor: cs.primary.withAlpha(80),
                        ),
                      ),
                      if (r.note != null)
                        TextSpan(
                          text: ' — ${r.note}',
                          style: TextStyle(
                              fontSize: 11, color: cs.outline),
                        ),
                    ]),
                  ),
                ),
              )),
        ],
      ),
    );
  }
}
