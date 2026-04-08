import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sweph/sweph.dart';

import '../../events/application/selected_date_provider.dart';
import '../../events/domain/astro_event.dart';
import '../../location/application/location_provider.dart';
import '../../location/domain/geo_location.dart';
import '../../settings/application/settings_provider.dart';
import '../../settings/domain/user_settings.dart';
import '../../ephemeris/application/ephemeris_provider.dart';
import '../data/exoplanet_catalog_provider.dart';
import '../domain/exoplanet_target.dart';

// ---------------------------------------------------------------------------
// Constants
// ---------------------------------------------------------------------------

/// How many days ahead to look for transits.
const _windowDays = 30;

/// Fixed offset from TDB to UTC in seconds.
///
/// BJD-TDB epochs from the NASA Exoplanet Archive are in Barycentric Dynamical
/// Time. The full conversion chain is:
///   BJD-TDB  →  JD-TDB  (subtract barycentric light-travel time, ≤ 8 min,
///                         varies by target RA/Dec and time of year)
///   JD-TDB   →  JD-TT   (identical to within < 2 ms)
///   JD-TT    →  JD-UTC   (subtract ΔT ≈ 69.184 s as of 2026)
///
/// For amateur transit predictions (timing accuracy ~1–2 min) we apply only
/// the TT→UTC offset. The barycentric correction is omitted; it shifts
/// predictions by at most ±8 min depending on ecliptic geometry and is
/// typically included only in professional exoplanet timing analyses.
const double _ttMinusUtcSeconds = 69.184;

// ---------------------------------------------------------------------------
// Provider
// ---------------------------------------------------------------------------

/// Provides upcoming exoplanet-transit [AstroEvent]s.
///
/// For each planet in the catalog whose host-star V magnitude is within the
/// user's [UserSettings.exoplanetMaxMagnitude] threshold, the provider
/// computes all transit mid-times within the 7-day window.  A transit is
/// included only if the host star is above [UserSettings.minimumAltitude] at
/// mid-transit and the Sun is below −6° (civil twilight).
final exoplanetTransitEventsProvider = NotifierProvider<
    ExoplanetTransitEventsNotifier, AsyncValue<List<AstroEvent>>>(
  ExoplanetTransitEventsNotifier.new,
);

