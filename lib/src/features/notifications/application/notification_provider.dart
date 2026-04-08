import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../events/application/events_provider.dart';
import '../../settings/application/settings_provider.dart';
import '../data/notification_service.dart';

/// Singleton instance of [NotificationService].
final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService();
});

/// Watches the aggregated event list and user settings, then
/// reschedules all notifications whenever either changes.
final notificationSchedulerProvider = Provider<void>((ref) {
  final eventsAsync = ref.watch(upcomingEventsProvider);
  // Only rebuild when notification-relevant settings change.
  ref.watch(settingsProvider.select(
    (s) => (s.notificationsEnabled, s.notificationLeadMinutes),
  ));
  final settings = ref.read(settingsProvider);
  final service = ref.read(notificationServiceProvider);

  eventsAsync.whenData((events) {
    service.scheduleAll(events: events, settings: settings);
  });
});
