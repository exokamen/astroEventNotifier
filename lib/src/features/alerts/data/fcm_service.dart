import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../data/alert_repository.dart';
import '../domain/alert_type.dart';
import '../domain/transient_alert.dart';

/// Whether Firebase was successfully initialized at app startup.
/// Set in main.dart; checked by providers to skip FCM when unavailable.
bool firebaseAvailable = false;

/// Build the notification title from an FCM data payload.
///
/// Mirrors the fallback chain in [TransientAlert.fromFcmData] so that
/// NOAA alerts (which lack a `subject` key) get a descriptive heading.
String _alertTitle(Map<String, dynamic> data) {
  final subject = data['subject'];
  if (subject is String && subject.isNotEmpty) return subject;
  final flareClass = data['flare_class'];
  if (flareClass is String && flareClass.isNotEmpty) {
    return 'Solar Flare: $flareClass-class';
  }
  final name = data['name'];
  if (name is String && name.isNotEmpty) return name;
  if (data.containsKey('kp_index')) {
    return 'Geomagnetic Storm: Kp ${data['kp_index']}';
  }
  return data['title'] as String? ?? 'StarGAZER Alert';
}

/// Handles FCM initialization, topic subscription, and message reception.
class FcmService {
  FirebaseMessaging? _messaging;
  bool _initialized = false;

  /// Stream controller for alerts received while app is in foreground.
  final _foregroundController = StreamController<RemoteMessage>.broadcast();

  /// Stream of FCM messages received while the app is in the foreground.
  Stream<RemoteMessage> get onForegroundMessage => _foregroundController.stream;

  FcmService();

  /// Initialize FCM and listen for foreground messages.
  /// No-op if Firebase is not available.
  Future<void> initialize() async {
    if (_initialized || !firebaseAvailable) return;

    try {
      _messaging = FirebaseMessaging.instance;

      // Request notification permission (Android 13+ / iOS)
      await _messaging!.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      // Create Android notification channel for FCM alerts.
      if (Platform.isAndroid) {
        const channel = AndroidNotificationChannel(
          'stargazer_alerts',
          'Transient Alerts',
          description: 'Real-time astronomical transient alerts',
          importance: Importance.high,
        );
        await FlutterLocalNotificationsPlugin()
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>()
            ?.createNotificationChannel(channel);
      }

      // Listen for foreground messages
      FirebaseMessaging.onMessage.listen((message) {
        _foregroundController.add(message);
        _showLocalNotification(message);
      });

      _initialized = true;
      final token = await _messaging!.getToken();
      debugPrint('FCM initialized — token: $token');
    } catch (e) {
      debugPrint('FCM initialization failed: $e');
      _messaging = null;
    }
  }

  /// Whether FCM is ready to send/receive.
  bool get isAvailable => _initialized && _messaging != null;

  /// Subscribe to an FCM topic (fire-and-forget).
  void subscribe(AlertType type) {
    if (!isAvailable) return;
    _messaging!.subscribeToTopic(type.fcmTopic).then(
      (_) => debugPrint('FCM subscribed to ${type.fcmTopic}'),
      onError: (e) => debugPrint('FCM subscribe error: $e'),
    );
  }

  /// Unsubscribe from an FCM topic (fire-and-forget).
  void unsubscribe(AlertType type) {
    if (!isAvailable) return;
    _messaging!.unsubscribeFromTopic(type.fcmTopic).then(
      (_) => debugPrint('FCM unsubscribed from ${type.fcmTopic}'),
      onError: (e) => debugPrint('FCM unsubscribe error: $e'),
    );
  }

  /// Sync topic subscriptions with the given set of enabled alert types.
  void syncSubscriptions(Set<AlertType> enabled) {
    if (!isAvailable) return;
    for (final type in AlertType.values) {
      if (enabled.contains(type)) {
        subscribe(type);
      } else {
        unsubscribe(type);
      }
    }
  }

  void dispose() {
    _foregroundController.close();
  }

  /// Show a local notification for a foreground FCM message.
  void _showLocalNotification(RemoteMessage message) {
    final data = message.data;
    final title = _alertTitle(data);
    final body = data['event_time'] ?? data['body'] ?? 'Tap for details';

    FlutterLocalNotificationsPlugin().show(
      id: message.hashCode,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'stargazer_alerts',
          'Transient Alerts',
          channelDescription: 'Real-time astronomical transient alerts',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
    );
  }
}

/// Top-level handler for background FCM messages.
///
/// Must be a top-level function (not a method or closure).
/// Runs in a separate isolate — no access to the Riverpod container, so we
/// initialise Hive independently and persist the alert directly.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('FCM background message: ${message.messageId}');

  final data = message.data;
  if (data.isEmpty) return;

  try {
    await Hive.initFlutter();
    final box = await Hive.openBox(AlertRepository.boxName);
    final repo = AlertRepository(box);
    final alert = TransientAlert.fromFcmData(data.cast<String, dynamic>());
    await repo.add(alert);
    await box.close();
    debugPrint('FCM background: stored alert ${alert.id}');

    // Show a local notification so the user sees something in the system tray
    // (data-only messages don't produce a notification automatically).
    final title = _alertTitle(data);
    final body = data['event_time'] ?? data['body'] ?? 'Tap for details';
    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    await plugin.show(
      id: message.hashCode,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'stargazer_alerts',
          'Transient Alerts',
          channelDescription: 'Real-time astronomical transient alerts',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
    );
  } catch (e) {
    debugPrint('FCM background handler error: $e');
  }
}
