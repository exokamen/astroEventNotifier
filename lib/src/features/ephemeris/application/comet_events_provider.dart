import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sweph/sweph.dart';

import '../../events/application/selected_date_provider.dart';
import '../../events/domain/astro_event.dart';
import '../../location/application/location_provider.dart';
import '../../location/domain/geo_location.dart';
import '../../settings/application/settings_provider.dart';
import '../../settings/domain/user_settings.dart';
import '../data/minor_body_catalog.dart';
import '../domain/minor_body.dart';
import 'ephemeris_provider.dart';

/// How many days ahead to compute comet visibility events.
const _windowDays = 30;

/// Sampling interval in hours when searching for the best viewing time.
const _sampleHours = 2;

/// Provides upcoming comet-visibility [AstroEvent]s.
///
/// For each night in the window the provider finds the time when a comet
/// is highest above the horizon while the sky is dark (Sun alt < −6°)
/// and the estimated magnitude is within the user's limiting magnitude.
final cometEventsProvider =
    NotifierProvider<CometEventsNotifier, AsyncValue<List<AstroEvent>>>(
  CometEventsNotifier.new,
);

class CometEventsNotifier extends Notifier<AsyncValue<List<AstroEvent>>> {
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
      final cometService = ref.read(cometPositionServiceProvider);
      final events = <AstroEvent>[];

      for (final comet in catalog.comets) {
        for (var day = 0; day < _windowDays; day++) {
          final dayStart = startDate.add(Duration(days: day));

          double? bestAlt;
          DateTime? bestTime;
          CometPosition? bestPos;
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

            // Comet position & magnitude.
            final pos = cometService.computePosition(comet, dt);
            if (pos.magnitude > settings.limitingMagnitude) continue;

            // Horizontal coordinates.
            final horiz = cometService.horizontalFromEquatorial(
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
            final safeDesig =
                comet.designation.replaceAll('/', '_').replaceAll(' ', '_');
            events.add(AstroEvent(
              id: 'comet_${safeDesig}_${bestTime.millisecondsSinceEpoch}',
              title: '${comet.designation} visible',
              description: _cometDesc(comet, bestPos),
              category: EventCategory.comets,
              dateTimeUtc: bestTime,
              altitudeDeg: bestAlt,
              azimuthDeg: bestAz,
              magnitude: bestPos.magnitude,
              raDeg: bestPos.raDeg,
              decDeg: bestPos.decDeg,
              targetName: comet.designation,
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
      final catalog = ref.read(minorBodyCatalogProvider).value;
      if (catalog != null) {
        _compute(
          loc,
          DateTime.now().toUtc(),
          catalog,
          ref.read(settingsProvider),
        );
      }
    }
  }

  static String _cometDesc(CometElements c, CometPosition pos) {
    final buf = StringBuffer('Comet ${c.designation} (${c.name})');
    buf.write(' at mag ${pos.magnitude.toStringAsFixed(1)}');
    buf.write(', ${pos.helioDistAu.toStringAsFixed(2)} AU from Sun');
    buf.write(', ${pos.distanceAu.toStringAsFixed(2)} AU from Earth.');
    return buf.toString();
  }
}
