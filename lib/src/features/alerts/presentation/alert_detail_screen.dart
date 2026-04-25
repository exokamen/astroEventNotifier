import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../ephemeris/application/ephemeris_provider.dart';
import '../../events/application/night_profile_provider.dart';
import '../../events/domain/astro_event.dart';
import '../../events/presentation/altitude_chart.dart';
import '../../events/presentation/finder_chart.dart';
import '../../location/application/location_provider.dart';
import '../../settings/application/settings_provider.dart';
import '../../settings/domain/user_settings.dart';
import '../../weather/application/weather_provider.dart';
import '../../weather/domain/hourly_weather.dart';
import '../domain/alert_type.dart';
import '../domain/transient_alert.dart';
import '../../references/domain/references.dart';
import '../../time/application/time_coordinate_provider.dart';

/// Full-detail view for a transient alert, visually consistent with
/// [EventDetailScreen]. Shows finder chart, coordinates, magnitude,
/// altitude/airmass chart, and an external link to the source.
class AlertDetailScreen extends ConsumerWidget {
  final TransientAlert alert;

  const AlertDetailScreen({super.key, required this.alert});

  /// Convert a [TransientAlert] into a synthetic [AstroEvent] so we can
  /// reuse the existing [FinderChart], [AltitudeChart], and
  /// [nightProfileProvider] unchanged.
  AstroEvent _toAstroEvent() {
    return AstroEvent(
      id: alert.id,
      title: alert.title,
      description: alert.body,
      category: EventCategory.customTargets, // generic category
      dateTimeUtc: alert.eventTime ?? alert.receivedAt,
      raDeg: alert.raDeg,
      decDeg: alert.decDeg,
      magnitude: alert.magnitude,
      targetName: _shortTargetName(alert),
    );
  }

