import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/exoplanet_target.dart';

/// Loads the bundled exoplanet transit catalog from
/// `assets/data/exoplanet_transits.json`.
final exoplanetCatalogProvider =
    FutureProvider<List<ExoplanetTarget>>((ref) async {
  final raw =
      await rootBundle.loadString('assets/data/exoplanet_transits.json');
  final data = jsonDecode(raw) as Map<String, dynamic>;

  return (data['planets'] as List)
      .map((e) => ExoplanetTarget.fromJson(e as Map<String, dynamic>))
      .toList();
});
