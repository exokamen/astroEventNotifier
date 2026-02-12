import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'selected_date_provider.dart';
import '../../ephemeris/application/eclipse_events_provider.dart';
import '../../ephemeris/application/lunar_phases_provider.dart';
import '../../ephemeris/application/meteor_shower_provider.dart';
import '../../ephemeris/application/planet_events_provider.dart';
import '../../iss/application/iss_passes_provider.dart';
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
    final issState = ref.watch(issPassesProvider);
    final eclipseState = ref.watch(eclipseEventsProvider);
    final settings = ref.watch(settingsProvider);

    // If any source is loading, show loading.
    if (lunarState is AsyncLoading ||
        meteorState is AsyncLoading ||
        planetState is AsyncLoading ||
        issState is AsyncLoading ||
        eclipseState is AsyncLoading) {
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

    final lunarEvents = lunarState.value ?? [];
    final meteorEvents = meteorState.value ?? [];
    final planetEvents = planetState.value ?? [];
    final issEvents = issState.value ?? [];
    final eclipseEvents = eclipseState.value ?? [];

    // Merge and filter by user-enabled categories.
    final selectedDate = ref.watch(selectedDateProvider);
    final todayUtc = DateTime.now().toUtc();
    final isToday = selectedDate.year == todayUtc.year &&
        selectedDate.month == todayUtc.month &&
        selectedDate.day == todayUtc.day;
    final enabledCategories = settings.enabledCategories;
    var filtered = <AstroEvent>[
      ...lunarEvents,
      ...meteorEvents,
      ...planetEvents,
      ...issEvents,
      ...eclipseEvents,
    ].where((e) => enabledCategories.contains(e.category));
    // When viewing today, only show future events.
    if (isToday) {
      filtered = filtered.where((e) => e.isUpcoming);
    }
    final all = filtered.toList()
      ..sort((a, b) => a.dateTimeUtc.compareTo(b.dateTimeUtc));

    return AsyncValue.data(all);
  }

  /// Trigger a full recomputation of upcoming events.
  Future<void> refresh() async {
    ref.read(lunarPhasesProvider.notifier).refresh();
    ref.read(meteorShowerEventsProvider.notifier).refresh();
    ref.read(planetEventsProvider.notifier).refresh();
    ref.read(issPassesProvider.notifier).refresh();
    ref.read(eclipseEventsProvider.notifier).refresh();
  }
}
