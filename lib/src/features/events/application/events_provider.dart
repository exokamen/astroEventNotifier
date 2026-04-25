import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'event_cache_provider.dart';
import 'selected_date_provider.dart';
import '../../custom_targets/application/custom_targets_provider.dart';
import '../../ephemeris/application/asteroid_events_provider.dart';
import '../../ephemeris/application/comet_events_provider.dart';
import '../../ephemeris/application/eclipse_events_provider.dart';
import '../../ephemeris/application/ephemeris_provider.dart';
import '../../ephemeris/application/meteor_shower_provider.dart';
import '../../ephemeris/application/planet_events_provider.dart';
import '../../exoplanets/application/exoplanet_transit_events_provider.dart';
import '../../iss/application/iss_passes_provider.dart';
import '../../location/application/location_provider.dart';
import '../../variable_stars/application/variable_star_events_provider.dart';
import '../../settings/application/settings_provider.dart';
import '../../settings/domain/user_settings.dart';
import '../../weather/application/weather_provider.dart';
import '../domain/astro_event.dart';

// ---------------------------------------------------------------------------
// Shared aggregated-events provider (multi-day, category-filtered, sorted).
// Both the day-filtered upcomingEventsProvider and eventDatesProvider derive
// from this without mutual modification.
// ---------------------------------------------------------------------------

final _aggregatedEventsProvider =
    Provider<AsyncValue<List<AstroEvent>>>((ref) {
  final meteorState = ref.watch(meteorShowerEventsProvider);
  final planetState = ref.watch(planetEventsProvider);
  final issState = ref.watch(issPassesProvider);
  final eclipseState = ref.watch(eclipseEventsProvider);
  final asteroidState = ref.watch(asteroidEventsProvider);
  final cometState = ref.watch(cometEventsProvider);
  final exoplanetState = ref.watch(exoplanetTransitEventsProvider);
  final variableStarState = ref.watch(variableStarEventsProvider);
  final customTargets = ref.watch(customTargetsProvider);
  final enabledCategories = ref.watch(
    settingsProvider.select((s) => s.enabledCategories),
  );

  if (meteorState is AsyncLoading ||
      planetState is AsyncLoading ||
      issState is AsyncLoading ||
      eclipseState is AsyncLoading ||
      asteroidState is AsyncLoading ||
      cometState is AsyncLoading ||
      exoplanetState is AsyncLoading ||
      variableStarState is AsyncLoading) {
    return const AsyncValue.loading();
  }

  for (final s in [
    meteorState, planetState, issState, eclipseState,
    asteroidState, cometState, exoplanetState, variableStarState,
  ]) {
    if (s is AsyncError) {
      return AsyncValue.error(
          (s as AsyncError).error, (s as AsyncError).stackTrace);
    }
  }

  final all = <AstroEvent>[
    ...meteorState.value ?? [],
    ...planetState.value ?? [],
    ...issState.value ?? [],
    ...eclipseState.value ?? [],
    ...asteroidState.value ?? [],
    ...cometState.value ?? [],
    ...exoplanetState.value ?? [],
    ...variableStarState.value ?? [],
    ...customTargets,
  ].where((e) => enabledCategories.contains(e.category)).toList()
    ..sort((a, b) => a.dateTimeUtc.compareTo(b.dateTimeUtc));

  return AsyncValue.data(all);
});

/// Map of UTC-midnight dates to the number of events on that date.
/// Used by the date picker to show event-count indicators.
final eventDatesProvider = Provider<Map<DateTime, int>>((ref) {
  final agg = ref.watch(_aggregatedEventsProvider);
  final events = agg.value ?? [];
  final counts = <DateTime, int>{};
  for (final e in events) {
    final key = DateTime.utc(
        e.dateTimeUtc.year, e.dateTimeUtc.month, e.dateTimeUtc.day);
    counts[key] = (counts[key] ?? 0) + 1;
  }
  return counts;
});

/// All events (across all dates) that have sky coordinates (RA/Dec).
/// Used by the Time calculator's target picker.
final eventsWithCoordsProvider = Provider<AsyncValue<List<AstroEvent>>>((ref) {
  final agg = ref.watch(_aggregatedEventsProvider);
  return agg.whenData(
    (events) => events
        .where((e) => e.raDeg != null && e.decDeg != null)
        .toList(),
  );
});

/// Next occurrence date per enabled category (earliest event after today).
/// Used by the date picker for "Jump to next …" buttons.
final nextEventPerCategoryProvider =
    Provider<Map<EventCategory, AstroEvent>>((ref) {
  final agg = ref.watch(_aggregatedEventsProvider);
  final events = agg.value ?? [];
  final now = DateTime.now().toUtc();
  final result = <EventCategory, AstroEvent>{};
  for (final e in events) {
    if (e.dateTimeUtc.isBefore(now)) continue;
    result.putIfAbsent(e.category, () => e);
  }
  return result;
});

/// Provides the aggregated list of upcoming astronomical events
/// from all event sources (lunar phases, meteor showers, planet rise/set).
final upcomingEventsProvider =
    NotifierProvider<UpcomingEventsNotifier, AsyncValue<List<AstroEvent>>>(
  UpcomingEventsNotifier.new,
);

class UpcomingEventsNotifier
    extends Notifier<AsyncValue<List<AstroEvent>>> {
  @override
  AsyncValue<List<AstroEvent>> build() {
    final aggregated = ref.watch(_aggregatedEventsProvider);

    return aggregated.when(
      loading: () => const AsyncValue.loading(),
      error: (e, st) => AsyncValue.error(e, st),
      data: (allCategoryFiltered) {
        final selectedDate = ref.watch(selectedDateProvider);

        // Filter to only the selected date.
        final dayStart = selectedDate;
        final dayEnd = selectedDate.add(const Duration(days: 1));
        final all = allCategoryFiltered.where((e) {
          // Event starts on the selected date.
          if (!e.dateTimeUtc.isBefore(dayStart) &&
              e.dateTimeUtc.isBefore(dayEnd)) {
            return true;
          }
          // Event is in progress on the selected date.
          if (e.endDateTimeUtc != null &&
              e.dateTimeUtc.isBefore(dayEnd) &&
              e.endDateTimeUtc!.isAfter(dayStart)) {
            return true;
          }
          return false;
        }).toList();

        // --- Observability scoring ---
        final location = ref.watch(locationProvider).value;
        final cloudMap = ref.watch(cloudCoverProvider).value ?? {};
        final ephReady = ref.watch(ephemerisInitProvider).hasValue;
        final scored = (location != null && ephReady)
            ? all.map((e) {
                final obsService = ref.read(observabilityServiceProvider);
                return e.copyWith(
                  observabilityScore:
                      obsService.score(e, location, cloudMap),
                );
              }).toList()
            : all;

        // Persist to Hive so the background worker can reschedule
        // notifications even when the Flutter engine isn't available.
        ref.read(eventCacheProvider).save(scored);

        return AsyncValue.data(scored);
      },
    );
  }

  /// Trigger a full recomputation of upcoming events.
  Future<void> refresh() async {
    ref.read(meteorShowerEventsProvider.notifier).refresh();
    ref.read(planetEventsProvider.notifier).refresh();
    ref.read(issPassesProvider.notifier).refresh();
    ref.read(eclipseEventsProvider.notifier).refresh();
    ref.read(asteroidEventsProvider.notifier).refresh();
    ref.read(cometEventsProvider.notifier).refresh();
    ref.read(exoplanetTransitEventsProvider.notifier).refresh();
    ref.read(variableStarEventsProvider.notifier).refresh();
  }
}
