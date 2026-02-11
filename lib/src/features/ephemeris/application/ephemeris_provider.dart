import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/ephemeris_service.dart';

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
