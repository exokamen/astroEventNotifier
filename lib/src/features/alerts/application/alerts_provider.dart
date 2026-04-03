import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';

import '../../settings/application/settings_provider.dart';
import '../data/alert_repository.dart';
import '../data/fcm_service.dart';
import '../domain/transient_alert.dart';

// ---------------------------------------------------------------------------
// FCM service singleton
// ---------------------------------------------------------------------------

final fcmServiceProvider = Provider<FcmService>((ref) {
  final fcm = FcmService();
  // Initialize asynchronously — safe even if Firebase is unavailable.
  fcm.initialize();
  return fcm;
});

// ---------------------------------------------------------------------------
// Alert repository
// ---------------------------------------------------------------------------

final alertRepositoryProvider = Provider<AlertRepository>((ref) {
  final box = Hive.box(AlertRepository.boxName);
  return AlertRepository(box);
});

// ---------------------------------------------------------------------------
// Alerts state
// ---------------------------------------------------------------------------

final alertsProvider =
    NotifierProvider<AlertsNotifier, List<TransientAlert>>(AlertsNotifier.new);

class AlertsNotifier extends Notifier<List<TransientAlert>> {
  @override
  List<TransientAlert> build() {
    final repo = ref.watch(alertRepositoryProvider);
    final settings = ref.read(settingsProvider);

    // Re-filter when the magnitude threshold changes, without
    // re-initialising FCM stream subscriptions.
    ref.listen(settingsProvider, (prev, next) {
      if (prev?.alertMagnitudeThreshold != next.alertMagnitudeThreshold) {
        final all = ref.read(alertRepositoryProvider).loadAll();
        state = _applyMagnitudeFilter(all, next.alertMagnitudeThreshold);
      }
    });

    // Listen for foreground FCM messages and add them.
    final fcm = ref.watch(fcmServiceProvider);
    final sub = fcm.onForegroundMessage.listen((message) {
      _handleMessage(message);
    });

    // Also listen for notification taps (app opened from background).
    // Only set up if Firebase is available.
    StreamSubscription<RemoteMessage>? openSub;
    if (firebaseAvailable) {
      try {
        openSub =
            FirebaseMessaging.onMessageOpenedApp.listen((message) {
          _handleMessage(message);
        });
      } catch (_) {
        // Firebase not available — skip.
      }
    }

    // Reload from Hive when the app resumes from background so that
    // alerts persisted by the background FCM handler become visible
    // without the user having to tap the notification.
    final lifecycleListener = AppLifecycleListener(
      onStateChange: (state) {
        if (state == AppLifecycleState.resumed) {
          reload();
        }
      },
    );

    ref.onDispose(() {
      sub.cancel();
      openSub?.cancel();
      lifecycleListener.dispose();
    });

    // Check for a message that launched the app from terminated state.
    if (firebaseAvailable) {
      FirebaseMessaging.instance.getInitialMessage().then((message) {
        if (message != null) {
          _handleMessage(message);
        }
      }).catchError((_) {});
    }

    // Load persisted alerts, filtered by user's magnitude threshold.
    final all = repo.loadAll();
    return _applyMagnitudeFilter(all, settings.alertMagnitudeThreshold);
  }

  void _handleMessage(RemoteMessage message) {
    final data = message.data;
    debugPrint('FCM message received — data: $data, notification: ${message.notification?.title}');

    if (data.isEmpty) return;

    final alert = TransientAlert.fromFcmData(data.cast<String, dynamic>());
    final repo = ref.read(alertRepositoryProvider);
    repo.add(alert);

    // Re-apply filter and update state
    final settings = ref.read(settingsProvider);
    final all = repo.loadAll();
    state = _applyMagnitudeFilter(all, settings.alertMagnitudeThreshold);
  }

  /// Mark a single alert as read.
  Future<void> markRead(String alertId) async {
    final repo = ref.read(alertRepositoryProvider);
    await repo.markRead(alertId);
    state = [
      for (final a in state)
        if (a.id == alertId) a.copyWith(read: true) else a,
    ];
  }

  /// Mark all alerts as read.
  Future<void> markAllRead() async {
    final repo = ref.read(alertRepositoryProvider);
    await repo.markAllRead();
    state = [for (final a in state) a.copyWith(read: true)];
  }

  /// Clear all alerts.
  Future<void> clearAll() async {
    final repo = ref.read(alertRepositoryProvider);
    await repo.clearAll();
    state = [];
  }

  /// Clear all non-favorited alerts, keeping favorites.
  Future<void> clearNonFavorited() async {
    final repo = ref.read(alertRepositoryProvider);
    await repo.clearNonFavorited();
    final settings = ref.read(settingsProvider);
    state = _applyMagnitudeFilter(
        repo.loadAll(), settings.alertMagnitudeThreshold);
  }

  /// Toggle the favorited flag on an alert.
  Future<void> toggleFavorite(String alertId) async {
    final repo = ref.read(alertRepositoryProvider);
    await repo.toggleFavorite(alertId);
    state = [
      for (final a in state)
        if (a.id == alertId) a.copyWith(favorited: !a.favorited) else a,
    ];
  }

  /// Reload alerts from storage.
  ///
  /// Reopens the Hive box first so the main isolate sees alerts persisted
  /// by the background FCM handler (which runs in a separate isolate).
  Future<void> reload() async {
    final repo = ref.read(alertRepositoryProvider);
    await repo.reopenBox();
    final settings = ref.read(settingsProvider);
    state = _applyMagnitudeFilter(
        repo.loadAll(), settings.alertMagnitudeThreshold);
  }

  List<TransientAlert> _applyMagnitudeFilter(
    List<TransientAlert> alerts,
    double? threshold,
  ) {
    if (threshold == null) return alerts;
    return alerts.where((a) {
      // If no magnitude data, show the alert (don't filter it out).
      if (a.magnitude == null) return true;
      // Lower magnitude = brighter. Show if brighter than threshold.
      return a.magnitude! <= threshold;
    }).toList();
  }
}

// ---------------------------------------------------------------------------
// Unread count
// ---------------------------------------------------------------------------

final unreadAlertCountProvider = Provider<int>((ref) {
  final alerts = ref.watch(alertsProvider);
  return alerts.where((a) => !a.read).length;
});

// ---------------------------------------------------------------------------
// FCM topic subscription sync
// ---------------------------------------------------------------------------

/// Watches alert settings and syncs FCM topic subscriptions.
final alertSubscriptionSyncProvider = Provider<void>((ref) {
  final settings = ref.watch(settingsProvider);
  final fcm = ref.read(fcmServiceProvider);

  // Sync subscriptions whenever enabled alert types change.
  fcm.syncSubscriptions(settings.enabledAlertTypes);
});
