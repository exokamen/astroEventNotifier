import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../events/domain/astro_event.dart';
import '../../settings/domain/user_settings.dart';
import 'ephemeris_provider.dart';

/// Provides a list of upcoming [AstroEvent]s for the next 8 lunar phases.
final lunarPhasesProvider =
    NotifierProvider<LunarPhasesNotifier, AsyncValue<List<AstroEvent>>>(
  LunarPhasesNotifier.new,
);

class LunarPhasesNotifier extends Notifier<AsyncValue<List<AstroEvent>>> {
  @override
  AsyncValue<List<AstroEvent>> build() {
    // Wait for ephemeris to be ready, then compute.
    final initState = ref.watch(ephemerisInitProvider);
    return initState.when(
      data: (_) {
        _compute();
        return const AsyncValue.loading();
      },
      loading: () => const AsyncValue.loading(),
      error: (e, st) => AsyncValue.error(e, st),
    );
  }

  Future<void> _compute() async {
    try {
      final service = ref.read(ephemerisServiceProvider);
      final now = DateTime.now().toUtc();
      final phases = service.upcomingLunarPhases(now, count: 8);

      final events = phases.map((p) {
        final illumPct = (p.illumination * 100).toStringAsFixed(0);
        return AstroEvent(
          id: 'lunar_${p.type.name}_${p.dateTimeUtc.millisecondsSinceEpoch}',
          title: p.type.displayName,
          description:
              '${p.type.displayName} — Moon illumination $illumPct%.',
          category: EventCategory.lunarPhases,
          dateTimeUtc: p.dateTimeUtc,
        );
      }).toList()
        ..sort((a, b) => a.dateTimeUtc.compareTo(b.dateTimeUtc));

      state = AsyncValue.data(events);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// Force recomputation.
  Future<void> refresh() => _compute();
}
