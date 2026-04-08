
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'features/location/application/location_provider.dart';
import 'features/location/presentation/location_screen.dart';

import 'features/alerts/application/alerts_provider.dart';
import 'features/background/application/background_refresh_provider.dart';
import 'features/catalog_update/application/catalog_update_provider.dart';
import 'features/notifications/application/notification_provider.dart';
import 'features/settings/application/settings_provider.dart';
import 'features/settings/domain/user_settings.dart';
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
    final themeMode = ref.watch(
      settingsProvider.select((s) => s.themeMode),
    );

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

    final isLight = themeMode == AppThemeMode.light ||
        (themeMode == AppThemeMode.system &&
            MediaQuery.platformBrightnessOf(context) == Brightness.light);

    final theme = switch (themeMode) {
      AppThemeMode.system => isLight ? _buildLightTheme() : _buildDarkTheme(),
      AppThemeMode.dark => _buildDarkTheme(),
      AppThemeMode.light => _buildLightTheme(),
      AppThemeMode.observatory => _buildObservatoryTheme(),
    };

    // Set system nav bar color to match theme.
    final navColor = theme.scaffoldBackgroundColor;
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
      systemNavigationBarColor: navColor,
      systemNavigationBarIconBrightness:
          isLight ? Brightness.dark : Brightness.light,
    ));

    return MaterialApp.router(
      title: 'StarGAZER',
      debugShowCheckedModeBanner: false,
      theme: theme,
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

  ThemeData _buildLightTheme() {
    return ThemeData(
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF1A237E), // deep indigo
        brightness: Brightness.light,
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

  ThemeData _buildObservatoryTheme() {
    const bg = Color(0xFF000000);
    const surface = Color(0xFF0A0A0A);
    const primary = Color(0xFFCC0000);
    const secondary = Color(0xFF880000);
    const accent = Color(0xFFAA0000);

    final colorScheme = ColorScheme(
      brightness: Brightness.dark,
      primary: primary,
      onPrimary: bg,
      secondary: secondary,
      onSecondary: bg,
      tertiary: accent,
      onTertiary: bg,
      error: primary,
      onError: bg,
      surface: surface,
      onSurface: primary,
      onSurfaceVariant: secondary,
      outline: secondary,
      outlineVariant: const Color(0xFF330000),
      inverseSurface: primary,
      onInverseSurface: bg,
      inversePrimary: secondary,
      surfaceContainerHighest: const Color(0xFF1A0000),
      surfaceContainerHigh: const Color(0xFF140000),
      surfaceContainer: const Color(0xFF0F0000),
      surfaceContainerLow: const Color(0xFF0A0000),
      surfaceContainerLowest: bg,
      primaryContainer: const Color(0xFF330000),
      onPrimaryContainer: primary,
      secondaryContainer: const Color(0xFF220000),
      onSecondaryContainer: secondary,
    );

    return ThemeData(
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: bg,
      useMaterial3: true,
      appBarTheme: AppBarTheme(
        centerTitle: true,
        elevation: 0,
        backgroundColor: bg,
        foregroundColor: primary,
        iconTheme: const IconThemeData(color: primary),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: secondary, width: 0.5),
        ),
      ),
      iconTheme: const IconThemeData(color: primary),
      dividerColor: secondary,
      splashColor: accent.withValues(alpha: 0.2),
      highlightColor: accent.withValues(alpha: 0.1),
      tabBarTheme: const TabBarThemeData(indicatorColor: primary),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: bg,
        indicatorColor: accent.withValues(alpha: 0.3),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: primary);
          }
          return const IconThemeData(color: secondary);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(color: primary, fontSize: 12);
          }
          return const TextStyle(color: secondary, fontSize: 12);
        }),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: primary,
        inactiveTrackColor: secondary.withValues(alpha: 0.3),
        thumbColor: primary,
        overlayColor: primary.withValues(alpha: 0.2),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected) ? primary : secondary;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected)
              ? accent.withValues(alpha: 0.5)
              : const Color(0xFF1A0000);
        }),
      ),
      textTheme: const TextTheme(
        bodyLarge: TextStyle(color: primary),
        bodyMedium: TextStyle(color: primary),
        bodySmall: TextStyle(color: secondary),
        titleLarge: TextStyle(color: primary),
        titleMedium: TextStyle(color: primary),
        titleSmall: TextStyle(color: primary),
        labelLarge: TextStyle(color: primary),
        labelMedium: TextStyle(color: secondary),
        labelSmall: TextStyle(color: secondary),
        headlineLarge: TextStyle(color: primary),
        headlineMedium: TextStyle(color: primary),
        headlineSmall: TextStyle(color: primary),
        displayLarge: TextStyle(color: primary),
        displayMedium: TextStyle(color: primary),
        displaySmall: TextStyle(color: primary),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStateProperty.all(secondary),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: primary,
        linearTrackColor: secondary.withValues(alpha: 0.3),
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: primary,
        textColor: primary,
      ),
      expansionTileTheme: const ExpansionTileThemeData(
        iconColor: primary,
        collapsedIconColor: secondary,
        textColor: primary,
        collapsedTextColor: secondary,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        labelStyle: const TextStyle(color: primary),
        side: const BorderSide(color: secondary, width: 0.5),
      ),
    );
  }
}
