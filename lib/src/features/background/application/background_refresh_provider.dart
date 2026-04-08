import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../settings/application/settings_provider.dart';
import '../data/background_refresh_service.dart';

/// Watches [settingsProvider] and registers / cancels the periodic
/// WorkManager task whenever the relevant settings change.
///
/// Eagerly activated in [StarGazerApp] alongside the notification scheduler.
final backgroundRefreshProvider = Provider<void>((ref) {
  final (hours, notifEnabled, mobileData) = ref.watch(
    settingsProvider.select(
      (s) => (s.backgroundRefreshHours, s.notificationsEnabled, s.allowMobileData),
    ),
  );

  final enabled = notifEnabled && hours > 0;

  if (enabled) {
    registerBackgroundRefresh(
      intervalHours: hours,
      requireWifi: !mobileData,
    );
  } else {
    cancelBackgroundRefresh();
  }
});
