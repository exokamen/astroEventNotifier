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
import '../../weather/application/weather_provider.dart';
import '../domain/astro_event.dart';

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
    // Watch all upstream event sources.
    final meteorState = ref.watch(meteorShowerEventsProvider);
    final planetState = ref.watch(planetEventsProvider);
    final issState = ref.watch(issPassesProvider);
    final eclipseState = ref.watch(eclipseEventsProvider);
    final asteroidState = ref.watch(asteroidEventsProvider);
    final cometState = ref.watch(cometEventsProvider);
    final exoplanetState = ref.watch(exoplanetTransitEventsProvider);
    final variableStarState = ref.watch(variableStarEventsProvider);
    final customTargets = ref.watch(customTargetsProvider);
    final settings = ref.watch(settingsProvider);

    // If any source is loading, show loading.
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

    // If any source errored, surface the first error.
    if (meteorState is AsyncError) {
      return AsyncValue.error(
        (meteorState as AsyncError).error,
        (meteorState as AsyncError).stackTrace,
      );
    }
    if (planetState is AsyncError) {
      return AsyncValue.error(
        (planetState as AsyncError).error,
        (planetState as AsyncError).stackTrace,
      );
    }
    if (issState is AsyncError) {
      return AsyncValue.error(
        (issState as AsyncError).error,
        (issState as AsyncError).stackTrace,
      );
    }
    if (eclipseState is AsyncError) {
      return AsyncValue.error(
        (eclipseState as AsyncError).error,
        (eclipseState as AsyncError).stackTrace,
      );
    }
    if (asteroidState is AsyncError) {
      return AsyncValue.error(
        (asteroidState as AsyncError).error,
        (asteroidState as AsyncError).stackTrace,
      );
    }
    if (cometState is AsyncError) {
      return AsyncValue.error(
        (cometState as AsyncError).error,
        (cometState as AsyncError).stackTrace,
      );
    }
    if (exoplanetState is AsyncError) {
      return AsyncValue.error(
        (exoplanetState as AsyncError).error,
        (exoplanetState as AsyncError).stackTrace,
      );
    }
    if (variableStarState is AsyncError) {
      return AsyncValue.error(
        (variableStarState as AsyncError).error,
        (variableStarState as AsyncError).stackTrace,
      );
    }

    final meteorEvents = meteorState.value ?? [];
    final planetEvents = planetState.value ?? [];
    final issEvents = issState.value ?? [];
    final eclipseEvents = eclipseState.value ?? [];
    final asteroidEvents = asteroidState.value ?? [];
    final cometEvents = cometState.value ?? [];
    final exoplanetEvents = exoplanetState.value ?? [];
    final variableStarEvents = variableStarState.value ?? [];

    // Merge and filter by user-enabled categories.
    final selectedDate = ref.watch(selectedDateProvider);
    final todayUtc = DateTime.now().toUtc();
    final isToday = selectedDate.year == todayUtc.year &&
        selectedDate.month == todayUtc.month &&
        selectedDate.day == todayUtc.day;
    final enabledCategories = settings.enabledCategories;
    var filtered = <AstroEvent>[
      ...meteorEvents,
      ...planetEvents,
      ...issEvents,
      ...eclipseEvents,
      ...asteroidEvents,
      ...cometEvents,
      ...exoplanetEvents,
      ...variableStarEvents,
      ...customTargets,
    ].where((e) => enabledCategories.contains(e.category));
    // When viewing today, only show future events.
    if (isToday) {
      filtered = filtered.where((e) => e.isUpcoming);
    }
    final all = filtered.toList()
      ..sort((a, b) => a.dateTimeUtc.compareTo(b.dateTimeUtc));

    // --- Observability scoring ---
    final location = ref.watch(locationProvider).value;
    final cloudMap = ref.watch(cloudCoverProvider).value ?? {};
    final ephReady = ref.watch(ephemerisInitProvider).hasValue;
    final scored = (location != null && ephReady)
        ? all.map((e) {
            final obsService = ref.read(observabilityServiceProvider);
            return e.copyWith(
              observabilityScore: obsService.score(e, location, cloudMap),
            );
          }).toList()
        : all;

    // Persist to Hive so the background worker can reschedule notifications
    // even when the Flutter engine isn't available for recomputation.
    ref.read(eventCacheProvider).save(scored);

    return AsyncValue.data(scored);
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
