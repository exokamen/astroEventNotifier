import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/minor_body.dart';

/// Loads the bundled [MinorBodyCatalog] from `assets/data/minor_bodies.json`.
final minorBodyCatalogProvider = FutureProvider<MinorBodyCatalog>((ref) async {
  final raw = await rootBundle.loadString('assets/data/minor_bodies.json');
  final data = jsonDecode(raw) as Map<String, dynamic>;

  return MinorBodyCatalog(
    asteroids: (data['asteroids'] as List)
        .map((e) => TrackedAsteroid.fromJson(e as Map<String, dynamic>))
        .toList(),
    comets: (data['comets'] as List)
        .map((e) => CometElements.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
});
