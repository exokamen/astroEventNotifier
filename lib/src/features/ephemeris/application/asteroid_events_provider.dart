import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../events/application/selected_date_provider.dart';
import '../../events/domain/astro_event.dart';
import '../../location/application/location_provider.dart';
import '../../location/domain/geo_location.dart';
import '../../settings/application/settings_provider.dart';
import '../../settings/domain/user_settings.dart';
import '../data/minor_body_catalog.dart';
import '../domain/minor_body.dart';
import 'ephemeris_provider.dart';

/// How many days ahead to compute asteroid events.
const _windowDays = 7;

/// Provides upcoming asteroid rise / transit [AstroEvent]s.
///
/// Asteroids are filtered by the user's [UserSettings.limitingMagnitude].
final asteroidEventsProvider =
    NotifierProvider<AsteroidEventsNotifier, AsyncValue<List<AstroEvent>>>(
  AsteroidEventsNotifier.new,
);

class AsteroidEventsNotifier extends Notifier<AsyncValue<List<AstroEvent>>> {
  @override
  AsyncValue<List<AstroEvent>> build() {
    final initState = ref.watch(ephemerisInitProvider);
    final locState = ref.watch(locationProvider);
    final startDate = ref.watch(selectedDateProvider);
    final catalogState = ref.watch(minorBodyCatalogProvider);
    final settings = ref.watch(settingsProvider);

    return initState.when(
      data: (_) => locState.when(
        data: (location) => catalogState.when(
          data: (catalog) {
            _compute(location, startDate, catalog, settings);
            try {
              return state;
            } catch (_) {
              return const AsyncValue.loading();
            }
          },
          loading: () => const AsyncValue.loading(),
          error: (e, st) => AsyncValue.error(e, st),
        ),
        loading: () => const AsyncValue.loading(),
        error: (e, st) => AsyncValue.error(e, st),
      ),
      loading: () => const AsyncValue.loading(),
      error: (e, st) => AsyncValue.error(e, st),
    );
  }

  Future<void> _compute(
    GeoLocation location,
    DateTime startDate,
    MinorBodyCatalog catalog,
    UserSettings settings,
  ) async {
    try {
      final service = ref.read(ephemerisServiceProvider);
      final events = <AstroEvent>[];

      for (final asteroid in catalog.asteroids) {
        final window = service.riseSetTransitWindow(
          asteroid.body,
          location,
          startDate,
          _windowDays,
        );

        for (var d = 0; d < window.length; d++) {
          final rst = window[d];

          // Magnitude check – use transit time (or rise, or day midpoint).
          final checkTime = rst.transit ??
              rst.rise ??
              startDate.add(Duration(days: d, hours: 12));
          final mag = service.apparentMagnitude(asteroid.body, checkTime);
          if (mag != null && mag > settings.limitingMagnitude) continue;

          // Rise event
          if (rst.rise != null && rst.rise!.isAfter(startDate)) {
            final risePos = service.horizontalPosition(
              asteroid.body,
              rst.rise!,
              location,
            );
            final eq = service.equatorialPosition(asteroid.body, rst.rise!);

            double? transitAlt;
            if (rst.transit != null) {
              transitAlt = service
                  .horizontalPosition(asteroid.body, rst.transit!, location)
                  .apparentAltitudeDeg;
            }

            events.add(AstroEvent(
              id: 'ast_rise_${asteroid.mpcNumber}_'
                  '${rst.rise!.millisecondsSinceEpoch}',
              title: '${asteroid.name} Rise',
              description: _riseDesc(asteroid.name, transitAlt, mag),
              category: EventCategory.asteroids,
              dateTimeUtc: rst.rise!,
              altitudeDeg: risePos.apparentAltitudeDeg,
              azimuthDeg: risePos.azimuthDeg,
              magnitude: mag,
              raDeg: eq.longitude,
              decDeg: eq.latitude,
            ));
          }

          // Transit event
          if (rst.transit != null && rst.transit!.isAfter(startDate)) {
            final pos = service.horizontalPosition(
              asteroid.body,
              rst.transit!,
              location,
            );
            if (pos.apparentAltitudeDeg < settings.minimumAltitude) continue;

            final eq =
                service.equatorialPosition(asteroid.body, rst.transit!);

            events.add(AstroEvent(
              id: 'ast_transit_${asteroid.mpcNumber}_'
                  '${rst.transit!.millisecondsSinceEpoch}',
              title: '${asteroid.name} Transit',
              description: '${asteroid.name} at highest point, '
                  '${pos.apparentAltitudeDeg.toStringAsFixed(1)}° altitude'
                  '${mag != null ? " (mag ${mag.toStringAsFixed(1)})" : ""}.',
              category: EventCategory.asteroids,
              dateTimeUtc: rst.transit!,
              altitudeDeg: pos.apparentAltitudeDeg,
              azimuthDeg: pos.azimuthDeg,
              magnitude: mag,
              raDeg: eq.longitude,
              decDeg: eq.latitude,
            ));
          }
        }
      }

      events.sort((a, b) => a.dateTimeUtc.compareTo(b.dateTimeUtc));
      state = AsyncValue.data(events);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> refresh() async {
    final loc = ref.read(locationProvider).value;
    if (loc != null) {
      _compute(
        loc,
        ref.read(selectedDateProvider),
        ref.read(minorBodyCatalogProvider).value!,
        ref.read(settingsProvider),
      );
    }
  }

  static String _riseDesc(String name, double? transitAlt, double? mag) {
    final buf = StringBuffer('$name rises');
    if (transitAlt != null) {
      buf.write(', reaching ${transitAlt.toStringAsFixed(1)}° altitude');
    }
    if (mag != null) {
      buf.write(' (mag ${mag.toStringAsFixed(1)})');
    }
    buf.write('.');
    return buf.toString();
  }
}