  /// Extract the shortest meaningful target name from the alert title.
  /// Examples:
  ///   "ALeRCE: SN Ia candidate ZTF24abcdefg" → "ZTF24abcdefg"
  ///   "GCN: SWIFT BAT GUANO — 2026-03-15 12:34:56" → "SWIFT BAT GUANO"
  ///   "Solar Flare: X1.5-class" → "X1.5-class"
  ///   "Geomagnetic Storm: Kp 7" → "Kp 7"
  static String _shortTargetName(TransientAlert alert) {
    final t = alert.title;
    // ALeRCE: "... candidate <OID>" — use the OID
    if (alert.source == 'alerce') {
      final match = RegExp(r'candidate\s+(\S+)').firstMatch(t);
      if (match != null) return match.group(1)!;
    }
    // GCN: "GCN: MISSION — timestamp" — use MISSION part
    if (t.startsWith('GCN:')) {
      var rest = t.substring(4).trim();
      final dashIdx = rest.indexOf('—');
      if (dashIdx > 0) rest = rest.substring(0, dashIdx).trim();
      if (rest.isNotEmpty) return rest;
    }
    // "Solar Flare: X1.5-class" / "Geomagnetic Storm: Kp 7" — after colon
    final colonIdx = t.indexOf(':');
    if (colonIdx > 0 && colonIdx < t.length - 1) {
      return t.substring(colonIdx + 1).trim();
    }
    return t;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syntheticEvent = _toAstroEvent();
    final useUtc = ref.watch(settingsProvider).useUtc;
    final hasCoords = alert.raDeg != null && alert.decDeg != null;
    final nightProfileAsync = hasCoords
        ? ref.watch(nightProfileProvider(syntheticEvent))
        : const AsyncValue<dynamic>.data(null);
    final forecastMap = ref.watch(hourlyForecastProvider).value ?? {};

    // Compute current altitude/azimuth for the alert target.
    double? currentAlt;
    double? currentAz;
    if (hasCoords) {
      final ephReady = ref.watch(ephemerisInitProvider);
      final loc = ref.watch(locationProvider).value;
      if (ephReady.hasValue && loc != null) {
        final service = ref.read(ephemerisServiceProvider);
        final now = DateTime.now().toUtc();
        final pos = service.horizontalPositionFromRaDec(
          alert.raDeg!,
          alert.decDeg!,
          now,
          loc,
        );
        currentAlt = pos.apparentAltitudeDeg;
        currentAz = pos.azimuthDeg;
      }
    }

    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: Text(
          alert.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (hasCoords)
            IconButton(
              icon: const Icon(Icons.schedule),
              tooltip: 'Use in Time Calculator',
              onPressed: () {
                ref
                    .read(timeCoordinateTargetProvider.notifier)
                    .select(TimeCoordTarget(
                  name: _shortTargetName(alert),
                  raDeg: alert.raDeg!,
                  decDeg: alert.decDeg!,
                ));
                context.go('/time');
              },
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // --- Finder chart ---
          if (hasCoords) ...[
            FinderChart(event: syntheticEvent),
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
          ],

          // --- Alert type chip + magnitude ---
          Wrap(
            spacing: 8,
            children: [
              Chip(
                avatar: Icon(_alertTypeIcon(alert.alertType), size: 16),
                label: Text(alert.alertType.displayName),
              ),
              Chip(
                avatar: Icon(_sourceIcon(alert.source), size: 16),
                label: Text(_sourceLabel(alert.source)),
              ),
              if (alert.magnitude != null)
                Chip(
                  label: Text(
                      'mag ${alert.magnitude!.toStringAsFixed(1)}'),
                ),
            ],
          ),

          const SizedBox(height: 16),

          // --- Description ---
          if (alert.body.isNotEmpty)
            Text(
              alert.body,
              style: Theme.of(context).textTheme.bodyMedium,
            ),

          const SizedBox(height: 16),
          const Divider(),

          // --- Position data ---
          _SectionTitle('Position'),
          if (hasCoords) ...[
            _DetailRow('RA', _formatRA(alert.raDeg!)),
            _DetailRow('Dec', _formatDec(alert.decDeg!)),
          ],
          if (currentAlt != null)
            _DetailRow(
                'Current altitude', '${currentAlt.toStringAsFixed(1)}°'),
          if (currentAz != null)
            _DetailRow(
                'Current azimuth',
                '${currentAz.toStringAsFixed(1)}° (${_azDir(currentAz)})'),
          if (!hasCoords)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text('No position data available.',
                  style: TextStyle(color: Theme.of(context).colorScheme.outline)),
            ),

          const SizedBox(height: 8),
          const Divider(),

          // --- Timing ---
          _SectionTitle('Timing'),
          if (alert.eventTime != null)
            _DetailRow('Event detected',
                _fmtFull(useUtc ? alert.eventTime! : alert.eventTime!.toLocal())),
          _DetailRow('Alert received',
              _fmtFull(useUtc ? alert.receivedAt : alert.receivedAt.toLocal())),

          // --- Weather ---
          if (forecastMap.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Divider(),
            _WeatherSection(
              forecastMap: forecastMap,
              eventTimeUtc: alert.eventTime ?? alert.receivedAt,
            ),
          ],

          // --- Altitude profile chart ---
          if (nightProfileAsync.hasValue &&
              nightProfileAsync.value != null) ...[
            const SizedBox(height: 8),
            const Divider(),
            AltitudeChart(
                profile: nightProfileAsync.value!, event: syntheticEvent),
          ],

          // --- External links ---
          if (alert.url.isNotEmpty || alert.missionUrl.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 8),
            if (alert.url.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _openUrl(alert.url),
                    icon: const Icon(Icons.open_in_new),
                    label: Text(alert.missionUrl.isNotEmpty
                        ? 'View notice / report'
                        : 'More details on ${_sourceName(alert)}'),
                  ),
                ),
              ),
            if (alert.missionUrl.isNotEmpty &&
                alert.missionUrl != alert.url)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _openUrl(alert.missionUrl),
                  icon: const Icon(Icons.rocket_launch_outlined),
                  label: Text('${_sourceName(alert)} mission page'),
                ),
              ),
          ],

          // --- Data sources ---
          const SizedBox(height: 8),
          const Divider(),
          _ReferencesFooter(refs: referencesForAlertType(alert.alertType)),

          const SizedBox(height: 24),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  IconData _alertTypeIcon(AlertType type) {
    return switch (type) {
      AlertType.grb => Icons.flash_on,
      AlertType.gw => Icons.waves,
      AlertType.frb => Icons.cell_tower,
      AlertType.supernova => Icons.auto_awesome,
      AlertType.solarFlare => Icons.wb_sunny,
      AlertType.geomagnetic => Icons.public,
      AlertType.alerceSn => Icons.auto_awesome,
      AlertType.alerceNova => Icons.new_releases,
    };
  }

  IconData _sourceIcon(String source) {
    return switch (source) {
      'gcn' => Icons.satellite_alt,
      'noaa' => Icons.wb_sunny_outlined,
      'alerce' => Icons.psychology,
      _ => Icons.info_outline,
    };
  }

  String _sourceLabel(String source) {
    return switch (source) {
      'gcn' => 'GCN',
      'noaa' => 'NOAA SWPC',
      'alerce' => 'ALeRCE/ZTF',
      _ => source.toUpperCase(),
    };
  }

  String _sourceName(TransientAlert alert) {
    return switch (alert.source) {
      'gcn' => 'GCN (NASA)',
      'noaa' => 'NOAA SWPC',
      'alerce' => 'ALeRCE',
      _ => alert.source.toUpperCase(),
    };
  }

  void _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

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
}

// ---------------------------------------------------------------------------
// Shared helper widgets (same style as EventDetailScreen)
// ---------------------------------------------------------------------------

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
    final nowKey =
        DateTime.utc(nowUtc.year, nowUtc.month, nowUtc.day, nowUtc.hour);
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
            child: Text('Now',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 13)),
          ),
          _weatherRow(current),
        ],
        if (atEvent != null && eventKey != nowKey) ...[
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text('At event time',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 13)),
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
        _chip(Icons.air,
            '${w.windSpeedKmh.toStringAsFixed(0)} km/h ${w.windDirection}'),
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

// ---------------------------------------------------------------------------
// Compact reference footer for data-source attribution.
// ---------------------------------------------------------------------------

class _ReferencesFooter extends StatelessWidget {
  final List<Reference> refs;
  const _ReferencesFooter({required this.refs});

  @override
  Widget build(BuildContext context) {
    if (refs.isEmpty) return const SizedBox.shrink();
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
          ...refs.map((r) => Padding(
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
