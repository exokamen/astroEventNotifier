import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'src/app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Hive for local storage
  await Hive.initFlutter();

  // Open settings box
  await Hive.openBox('settings');

  // Swiss Ephemeris is initialized lazily via ephemerisInitProvider
  // when the first provider that depends on it is read.

  runApp(
    const ProviderScope(
      child: AstroApp(),
    ),
  );
}
