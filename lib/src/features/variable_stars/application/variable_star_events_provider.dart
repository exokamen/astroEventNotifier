import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sweph/sweph.dart';

import '../../events/application/selected_date_provider.dart';
import '../../events/domain/astro_event.dart';
import '../../location/application/location_provider.dart';
import '../../location/domain/geo_location.dart';
import '../../settings/application/settings_provider.dart';
import '../../settings/domain/user_settings.dart';
import '../../ephemeris/application/ephemeris_provider.dart';
import '../data/variable_star_catalog_provider.dart';
import '../domain/variable_star.dart';

// ---------------------------------------------------------------------------
// Constants
// ---------------------------------------------------------------------------

/// How many days ahead to look for variable-star events.
const _windowDays = 30;

/// For very short-period stars (P < 1 day), cap at one event per star per day
/// to avoid flooding the list with hundreds of δ Scuti pulsations.
const _maxEventsPerStarPerDay = 1;

/// Period threshold (days) below which we apply the daily cap.
const _shortPeriodThreshold = 1.0;

// ---------------------------------------------------------------------------
// Provider
// ---------------------------------------------------------------------------

/// Provides upcoming variable-star maximum / minimum [AstroEvent]s.
///
/// For each star in the catalog whose peak magnitude is within the user's
/// [UserSettings.limitingMagnitude], the provider computes all predicted
/// maxima (or minima for eclipsing types) within the 7-day window. An event
/// is included only if the star is above [UserSettings.minimumAltitude] and
/// the Sun is below −6° (civil twilight).
final variableStarEventsProvider = NotifierProvider<
    VariableStarEventsNotifier, AsyncValue<List<AstroEvent>>>(
  VariableStarEventsNotifier.new,
);

class VariableStarEventsNotifier
    extends Notifier<AsyncValue<List<AstroEvent>>> {
  @override
  AsyncValue<List<AstroEvent>> build() {
    final initState = ref.watch(ephemerisInitProvider);
    final locState = ref.watch(locationProvider);
    ref.watch(selectedDateProvider); // retain dep for midnight rebuild
    final startDate = DateTime.now().toUtc();
    final catalogState = ref.watch(variableStarCatalogProvider);
    ref.watch(settingsProvider.select(
      (s) => (s.limitingMagnitude, s.minimumAltitude, s.useUtc),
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
    List<VariableStar> catalog,
    UserSettings settings,
  ) async {
    try {
      final service = ref.read(ephemerisServiceProvider);
      final cometService = ref.read(cometPositionServiceProvider);
      final events = <AstroEvent>[];

      final windowStart = startDate;
      final windowEnd = startDate.add(const Duration(days: _windowDays));

      final jdStart = service.dateTimeToJd(windowStart);
      final jdEnd = service.dateTimeToJd(windowEnd);

      for (final star in catalog) {
        // Filter by peak brightness against limiting magnitude.
        if (star.maxMag > settings.limitingMagnitude) continue;

        final period = star.periodDays;
        final epoch = star.epochJd;

        // Find the first cycle number at or after the window start.
        final nFirst = ((jdStart - epoch) / period).ceil();

        final isShortPeriod = period < _shortPeriodThreshold;
        // Track events per day for short-period stars.
        final dayCount = <int, int>{};

        for (var n = nFirst;; n++) {
          final eventJd = epoch + n * period;
          if (eventJd > jdEnd) break;
          if (eventJd < jdStart) continue;

          // Daily cap for short-period stars.
          if (isShortPeriod) {
            final dayIndex = (eventJd - jdStart).floor();
            final count = dayCount[dayIndex] ?? 0;
            if (count >= _maxEventsPerStarPerDay) continue;
            dayCount[dayIndex] = count + 1;
          }

          final eventUtc = service.jdToDateTime(eventJd);

          // Check visibility: star above minimum altitude and Sun below −6°.
          final sunHoriz = service.horizontalPosition(
            HeavenlyBody.SE_SUN,
            eventUtc,
            location,
          );
          if (sunHoriz.apparentAltitudeDeg > -6.0) continue;

          final starHoriz = cometService.horizontalFromEquatorial(
            star.raDeg,
            star.decDeg,
            1000.0, // effectively at infinity
            eventUtc,
            location,
          );
          if (starHoriz.apparentAltitudeDeg < settings.minimumAltitude) {
            continue;
          }

          final safeName = star.name
              .replaceAll(' ', '_')
              .replaceAll('/', '_');

          events.add(AstroEvent(
            id: 'var_${safeName}_${eventUtc.millisecondsSinceEpoch}',
            title: _eventTitle(star),
            description: _eventDescription(star, eventUtc, settings.useUtc),
            category: EventCategory.variableStars,
            dateTimeUtc: eventUtc,
            altitudeDeg: starHoriz.apparentAltitudeDeg,
            azimuthDeg: starHoriz.azimuthDeg,
            magnitude: star.maxMag,
            raDeg: star.raDeg,
            decDeg: star.decDeg,
            targetName: star.common ?? star.name,
            spectralType: star.spectralType,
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
    final catalog = ref.read(variableStarCatalogProvider).value;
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

  /// Build the event title.
  ///
  /// - Pulsating stars: "Mira (omi Cet) maximum"
  /// - Eclipsing stars: "Algol (bet Per) minimum"
  static String _eventTitle(VariableStar star) {
    final label = star.isEclipsing ? 'minimum' : 'maximum';
    if (star.common != null) {
      return '${star.common} (${star.name}) $label';
    }
    return '${star.name} $label';
  }

  /// Build the event description — compact for card display.
  /// Spectral type is omitted here (shown on the detail screen).
  static String _eventDescription(VariableStar star, DateTime eventUtc, bool useUtc) {
    final buf = StringBuffer();

    // Type label is always included per user requirement.
    buf.write('${star.typeLabel} variable');

    if (star.isEclipsing) {
      buf.write(', primary minimum');
    } else {
      buf.write(', maximum');
    }

    final dt = useUtc ? eventUtc : eventUtc.toLocal();
    final tzLabel = useUtc ? ' UTC' : '';
    buf.write(' at ${_hhmm(dt)}$tzLabel');

    // Magnitude range.
    buf.write('. ${star.band} ${star.maxMag.toStringAsFixed(1)}');
    if (star.minMag != null) {
      buf.write('–${star.minMag!.toStringAsFixed(1)}');
    }
    buf.write(' mag');

    // Period.
    if (star.periodDays >= 1.0) {
      buf.write(', P=${star.periodDays.toStringAsFixed(2)} d');
    } else {
      final hours = star.periodDays * 24;
      buf.write(', P=${hours.toStringAsFixed(2)} h');
    }

    buf.write('.');

    // SRB note.
    if (star.note != null) {
      buf.write(' ${star.note}');
    }

    return buf.toString();
  }

  /// Format a DateTime as HH:MM.
  static String _hhmm(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
}
