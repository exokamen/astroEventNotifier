import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../ephemeris/application/lunar_phases_provider.dart';
import '../../ephemeris/application/meteor_shower_provider.dart';
import '../../ephemeris/application/planet_events_provider.dart';
import '../../settings/application/settings_provider.dart';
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
    final lunarState = ref.watch(lunarPhasesProvider);
    final meteorState = ref.watch(meteorShowerEventsProvider);
    final planetState = ref.watch(planetEventsProvider);
    final settings = ref.watch(settingsProvider);

    // If any source is loading, show loading.
    if (lunarState is AsyncLoading ||
        meteorState is AsyncLoading ||
        planetState is AsyncLoading) {
      return const AsyncValue.loading();
    }

    // If any source errored, surface the first error.
    if (lunarState is AsyncError) {
      return AsyncValue.error(
        (lunarState as AsyncError).error,
        (lunarState as AsyncError).stackTrace,
      );
    }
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

    final lunarEvents = lunarState.value ?? [];
    final meteorEvents = meteorState.value ?? [];
    final planetEvents = planetState.value ?? [];

    // Merge and filter by user-enabled categories.
    final enabledCategories = settings.enabledCategories;
    final all = <AstroEvent>[
      ...lunarEvents,
      ...meteorEvents,
      ...planetEvents,
    ]
        .where((e) => enabledCategories.contains(e.category))
        .where((e) => e.isUpcoming)
        .toList()
      ..sort((a, b) => a.dateTimeUtc.compareTo(b.dateTimeUtc));

    return AsyncValue.data(all);
  }

  /// Trigger a full recomputation of upcoming events.
  Future<void> refresh() async {
    ref.read(lunarPhasesProvider.notifier).refresh();
    ref.read(meteorShowerEventsProvider.notifier).refresh();
    ref.read(planetEventsProvider.notifier).refresh();
  }
}
