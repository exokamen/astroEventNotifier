import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/astro_event.dart';

/// Provides the aggregated list of upcoming astronomical events.
///
/// In Phase 1 this returns an empty list. Phase 2 will populate it with
/// lunar phases, meteor showers, planet rise/set, ISS passes, and eclipses.
final upcomingEventsProvider =
    NotifierProvider<UpcomingEventsNotifier, AsyncValue<List<AstroEvent>>>(
  UpcomingEventsNotifier.new,
);

class UpcomingEventsNotifier
    extends Notifier<AsyncValue<List<AstroEvent>>> {
  @override
  AsyncValue<List<AstroEvent>> build() {
    return const AsyncValue.data([]);
  }

  /// Trigger a full recomputation of upcoming events.
  /// This will be called when location changes or on periodic refresh.
  Future<void> refresh() async {
    state = const AsyncValue.loading();
    try {
      // TODO(phase2): Aggregate events from all providers (ephemeris, TLE, etc.)
      final events = <AstroEvent>[];
      state = AsyncValue.data(events);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }
}
