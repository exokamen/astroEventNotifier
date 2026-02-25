import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/minor_body.dart';
import 'minor_body_update_service.dart';

/// Loads the bundled [MinorBodyCatalog] from `assets/data/minor_bodies.json`
/// and merges any online-fetched comets from the [MinorBodyUpdateService].
final minorBodyCatalogProvider = FutureProvider<MinorBodyCatalog>((ref) async {
  final raw = await rootBundle.loadString('assets/data/minor_bodies.json');
  final data = jsonDecode(raw) as Map<String, dynamic>;

  final bundledComets = (data['comets'] as List)
      .map((e) => CometElements.fromJson(e as Map<String, dynamic>))
      .toList();

  // Try to merge online-fetched comets (non-blocking – falls back to
  // bundled catalog on failure).
  final updateService = ref.read(minorBodyUpdateServiceProvider);
  List<CometElements> onlineComets;
  try {
    onlineComets = await updateService.fetchComets();
  } catch (_) {
    onlineComets = [];
  }

  // Merge: online comets override bundled ones with the same designation;
  // bundled comets that are not online are kept.
  final mergedComets = _mergeComets(bundledComets, onlineComets);

  return MinorBodyCatalog(
    asteroids: (data['asteroids'] as List)
        .map((e) => TrackedAsteroid.fromJson(e as Map<String, dynamic>))
        .toList(),
    elementAsteroids: (data['elementAsteroids'] as List? ?? [])
        .map((e) => AsteroidElements.fromJson(e as Map<String, dynamic>))
        .toList(),
    comets: mergedComets,
  );
});

/// Merge bundled and online comet lists, preferring online elements when
/// the same designation exists in both.
List<CometElements> _mergeComets(
  List<CometElements> bundled,
  List<CometElements> online,
) {
  if (online.isEmpty) return bundled;

  final map = <String, CometElements>{};
  for (final c in bundled) {
    map[c.designation] = c;
  }
  for (final c in online) {
    map[c.designation] = c;
  }
  return map.values.toList();
}

/// Provider for the [MinorBodyUpdateService] singleton.
final minorBodyUpdateServiceProvider = Provider<MinorBodyUpdateService>((ref) {
  return MinorBodyUpdateService();
});
