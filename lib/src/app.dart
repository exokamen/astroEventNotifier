
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'features/location/application/location_provider.dart';
import 'features/location/presentation/location_screen.dart';

import 'features/alerts/application/alerts_provider.dart';
import 'features/background/application/background_refresh_provider.dart';
import 'features/catalog_update/application/catalog_update_provider.dart';
import 'features/notifications/application/notification_provider.dart';
import 'routing/app_router.dart';

class StarGazerApp extends ConsumerStatefulWidget {
  const StarGazerApp({super.key});

  @override
  ConsumerState<StarGazerApp> createState() => _StarGazerAppState();
}

class _StarGazerAppState extends ConsumerState<StarGazerApp> {
  bool _locationPrompted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_locationPrompted) {
      final locationState = ref.read(locationProvider);
      if (locationState is AsyncLoading ||
          (locationState is AsyncData && locationState.value == null)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _showLocationRequiredDialog();
        });
        _locationPrompted = true;
      }
    }
  }

  void _showLocationRequiredDialog() {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Set Your Location'),
        content: const Text(
          'To show visible events, please set your observation location.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const LocationScreen(),
                ),
              );
            },
            child: const Text('Set Location'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);

    // Eagerly activate the notification scheduler so it watches
    // event & settings changes and reschedules notifications.
    ref.watch(notificationSchedulerProvider);

    // Eagerly activate the background refresh watcher so it
    // registers / cancels the periodic WorkManager task.
    ref.watch(backgroundRefreshProvider);

    // Trigger a silent catalog update on app launch (WiFi-only by default).
    // Runs asynchronously — does not block the UI.
    ref.watch(catalogAutoUpdateProvider);

    // Activate FCM topic subscription sync (listen-only — does not
    // trigger a rebuild of the root widget when settings change).
    ref.listen(alertSubscriptionSyncProvider, (_, _) {});

    return MaterialApp.router(
      title: 'StarGAZER',
      debugShowCheckedModeBanner: false,
      theme: _buildDarkTheme(),
      routerConfig: router,
    );
  }

  ThemeData _buildDarkTheme() {
    return ThemeData(
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF1A237E), // deep indigo
        brightness: Brightness.dark,
      ),
      useMaterial3: true,
      appBarTheme: const AppBarTheme(
        centerTitle: true,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }
}
