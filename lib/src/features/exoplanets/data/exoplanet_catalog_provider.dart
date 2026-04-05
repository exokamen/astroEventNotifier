import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/exoplanet_target.dart';
import 'exoplanet_catalog_service.dart';

/// Provides the [ExoplanetCatalogService] singleton.
final exoplanetCatalogServiceProvider =
    Provider<ExoplanetCatalogService>((ref) {
  return ExoplanetCatalogService();
});

/// Loads the exoplanet transit catalog.
///
/// Prefers a Hive-cached catalog downloaded from the NASA Exoplanet Archive
/// (see [ExoplanetCatalogService]). Falls back to the bundled asset when no
/// online catalog has been fetched yet.
final exoplanetCatalogProvider =
    FutureProvider<List<ExoplanetTarget>>((ref) async {
  final service = ref.watch(exoplanetCatalogServiceProvider);
  final cached = await service.loadCached();
  if (cached != null && cached.isNotEmpty) return cached;

  // Fall back to bundled asset.
  final raw =
      await rootBundle.loadString('assets/data/exoplanet_transits.json');
  final data = jsonDecode(raw) as Map<String, dynamic>;
  return (data['planets'] as List)
      .map((e) => ExoplanetTarget.fromJson(e as Map<String, dynamic>))
      .toList();
});
