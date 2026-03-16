import 'package:hive/hive.dart';

import '../../ephemeris/data/minor_body_update_service.dart';
import '../../iss/data/iss_service.dart';
import '../domain/catalog_freshness.dart';
import 'connectivity_service.dart';

// ---------------------------------------------------------------------------
// Result
// ---------------------------------------------------------------------------

/// Outcome of a catalog-update attempt.
class CatalogUpdateResult {
  /// Whether at least some catalogs were refreshed.
  final bool attempted;

  /// Whether all attempted updates succeeded.
  final bool success;

  /// Human-readable status message.
  final String message;

  const CatalogUpdateResult({
    required this.attempted,
    required this.success,
    required this.message,
  });

  const CatalogUpdateResult.skipped(this.message)
      : attempted = false,
        success = false;
}

// ---------------------------------------------------------------------------
// Service
// ---------------------------------------------------------------------------

/// Orchestrates online catalog updates across all data sources,
/// respecting connectivity and user preferences.
///
/// Currently manages:
///   • Comet orbital elements (MPC, via [MinorBodyUpdateService])
///   • ISS TLE (CelesTrak, via [IssService])
///
/// Additional catalogs (exoplanet transits, variable stars) use bundled
/// data that changes infrequently and may be added to online updates in
/// the future.
class CatalogUpdateService {
  final ConnectivityService _connectivity;
  final MinorBodyUpdateService _minorBodyService;
  final IssService _issService;

  CatalogUpdateService({
    required ConnectivityService connectivity,
    required MinorBodyUpdateService minorBodyService,
    required IssService issService,
  })  : _connectivity = connectivity,
        _minorBodyService = minorBodyService,
        _issService = issService;

  // -----------------------------------------------------------------------
  // Update all catalogs
  // -----------------------------------------------------------------------

  /// Attempt to update all online catalogs.
  ///
  /// Checks connectivity first. Returns a [CatalogUpdateResult] describing
  /// what happened. Individual catalog failures are caught and reported but
  /// do not prevent other catalogs from updating.
  Future<CatalogUpdateResult> updateAll({
    required bool allowMobileData,
    bool forceRefresh = false,
  }) async {
    final canProceed =
        await _connectivity.canUpdate(allowMobileData: allowMobileData);
    if (!canProceed) {
      final status = await _connectivity.status;
      if (status == ConnectionStatus.none) {
        return const CatalogUpdateResult.skipped('No internet connection');
      }
      return const CatalogUpdateResult.skipped(
        'Catalog updates are WiFi-only. Enable mobile data in settings.',
      );
    }

    final errors = <String>[];

    // --- Comets ---
    try {
      await _minorBodyService.fetchComets(forceRefresh: forceRefresh);
    } catch (e) {
      errors.add('Comets: $e');
    }

    // --- ISS TLE ---
    try {
      await _issService.fetchIssTle(forceRefresh: forceRefresh);
    } catch (e) {
      errors.add('ISS TLE: $e');
    }

    if (errors.isEmpty) {
      return const CatalogUpdateResult(
        attempted: true,
        success: true,
        message: 'All catalogs updated',
      );
    }

    return CatalogUpdateResult(
      attempted: true,
      success: false,
      message: 'Some updates failed: ${errors.join('; ')}',
    );
  }

  // -----------------------------------------------------------------------
  // Freshness
  // -----------------------------------------------------------------------

  /// Read the cached timestamps from all Hive boxes and return a
  /// [CatalogFreshness] snapshot.
  Future<CatalogFreshness> freshness() async {
    DateTime? cometsTs;
    DateTime? issTs;

    try {
      final minorBox = await Hive.openBox(MinorBodyUpdateService.boxName);
      final raw = minorBox.get('fetched_at') as String?;
      if (raw != null) cometsTs = DateTime.tryParse(raw);
    } catch (_) {}

    try {
      issTs = await _issService.lastFetchedAt();
    } catch (_) {}

    return CatalogFreshness(
      cometsUpdatedAt: cometsTs,
      issTleUpdatedAt: issTs,
    );
  }
}
