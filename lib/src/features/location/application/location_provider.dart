import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';

import '../data/location_service.dart';
import '../domain/geo_location.dart';

/// Provides the [LocationService] singleton.
final locationServiceProvider = Provider<LocationService>((ref) {
  final box = Hive.box('settings');
  return LocationService(box);
});

/// Holds the user's current location as mutable app state.
/// Initialized from Hive on first read; updated via GPS or manual entry.
final locationProvider =
    NotifierProvider<LocationNotifier, AsyncValue<GeoLocation>>(
  LocationNotifier.new,
);

class LocationNotifier extends Notifier<AsyncValue<GeoLocation>> {
  @override
  AsyncValue<GeoLocation> build() {
    final service = ref.watch(locationServiceProvider);
    final saved = service.getSavedLocation();
    if (saved != null) {
      return AsyncValue.data(saved);
    }
    return const AsyncValue.loading();
  }

  /// Request current GPS position.
  Future<void> fetchCurrentPosition() async {
    final service = ref.read(locationServiceProvider);
    state = const AsyncValue.loading();
    try {
      final location = await service.getCurrentPosition();
      state = AsyncValue.data(location);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// Manually set a location (e.g., from a picker or typed coordinates).
  Future<void> setManualLocation(GeoLocation location) async {
    final service = ref.read(locationServiceProvider);
    await service.saveLocation(location);
    state = AsyncValue.data(location);
  }
}
