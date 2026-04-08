import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../events/application/selected_date_provider.dart';
import '../../events/domain/astro_event.dart';
import '../../location/application/location_provider.dart';
import '../../location/domain/geo_location.dart';
import '../../settings/domain/user_settings.dart';
import '../data/ephemeris_service.dart';
import 'ephemeris_provider.dart';

/// How many days ahead to compute planet rise/set/transit events.
const _windowDays = 30;

/// Provides upcoming planet rise/set/transit [AstroEvent]s.
///
/// Depends on [ephemerisInitProvider] and [locationProvider].
final planetEventsProvider =
    NotifierProvider<PlanetEventsNotifier, AsyncValue<List<AstroEvent>>>(
  PlanetEventsNotifier.new,
);

class PlanetEventsNotifier extends Notifier<AsyncValue<List<AstroEvent>>> {
  @override
  AsyncValue<List<AstroEvent>> build() {
    final initState = ref.watch(ephemerisInitProvider);
    final locState = ref.watch(locationProvider);
    ref.watch(selectedDateProvider); // retain dep for midnight rebuild
    final startDate = DateTime.now().toUtc();

    return initState.when(
      data: (_) => locState.when(
        data: (location) {
          _compute(location, startDate);
          try { return state; } catch (_) { return const AsyncValue.loading(); }
        },
        loading: () => const AsyncValue.loading(),
        error: (e, st) => AsyncValue.error(e, st),
      ),
      loading: () => const AsyncValue.loading(),
      error: (e, st) => AsyncValue.error(e, st),
    );
  }

  Future<void> _compute(GeoLocation location, DateTime startDate) async {
    try {
      final service = ref.read(ephemerisServiceProvider);
      final now = startDate;
      final events = <AstroEvent>[];

      for (final body in EphemerisService.trackedPlanets) {
        final name = EphemerisService.planetNames[body] ?? 'Body ${body.value}';
        final window =
            service.riseSetTransitWindow(body, location, now, _windowDays);

        for (var d = 0; d < window.length; d++) {
          final rst = window[d];

          if (rst.rise != null && rst.rise!.isAfter(now)) {
            // Alt/az at the moment of rise.
            final risePos =
                service.horizontalPosition(body, rst.rise!, location);
            final mag = service.apparentMagnitude(body, rst.rise!);
            final eq = service.equatorialPosition(body, rst.rise!);

            // Transit altitude for description context.
            double? transitAlt;
            if (rst.transit != null) {
              final tPos =
                  service.horizontalPosition(body, rst.transit!, location);
              transitAlt = tPos.apparentAltitudeDeg;
            }

            events.add(AstroEvent(
              id: 'rise_${body.value}_${rst.rise!.millisecondsSinceEpoch}',
              title: '$name Rise',
              description: _riseDescription(name, rst, transitAlt, mag),
              category: EventCategory.planetRiseSet,
              dateTimeUtc: rst.rise!,
              altitudeDeg: risePos.apparentAltitudeDeg,
              azimuthDeg: risePos.azimuthDeg,
              magnitude: mag,
              raDeg: eq.longitude,
              decDeg: eq.latitude,
              targetName: name,
            ));
          }

          if (rst.set != null && rst.set!.isAfter(now)) {
            final setPos =
                service.horizontalPosition(body, rst.set!, location);
            final mag = service.apparentMagnitude(body, rst.set!);
            final eq = service.equatorialPosition(body, rst.set!);
            events.add(AstroEvent(
              id: 'set_${body.value}_${rst.set!.millisecondsSinceEpoch}',
              title: '$name Set',
              description: '$name sets below the horizon.',
              category: EventCategory.planetRiseSet,
              dateTimeUtc: rst.set!,
              altitudeDeg: setPos.apparentAltitudeDeg,
              azimuthDeg: setPos.azimuthDeg,
              magnitude: mag,
              raDeg: eq.longitude,
              decDeg: eq.latitude,
              targetName: name,
            ));
          }

          if (rst.transit != null && rst.transit!.isAfter(now)) {
            final pos =
                service.horizontalPosition(body, rst.transit!, location);
            final eq = service.equatorialPosition(body, rst.transit!);
            events.add(AstroEvent(
              id: 'transit_${body.value}_${rst.transit!.millisecondsSinceEpoch}',
              title: '$name Transit',
              description:
                  '$name reaches highest point at '
                  '${pos.apparentAltitudeDeg.toStringAsFixed(1)}° altitude.',
              category: EventCategory.planetRiseSet,
              dateTimeUtc: rst.transit!,
              altitudeDeg: pos.apparentAltitudeDeg,
              azimuthDeg: pos.azimuthDeg,
              raDeg: eq.longitude,
              decDeg: eq.latitude,
              targetName: name,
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
    if (loc != null) _compute(loc, DateTime.now().toUtc());
  }

  static String _riseDescription(
    String name,
    RiseSetTransitTimes rst,
    double? transitAlt,
    double? mag,
  ) {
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
