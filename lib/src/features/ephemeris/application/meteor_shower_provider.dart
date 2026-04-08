import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../events/application/selected_date_provider.dart';
import '../../events/domain/astro_event.dart';
import '../../settings/domain/user_settings.dart';
import '../domain/meteor_shower.dart';

/// Raw list of all [MeteorShower] entries loaded from bundled JSON.
final meteorShowerCatalogProvider =
    FutureProvider<List<MeteorShower>>((ref) async {
  final jsonStr =
      await rootBundle.loadString('assets/data/meteor_showers.json');
  final List<dynamic> jsonList = json.decode(jsonStr) as List<dynamic>;
  return jsonList
      .map((e) => MeteorShower.fromJson(e as Map<String, dynamic>))
      .toList();
});

/// Provides upcoming [AstroEvent]s for meteor shower peaks (current and
/// next year to handle year boundaries).
final meteorShowerEventsProvider =
    NotifierProvider<MeteorShowerEventsNotifier, AsyncValue<List<AstroEvent>>>(
  MeteorShowerEventsNotifier.new,
);

class MeteorShowerEventsNotifier
    extends Notifier<AsyncValue<List<AstroEvent>>> {
  @override
  AsyncValue<List<AstroEvent>> build() {
    final catalogState = ref.watch(meteorShowerCatalogProvider);
    ref.watch(selectedDateProvider); // retain dep for midnight rebuild
    final startDate = DateTime.now().toUtc();
    return catalogState.when(
      data: (catalog) {
        _compute(catalog, startDate);
        try { return state; } catch (_) { return const AsyncValue.loading(); }
      },
      loading: () => const AsyncValue.loading(),
      error: (e, st) => AsyncValue.error(e, st),
    );
  }

  void _compute(List<MeteorShower> catalog, DateTime startDate) {
    final now = startDate;
    final thisYear = now.year;
    final events = <AstroEvent>[];

    for (final shower in catalog) {
      // Generate events for this year and next to handle year boundaries.
      for (final year in [thisYear, thisYear + 1]) {
        final peak = shower.peakDateUtc(year);
        final start = shower.startDateUtc(year);
        final end = shower.endDateUtc(year);

        // Only include if the peak is in the future, or the shower is still
        // active (end date hasn't passed).
        if (end.isBefore(now)) continue;

        events.add(AstroEvent(
          id: 'meteor_${shower.name.replaceAll(' ', '_')}_$year',
          title: '${shower.name} Peak',
          description:
              '${shower.name} meteor shower — ZHR ≈ ${shower.zhr}, '
              'speed ${shower.speed.toStringAsFixed(0)} km/s. '
              'Active ${_monthDay(start)} – ${_monthDay(end)}. '
              'Parent body: ${shower.parentBody}.',
          category: EventCategory.meteorShowers,
          dateTimeUtc: peak,
          endDateTimeUtc: end,
          raDeg: shower.radiantRA,
          decDeg: shower.radiantDec,
          targetName: shower.name,
        ));
      }
    }

    // De-duplicate (keep earliest per name) and sort by date.
    final seen = <String>{};
    final unique = <AstroEvent>[];
    events.sort((a, b) => a.dateTimeUtc.compareTo(b.dateTimeUtc));
    for (final e in events) {
      if (seen.add(e.id)) unique.add(e);
    }

    state = AsyncValue.data(unique);
  }

  Future<void> refresh() async {
    final catalog = ref.read(meteorShowerCatalogProvider).value;
    if (catalog != null) _compute(catalog, DateTime.now().toUtc());
  }

  static String _monthDay(DateTime dt) {
    const months = [
      '', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[dt.month]} ${dt.day}';
  }
}