class ExoplanetTransitEventsNotifier
    extends Notifier<AsyncValue<List<AstroEvent>>> {
  @override
  AsyncValue<List<AstroEvent>> build() {
    final initState = ref.watch(ephemerisInitProvider);
    final locState = ref.watch(locationProvider);
    ref.watch(selectedDateProvider); // retain dep for midnight rebuild
    final startDate = DateTime.now().toUtc();
    final catalogState = ref.watch(exoplanetCatalogProvider);
    // Only rebuild when the settings fields we actually use change.
    ref.watch(settingsProvider.select(
      (s) => (s.exoplanetMaxMagnitude, s.minimumAltitude, s.useUtc),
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
    List<ExoplanetTarget> catalog,
    UserSettings settings,
  ) async {
    try {
      final service = ref.read(ephemerisServiceProvider);
      final cometService = ref.read(cometPositionServiceProvider);
      final events = <AstroEvent>[];

      final windowStart = startDate;
      final windowEnd = startDate.add(const Duration(days: _windowDays));

      // Convert window bounds to JD(UTC) for comparison.
      final jdStart = service.dateTimeToJd(windowStart);
      final jdEnd = service.dateTimeToJd(windowEnd);

      for (final planet in catalog) {
        // Filter by host-star brightness.
        if (planet.vMag > settings.exoplanetMaxMagnitude) continue;

        // Find first transit epoch (JD-UTC) >= jdStart.
        // T_n(TDB) = t0 + n * P.  Convert to UTC: T_n(UTC) ≈ T_n(TDB) − ΔT.
        final t0Utc =
            planet.transitEpochBjdTdb - _ttMinusUtcSeconds / 86400.0;
        final period = planet.periodDays;

        // Orbit number of the first transit at or after window start.
        final nFirst = ((jdStart - t0Utc) / period).ceil();

        for (var n = nFirst;; n++) {
          final midJdUtc = t0Utc + n * period;
          if (midJdUtc > jdEnd) break;
          if (midJdUtc < jdStart) continue;

          final midUtc = service.jdToDateTime(midJdUtc);

          // Compute ingress / egress if duration is known.
          DateTime? ingressUtc;
          DateTime? egressUtc;
          if (planet.transitDurationHours != null) {
            final halfDurMs =
                (planet.transitDurationHours! * 3600 * 1000 / 2).round();
            ingressUtc =
                midUtc.subtract(Duration(milliseconds: halfDurMs));
            egressUtc = midUtc.add(Duration(milliseconds: halfDurMs));
          }

          // Check visibility: the host star must be above minimumAltitude
          // and the sky dark (Sun < −6°) for at least part of the transit.
          // Sample at ingress, mid-transit, and egress (or just mid if
          // duration is unknown).
          final sampleTimes = <DateTime>[midUtc];
          if (ingressUtc != null && egressUtc != null) {
            sampleTimes.insert(0, ingressUtc);
            sampleTimes.add(egressUtc);
          }

          bool visible = false;

          for (final sample in sampleTimes) {
            // Sun must be below civil twilight.
            final sunHoriz = service.horizontalPosition(
              HeavenlyBody.SE_SUN,
              sample,
              location,
            );
            if (sunHoriz.apparentAltitudeDeg > -6.0) continue;

            // Host star altitude. Use a large nominal distance (1000 AU)
            // since the star is effectively at infinity.
            final starHoriz = cometService.horizontalFromEquatorial(
              planet.raDeg,
              planet.decDeg,
              1000.0,
              sample,
              location,
            );
            if (starHoriz.apparentAltitudeDeg < settings.minimumAltitude) {
              continue;
            }

            visible = true;
            break; // at least one sample is observable
          }

          if (!visible) continue;

          // Compute alt/az at the event start time (ingress, or mid if
          // duration unknown). This is the position shown in the card.
          final eventStart = ingressUtc ?? midUtc;
          final startHoriz = cometService.horizontalFromEquatorial(
            planet.raDeg,
            planet.decDeg,
            1000.0,
            eventStart,
            location,
          );

          final safeName = planet.planetName
              .replaceAll('/', '_')
              .replaceAll(' ', '_');

          // Build extraData map with transit-curve parameters for the
          // event detail screen.
          final extraData = <String, dynamic>{
            'planetName': planet.planetName,
            'hostStar': planet.hostStar,
            'periodDays': planet.periodDays,
            'archiveUrl': planet.archiveUrl,
            'midTransitUtcMs': midUtc.millisecondsSinceEpoch,
            if (planet.planetRadiusRjup != null)
              'planetRadiusRjup': planet.planetRadiusRjup,
            if (planet.starRadiusRsun != null)
              'starRadiusRsun': planet.starRadiusRsun,
            if (planet.inclinationDeg != null)
              'inclinationDeg': planet.inclinationDeg,
            if (planet.semiMajorAxisAu != null)
              'semiMajorAxisAu': planet.semiMajorAxisAu,
            if (planet.eccentricity != null)
              'eccentricity': planet.eccentricity,
            if (planet.omegaDeg != null)
              'omegaDeg': planet.omegaDeg,
            if (planet.impactParameter != null)
              'impactParameter': planet.impactParameter,
            if (planet.starTeffK != null)
              'starTeffK': planet.starTeffK,
            'hasTransitCurveParams': planet.hasTransitCurveParams,
          };

          events.add(AstroEvent(
            id: 'exo_${safeName}_${midUtc.millisecondsSinceEpoch}',
            title: '${planet.planetName} transit',
            description: _transitDescription(
              planet, midUtc, ingressUtc, egressUtc, settings.useUtc,
            ),
            category: EventCategory.exoplanetTransits,
            dateTimeUtc: eventStart,
            endDateTimeUtc: egressUtc,
            altitudeDeg: startHoriz.apparentAltitudeDeg,
            azimuthDeg: startHoriz.azimuthDeg,
            magnitude: planet.vMag,
            raDeg: planet.raDeg,
            decDeg: planet.decDeg,
            targetName: planet.hostStar,
            spectralType: planet.spectralType,
            extraData: extraData,
          ));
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
    if (loc == null) return;
    final catalog = ref.read(exoplanetCatalogProvider).value;
    if (catalog == null) return;
    _compute(
      loc,
      DateTime.now().toUtc(),
      catalog,
      ref.read(settingsProvider),
    );
  }

  // -----------------------------------------------------------------------
  // Helpers
  // -----------------------------------------------------------------------

  static String _transitDescription(
    ExoplanetTarget p,
    DateTime midUtc,
    DateTime? ingress,
    DateTime? egress,
    bool useUtc,
  ) {
    final buf = StringBuffer();
    if (p.transitDurationHours != null) {
      final durMin = (p.transitDurationHours! * 60).round();
      buf.write('Duration $durMin min.');
    } else {
      buf.write('Duration unknown.');
    }
    final mid = useUtc ? midUtc : midUtc.toLocal();
    final tzLabel = useUtc ? 'UTC' : '';
    buf.write(' Mid ${_hhmm(mid)}');
    if (egress != null) {
      final eg = useUtc ? egress : egress.toLocal();
      buf.write(', egress ${_hhmm(eg)}');
    }
    if (tzLabel.isNotEmpty) buf.write(' $tzLabel');
    buf.write('.');
    return buf.toString();
  }

  /// Format a DateTime as HH:MM.
  static String _hhmm(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
}
