import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/variable_star.dart';

/// Loads the bundled variable-star catalog from
/// `assets/data/variable_stars.json`.
final variableStarCatalogProvider =
    FutureProvider<List<VariableStar>>((ref) async {
  final raw =
      await rootBundle.loadString('assets/data/variable_stars.json');
  final data = jsonDecode(raw) as Map<String, dynamic>;

  return (data['stars'] as List)
      .map((e) => VariableStar.fromJson(e as Map<String, dynamic>))
      .toList();
});
