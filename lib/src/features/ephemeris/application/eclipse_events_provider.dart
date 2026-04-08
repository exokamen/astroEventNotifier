import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sweph/sweph.dart';

import '../../events/application/selected_date_provider.dart';
import '../../events/domain/astro_event.dart';
import '../../location/application/location_provider.dart';
import '../../location/domain/geo_location.dart';
import '../../settings/domain/user_settings.dart';
import 'ephemeris_provider.dart';

/// Provides upcoming solar and lunar eclipse events for the user's location.
final eclipseEventsProvider =
    NotifierProvider<EclipseEventsNotifier, AsyncValue<List<AstroEvent>>>(
  EclipseEventsNotifier.new,
);

class EclipseEventsNotifier extends Notifier<AsyncValue<List<AstroEvent>>> {
  @override
  AsyncValue<List<AstroEvent>> build() {
    final initState = ref.watch(ephemerisInitProvider);
    final locState = ref.watch(locationProvider);
    ref.watch(selectedDateProvider); // retain dep for midnight rebuild
    final startDate = DateTime.now().toUtc();

    return initState.when(
      data: (_) => locState.when(
        data: (location) {
          _compute(location, startDate);
          try { return state; } catch (_) { return const AsyncValue.loading(); }
        },
        loading: () => const AsyncValue.loading(),
        error: (e, st) => AsyncValue.error(e, st),
      ),
      loading: () => const AsyncValue.loading(),
      error: (e, st) => AsyncValue.error(e, st),
    );
  }

  Future<void> _compute(GeoLocation location, DateTime startDate) async {
    try {
      final service = ref.read(ephemerisServiceProvider);
      final now = startDate;
      final jdStart = service.dateTimeToJd(now);
      final geoPos = GeoPosition(
        location.longitude,
        location.latitude,
        location.altitude,
      );

      final events = <AstroEvent>[];

      // Next 3 solar eclipses (local)
      var jd = jdStart;
      for (var i = 0; i < 3; i++) {
        final info = Sweph.swe_sol_eclipse_when_loc(
          jd,
          SwephFlag.SEFLG_SWIEPH,
          geoPos,
          false,
        );
        final times = info.times ?? const <double>[];
        final maxJd = times.isNotEmpty ? times[0] : 0.0;
        if (maxJd <= 0) break;
        final dt = service.jdToDateTime(maxJd);
        if (dt.isAfter(now)) {
          final type = _solarType(info.eclipseType ?? EclipseFlag(0));
          final sunPos = service.horizontalPosition(
            HeavenlyBody.SE_SUN,
            dt,
            location,
          );
          events.add(AstroEvent(
            id: 'solar_${dt.millisecondsSinceEpoch}',
            title: type,
            description: 'Solar eclipse visible from your location.',
            category: EventCategory.eclipses,
            dateTimeUtc: dt,
            altitudeDeg: sunPos.apparentAltitudeDeg,
            azimuthDeg: sunPos.azimuthDeg,
          ));
        }
        jd = maxJd + 10; // move forward to avoid returning the same eclipse
      }

      // Next 3 lunar eclipses (local)
      jd = jdStart;
      for (var i = 0; i < 3; i++) {
        final info = Sweph.swe_lun_eclipse_when_loc(
          jd,
          SwephFlag.SEFLG_SWIEPH,
          geoPos,
          false,
        );
        final times = info.times ?? const <double>[];
        final maxJd = times.isNotEmpty ? times[0] : 0.0;
        if (maxJd <= 0) break;
        final dt = service.jdToDateTime(maxJd);
        if (dt.isAfter(now)) {
          final type = _lunarType(info.eclipseType ?? EclipseFlag(0));
          final moonPos = service.horizontalPosition(
            HeavenlyBody.SE_MOON,
            dt,
            location,
          );
          events.add(AstroEvent(
            id: 'lunar_${dt.millisecondsSinceEpoch}',
            title: type,
            description: 'Lunar eclipse visible from your location.',
            category: EventCategory.eclipses,
            dateTimeUtc: dt,
            altitudeDeg: moonPos.apparentAltitudeDeg,
            azimuthDeg: moonPos.azimuthDeg,
          ));
        }
        jd = maxJd + 10;
      }

      events.sort((a, b) => a.dateTimeUtc.compareTo(b.dateTimeUtc));
      state = AsyncValue.data(events);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> refresh() async {
    final loc = ref.read(locationProvider).value;
    if (loc != null) _compute(loc, DateTime.now().toUtc());
  }

  static String _solarType(EclipseFlag flag) {
    if (_has(flag, EclipseFlag.SE_ECL_ANNULAR_TOTAL)) {
      return 'Hybrid Solar Eclipse';
    }
    if (_has(flag, EclipseFlag.SE_ECL_TOTAL)) {
      return 'Total Solar Eclipse';
    }
    if (_has(flag, EclipseFlag.SE_ECL_ANNULAR)) {
      return 'Annular Solar Eclipse';
    }
    return 'Partial Solar Eclipse';
  }

  static String _lunarType(EclipseFlag flag) {
    if (_has(flag, EclipseFlag.SE_ECL_TOTAL)) {
      return 'Total Lunar Eclipse';
    }
    if (_has(flag, EclipseFlag.SE_ECL_PARTIAL)) {
      return 'Partial Lunar Eclipse';
    }
    return 'Penumbral Lunar Eclipse';
  }

  static bool _has(EclipseFlag flag, EclipseFlag bit) {
    return (flag.value & bit.value) != 0;
  }
}
