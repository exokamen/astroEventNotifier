import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_10y.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../../events/domain/astro_event.dart';
import '../../settings/domain/user_settings.dart';

/// Handles scheduling and cancelling local notifications for astronomical
/// events based on user preferences.
class NotificationService {
  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  NotificationService({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  // ---------------------------------------------------------------------------
  // Initialisation
  // ---------------------------------------------------------------------------

  /// Initialise the local notifications plugin and timezone database.
  Future<void> initialize() async {
    if (_initialized) return;

    // Initialise the timezone database.
    tz.initializeTimeZones();

    // Android init settings.
    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );

    // macOS / iOS init settings (for dev testing).
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      macOS: darwinSettings,
      iOS: darwinSettings,
    );

    await _plugin.initialize(settings: initSettings);
    _initialized = true;
  }

  // ---------------------------------------------------------------------------
  // Scheduling
  // ---------------------------------------------------------------------------

  /// Schedule notifications for all [events] according to [settings].
  ///
  /// This cancels all existing scheduled notifications first, then schedules
  /// a new notification for each upcoming event at each configured lead time.
  Future<void> scheduleAll({
    required List<AstroEvent> events,
    required UserSettings settings,
  }) async {
    if (!_initialized) return;

    // Cancel everything and start fresh.
    await _plugin.cancelAll();

    if (!settings.notificationsEnabled) return;

    final now = DateTime.now().toUtc();
    final enabledCategories = settings.enabledCategories;
    final leadMinutes = settings.notificationLeadMinutes;

    if (leadMinutes.isEmpty) return;

    final localTz = tz.local;
    var idCounter = 0;

    for (final event in events) {
      if (!enabledCategories.contains(event.category)) continue;
      if (!event.dateTimeUtc.isAfter(now)) continue;

      for (final lead in leadMinutes) {
        final notifyUtc = event.dateTimeUtc.subtract(
          Duration(minutes: lead),
        );

        // Don't schedule notifications in the past.
        if (!notifyUtc.isAfter(now)) continue;

        final scheduledDate = tz.TZDateTime.from(notifyUtc, localTz);
        final notifId = idCounter++;

        // Android has a limit of 500 pending alarms.
        if (notifId >= 490) return;

        final leadLabel = _leadLabel(lead);
        await _plugin.zonedSchedule(
          id: notifId,
          title: '${event.title} — $leadLabel',
          body: event.description,
          scheduledDate: scheduledDate,
          notificationDetails: _detailsForCategory(event.category),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: event.id,
        );
      }
    }
  }

  /// Cancel all scheduled notifications.
  Future<void> cancelAll() async {
    if (!_initialized) return;
    await _plugin.cancelAll();
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  static String _leadLabel(int minutes) {
    if (minutes >= 60) {
      final h = minutes ~/ 60;
      final m = minutes % 60;
      if (m == 0) return 'in $h hr';
      return 'in ${h}h ${m}m';
    }
    return 'in $minutes min';
  }

  /// Per-category notification channel (Android) / details.
  static NotificationDetails _detailsForCategory(EventCategory category) {
    final channelId = 'astro_${category.name}';
    final channelName = category.displayName;
    final channelDesc = '${category.description} notifications';

    final androidDetails = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: channelDesc,
      importance: Importance.high,
      priority: Priority.high,
    );

    const darwinDetails = DarwinNotificationDetails();

    return NotificationDetails(
      android: androidDetails,
      macOS: darwinDetails,
      iOS: darwinDetails,
    );
  }
}
