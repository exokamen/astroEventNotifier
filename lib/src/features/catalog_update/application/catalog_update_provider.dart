import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../ephemeris/data/minor_body_catalog.dart';
import '../../iss/application/iss_passes_provider.dart';
import '../../settings/application/settings_provider.dart';
import '../data/catalog_update_service.dart';
import '../data/connectivity_service.dart';
import '../domain/catalog_freshness.dart';

// ---------------------------------------------------------------------------
// Singletons
// ---------------------------------------------------------------------------

/// Provides the [ConnectivityService] singleton.
final connectivityServiceProvider = Provider<ConnectivityService>((ref) {
  return ConnectivityService();
});

/// Provides the [CatalogUpdateService] singleton.
final catalogUpdateServiceProvider = Provider<CatalogUpdateService>((ref) {
  return CatalogUpdateService(
    connectivity: ref.watch(connectivityServiceProvider),
    minorBodyService: ref.watch(minorBodyUpdateServiceProvider),
    issService: ref.watch(issServiceProvider),
  );
});

// ---------------------------------------------------------------------------
// Freshness
// ---------------------------------------------------------------------------

/// Provides a snapshot of catalog freshness (last-updated timestamps).
///
/// Invalidate this provider after a catalog update to refresh the UI.
final catalogFreshnessProvider =
    FutureProvider<CatalogFreshness>((ref) async {
  final service = ref.watch(catalogUpdateServiceProvider);
  return service.freshness();
});

// ---------------------------------------------------------------------------
// Auto-update on app launch
// ---------------------------------------------------------------------------

/// Eagerly activated provider that triggers a silent catalog update when
/// the app starts, respecting the user's connectivity preferences.
///
/// The update runs asynchronously and does not block the UI. Failures are
/// silently ignored — the app continues with bundled/cached data.
final catalogAutoUpdateProvider = FutureProvider<void>((ref) async {
  final service = ref.read(catalogUpdateServiceProvider);
  final settings = ref.read(settingsProvider);
  await service.updateAll(allowMobileData: settings.allowMobileData);
  // Refresh the freshness indicator after update.
  ref.invalidate(catalogFreshnessProvider);
});
