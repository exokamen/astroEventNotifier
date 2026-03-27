import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/asteroid_position_service.dart';
import '../data/comet_position_service.dart';
import '../data/ephemeris_service.dart';
import '../data/observability_service.dart';

/// Provides the [EphemerisService] singleton.
///
/// The service must be initialized before use. The [ephemerisInitProvider]
/// future completes once initialization is done.
final ephemerisServiceProvider = Provider<EphemerisService>((ref) {
  return EphemerisService();
});

/// Awaitable provider that ensures [EphemerisService.initialize] has
/// been called. Widgets / other providers should `await` this before
/// performing any computation.
final ephemerisInitProvider = FutureProvider<void>((ref) async {
  final service = ref.watch(ephemerisServiceProvider);
  await service.initialize();
});

/// Provides the [CometPositionService] singleton.
final cometPositionServiceProvider = Provider<CometPositionService>((ref) {
  return CometPositionService(ref.watch(ephemerisServiceProvider));
});

/// Provides the [AsteroidPositionService] singleton.
final asteroidPositionServiceProvider =
    Provider<AsteroidPositionService>((ref) {
  return AsteroidPositionService(ref.watch(ephemerisServiceProvider));
});

/// Provides the [ObservabilityService] singleton.
final observabilityServiceProvider = Provider<ObservabilityService>((ref) {
  return ObservabilityService(ref.watch(ephemerisServiceProvider));
});
