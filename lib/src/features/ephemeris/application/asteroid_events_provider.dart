import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sweph/sweph.dart';

import '../../events/application/selected_date_provider.dart';
import '../../events/domain/astro_event.dart';
import '../../location/application/location_provider.dart';
import '../../location/domain/geo_location.dart';
import '../../settings/application/settings_provider.dart';
import '../../settings/domain/user_settings.dart';
import '../data/asteroid_position_service.dart';
import '../data/minor_body_catalog.dart';
import '../domain/minor_body.dart';
import 'ephemeris_provider.dart';

/// How many days ahead to compute asteroid events.
const _windowDays = 30;

/// Sampling interval in hours for element-based asteroids.
const _sampleHours = 2;

/// Provides upcoming asteroid rise / transit [AstroEvent]s.
///
/// Sweph-based asteroids (1-4) use rise/set/transit from Swiss Ephemeris.
/// Element-based asteroids and NEOs use the [AsteroidPositionService] with
/// a sampling approach (similar to comets).
final asteroidEventsProvider =
    NotifierProvider<AsteroidEventsNotifier, AsyncValue<List<AstroEvent>>>(
  AsteroidEventsNotifier.new,
);

class AsteroidEventsNotifier extends Notifier<AsyncValue<List<AstroEvent>>> {
  @override
  AsyncValue<List<AstroEvent>> build() {
    final initState = ref.watch(ephemerisInitProvider);
    final locState = ref.watch(locationProvider);
    ref.watch(selectedDateProvider); // retain dep for midnight rebuild
    final startDate = DateTime.now().toUtc();
    final catalogState = ref.watch(minorBodyCatalogProvider);
    ref.watch(settingsProvider.select(
      (s) => (s.limitingMagnitude, s.minimumAltitude),
    ));
    final settings = ref.read(settingsProvider);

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
      final astPosService = ref.read(asteroidPositionServiceProvider);
      final events = <AstroEvent>[];

      // ---- Sweph-based asteroids (1-4) ----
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
              targetName: asteroid.name,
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
              targetName: asteroid.name,
            ));
          }
        }
      }

      // ---- Element-based asteroids & NEOs ----
      for (final asteroid in catalog.elementAsteroids) {
        for (var day = 0; day < _windowDays; day++) {
          final dayStart = startDate.add(Duration(days: day));

          double? bestAlt;
          DateTime? bestTime;
          AsteroidPosition? bestPos;
          double? bestAz;

          // Sample every _sampleHours hours across the 24-hour day.
          for (var h = 0; h < 24; h += _sampleHours) {
            final dt = DateTime.utc(
              dayStart.year,
              dayStart.month,
              dayStart.day,
              h,
            );

            // Sky must be dark (Sun below civil twilight).
            final sunHoriz = service.horizontalPosition(
              HeavenlyBody.SE_SUN,
              dt,
              location,
            );
            if (sunHoriz.apparentAltitudeDeg > -6.0) continue;

            // Asteroid position & magnitude.
            final pos = astPosService.computePosition(asteroid, dt);
            if (pos.magnitude > settings.limitingMagnitude) continue;

            // Horizontal coordinates.
            final horiz = astPosService.horizontalFromEquatorial(
              pos.raDeg,
              pos.decDeg,
              pos.distanceAu,
              dt,
              location,
            );
            if (horiz.apparentAltitudeDeg < settings.minimumAltitude) continue;

            if (bestAlt == null ||
                horiz.apparentAltitudeDeg > bestAlt) {
              bestAlt = horiz.apparentAltitudeDeg;
              bestTime = dt;
              bestPos = pos;
              bestAz = horiz.azimuthDeg;
            }
          }

          if (bestTime != null && bestPos != null && bestAlt != null) {
            final tag = asteroid.isNeo ? 'neo' : 'ast_elem';
            events.add(AstroEvent(
              id: '${tag}_${asteroid.mpcNumber}_'
                  '${bestTime.millisecondsSinceEpoch}',
              title: '${asteroid.name} visible'
                  '${asteroid.isNeo ? " (NEO)" : ""}',
              description: _elementAsteroidDesc(asteroid, bestPos, bestAlt),
              category: EventCategory.asteroids,
              dateTimeUtc: bestTime,
              altitudeDeg: bestAlt,
              azimuthDeg: bestAz,
              magnitude: bestPos.magnitude,
              raDeg: bestPos.raDeg,
              decDeg: bestPos.decDeg,
              targetName: asteroid.name,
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
        DateTime.now().toUtc(),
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

  static String _elementAsteroidDesc(
    AsteroidElements a,
    AsteroidPosition pos,
    double alt,
  ) {
    final buf = StringBuffer();
    if (a.isNeo) {
      buf.write('NEO ');
    }
    buf.write('${a.name} at mag ${pos.magnitude.toStringAsFixed(1)}');
    buf.write(', ${alt.toStringAsFixed(1)}° altitude');
    buf.write(', ${pos.distanceAu.toStringAsFixed(2)} AU from Earth');
    if (a.description.isNotEmpty) {
      buf.write('. ${a.description}');
    }
    buf.write('.');
    return buf.toString();
  }
}
