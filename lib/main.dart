import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:workmanager/workmanager.dart';

import 'src/app.dart';
import 'src/features/background/data/background_refresh_service.dart';
import 'src/features/events/data/event_cache_repository.dart';
import 'src/features/notifications/application/notification_provider.dart';
import 'src/features/notifications/data/notification_service.dart';
import 'src/features/settings/data/settings_repository.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Hive for local storage
  await Hive.initFlutter();

  // Open required Hive boxes
  await Hive.openBox('settings');
  await Hive.openBox(EventCacheRepository.boxName);

  // Initialize local notifications
  final notificationService = NotificationService();
  await notificationService.initialize();

  // Initialize WorkManager for background refresh (Android / iOS only)
  if (Platform.isAndroid || Platform.isIOS) {
    await Workmanager().initialize(callbackDispatcher);

    // Register (or update) the periodic background task based on saved settings
    final settingsBox = Hive.box('settings');
    final settings = SettingsRepository(settingsBox).load();
    if (settings.backgroundRefreshHours > 0 && settings.notificationsEnabled) {
      await registerBackgroundRefresh(
        intervalHours: settings.backgroundRefreshHours,
        requireWifi: !settings.allowMobileData,
      );
    }
  }

  // Swiss Ephemeris is initialized lazily via ephemerisInitProvider
  // when the first provider that depends on it is read.

  runApp(
    ProviderScope(
      overrides: [
        // Inject the pre-initialized notification service.
        notificationServiceProvider.overrideWithValue(notificationService),
      ],
      child: const AstroApp(),
    ),
  );
}
