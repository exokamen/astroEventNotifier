import 'dart:io' show Platform;

import 'package:hive_flutter/hive_flutter.dart';
import 'package:workmanager/workmanager.dart';

import '../../ephemeris/data/minor_body_update_service.dart';
import '../../events/data/event_cache_repository.dart';
import '../../iss/data/iss_service.dart';
import '../../notifications/data/notification_service.dart';
import '../../settings/data/settings_repository.dart';

// ---------------------------------------------------------------------------
// WorkManager task identifiers
// ---------------------------------------------------------------------------

/// Unique name for the periodic background-refresh task.
const kBackgroundRefreshTask = 'com.stargazer.backgroundRefresh';

/// Unique name for the one-shot "refresh now" task.
const kImmediateRefreshTask = 'com.stargazer.immediateRefresh';

// ---------------------------------------------------------------------------
// Top-level callback dispatcher (must be a top-level or static function)
// ---------------------------------------------------------------------------

/// Entry point invoked by WorkManager in a background isolate.
///
/// Because this runs **outside** the Flutter engine, there is no access to
/// `rootBundle`, Riverpod, or the widget tree. The approach is:
///   1. Re-open the Hive boxes for settings and cached events.
///   2. Read the last-computed event list from the cache.
///   3. Reschedule local notifications from that cached list.
///
/// Full ephemeris recomputation (sweph FFI + assets) only happens when
/// the user opens the app — the background task just keeps notifications
/// aligned with the latest cached data.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    try {
      // ---- Hive ----
      await Hive.initFlutter();

      final settingsBox = await Hive.openBox('settings');
      final cacheBox = await Hive.openBox(EventCacheRepository.boxName);

      // ---- Load persisted data ----
      final settingsRepo = SettingsRepository(settingsBox);
      final settings = settingsRepo.load();
      final cacheRepo = EventCacheRepository(cacheBox);
      final events = cacheRepo.load();

      // ---- Refresh online catalogs (if network available) ----
      // WorkManager's NetworkType constraint already ensures we have the
      // right kind of connection (unmetered/WiFi vs any), so we simply
      // call the update services and let them handle staleness checks.
      try {
        await MinorBodyUpdateService().fetchComets();
      } catch (_) {
        // Non-fatal — continue with cached data.
      }
      try {
        await IssService().fetchIssTle();
      } catch (_) {
        // Non-fatal — continue with cached data.
      }

      // ---- Reschedule notifications ----
      final notificationService = NotificationService();
      await notificationService.initialize();
      await notificationService.scheduleAll(
        events: events,
        settings: settings,
      );

      return true; // success
    } catch (_) {
      return false; // failure — WorkManager will retry
    }
  });
}

// ---------------------------------------------------------------------------
// Helper to register the periodic task
// ---------------------------------------------------------------------------

/// Registers (or re-registers) the periodic background refresh task.
///
/// [intervalHours] controls how often the system will wake the task.
/// Android guarantees at **minimum** 15 minutes between invocations;
/// values below that are clamped by the OS.
///
/// [requireWifi] — when true (default), the task only runs on unmetered
/// connections (WiFi/Ethernet). When false, any network connection suffices.
Future<void> registerBackgroundRefresh({
  int intervalHours = 6,
  bool requireWifi = true,
}) async {
  if (!Platform.isAndroid && !Platform.isIOS) return;
  await Workmanager().cancelByUniqueName(kBackgroundRefreshTask);
  await Workmanager().registerPeriodicTask(
    kBackgroundRefreshTask,
    kBackgroundRefreshTask,
    frequency: Duration(hours: intervalHours),
    constraints: Constraints(
      // Use unmetered (WiFi) by default; connected (any) when mobile data
      // is allowed. This lets the OS gate the task before our code runs.
      networkType:
          requireWifi ? NetworkType.unmetered : NetworkType.connected,
      requiresBatteryNotLow: false,
      requiresCharging: false,
    ),
    existingWorkPolicy: ExistingPeriodicWorkPolicy.replace,
    backoffPolicy: BackoffPolicy.exponential,
    initialDelay: Duration(hours: intervalHours),
  );
}

/// Cancels the periodic background refresh task.
Future<void> cancelBackgroundRefresh() async {
  if (!Platform.isAndroid && !Platform.isIOS) return;
  await Workmanager().cancelByUniqueName(kBackgroundRefreshTask);
}
