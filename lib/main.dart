import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:workmanager/workmanager.dart';

import 'src/app.dart';
import 'src/features/alerts/data/alert_repository.dart';
import 'src/features/alerts/data/fcm_service.dart';
import 'src/features/background/data/background_refresh_service.dart';
import 'src/features/custom_targets/data/custom_target_repository.dart';
import 'src/features/events/data/event_cache_repository.dart';
import 'src/features/events/data/favorite_repository.dart';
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
  await Hive.openBox(AlertRepository.boxName);
  await Hive.openBox(FavoriteRepository.boxName);
  await Hive.openBox(CustomTargetRepository.boxName);

  // Initialize Firebase (FCM for transient push alerts, Crashlytics).
  // Requires google-services.json in android/app/.
  try {
    await Firebase.initializeApp();
    firebaseAvailable = true;
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    // Crashlytics: forward all Flutter framework errors.
    FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
    // Catch asynchronous errors not handled by Flutter.
    PlatformDispatcher.instance.onError = (error, stack) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
      return true;
    };
  } catch (e) {
    debugPrint('Firebase init skipped (no google-services.json?): $e');
  }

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
      child: const StarGazerApp(),
    ),
  );
}
