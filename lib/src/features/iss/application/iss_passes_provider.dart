import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sweph/sweph.dart';

import '../../ephemeris/application/ephemeris_provider.dart';
import '../../events/application/selected_date_provider.dart';
import '../../events/domain/astro_event.dart';
import '../../location/application/location_provider.dart';
import '../../location/domain/geo_location.dart';
import '../../settings/application/settings_provider.dart';
import '../../settings/domain/user_settings.dart';
import '../data/iss_service.dart';

/// Provides the [IssService] singleton.
final issServiceProvider = Provider<IssService>((ref) {
  return IssService();
});

/// Provides upcoming ISS pass events (visible passes only).
final issPassesProvider =
    NotifierProvider<IssPassesNotifier, AsyncValue<List<AstroEvent>>>(
  IssPassesNotifier.new,
);

class IssPassesNotifier extends Notifier<AsyncValue<List<AstroEvent>>> {
  @override
  AsyncValue<List<AstroEvent>> build() {
    final initState = ref.watch(ephemerisInitProvider);
    final locState = ref.watch(locationProvider);
    ref.watch(settingsProvider.select(
      (s) => (s.minimumAltitude, s.useUtc),
    ));
    final settings = ref.read(settingsProvider);
    ref.watch(selectedDateProvider); // retain dep for midnight rebuild
    final startDate = DateTime.now().toUtc();

    return initState.when(
      data: (_) => locState.when(
        data: (location) {
          _compute(location, settings, startDate);
          try { return state; } catch (_) { return const AsyncValue.loading(); }
        },
        loading: () => const AsyncValue.loading(),
        error: (e, st) => AsyncValue.error(e, st),
      ),
      loading: () => const AsyncValue.loading(),
      error: (e, st) => AsyncValue.error(e, st),
    );
  }

  Future<void> _compute(GeoLocation location, UserSettings settings, DateTime startDate) async {
    try {
      final ephemeris = ref.read(ephemerisServiceProvider);
      final issService = ref.read(issServiceProvider);

      final tle = await issService.fetchIssTle();
      final passes = issService.computePasses(
        tle: tle,
        location: location,
        startUtc: startDate,
        hours: 72,
        minElevationDeg: settings.minimumAltitude,
      );

      final events = <AstroEvent>[];
      for (final pass in passes) {
        final sunAlt = ephemeris
            .horizontalPosition(HeavenlyBody.SE_SUN, pass.maxUtc, location)
            .apparentAltitudeDeg;

        // Visible pass: sun below -6° (civil twilight) at max elevation.
        if (sunAlt > -6.0) continue;

        final dir = _azToCardinal(pass.maxAzimuthDeg);
        final startDt = settings.useUtc ? pass.startUtc : pass.startUtc.toLocal();
        final endDt = settings.useUtc ? pass.endUtc : pass.endUtc.toLocal();
        final tzLabel = settings.useUtc ? ' UTC' : '';
        events.add(AstroEvent(
          id: 'iss_${pass.maxUtc.millisecondsSinceEpoch}',
          title: 'ISS Pass',
          description:
              'Max ${pass.maxElevationDeg.toStringAsFixed(0)}° toward $dir. '
              'Visible ${_fmtTime(startDt)}–${_fmtTime(endDt)}$tzLabel.',
          category: EventCategory.issPasses,
          dateTimeUtc: pass.maxUtc,
          endDateTimeUtc: pass.endUtc,
          altitudeDeg: pass.maxElevationDeg,
          azimuthDeg: pass.maxAzimuthDeg,
        ));
      }

      events.sort((a, b) => a.dateTimeUtc.compareTo(b.dateTimeUtc));
      state = AsyncValue.data(events);
    } catch (e) {
      // Network failure (TLS, timeout, no internet) → return empty list
      // instead of crashing the entire event feed. ISS passes simply won't
      // appear until connectivity is restored.
      state = const AsyncValue.data([]);
    }
  }

  Future<void> refresh() async {
    final loc = ref.read(locationProvider).value;
    final settings = ref.read(settingsProvider);
    if (loc != null) _compute(loc, settings, DateTime.now().toUtc());
  }

  static String _azToCardinal(double az) {
    const dirs = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    final idx = ((az + 22.5) ~/ 45) % 8;
    return dirs[idx];
  }

  static String _fmtTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }
}
