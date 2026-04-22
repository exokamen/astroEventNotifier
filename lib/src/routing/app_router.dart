import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/alerts/application/alerts_provider.dart';
import '../features/alerts/domain/transient_alert.dart';
import '../features/alerts/presentation/alert_detail_screen.dart';
import '../features/alerts/presentation/alerts_screen.dart';
import '../features/events/domain/astro_event.dart';
import '../features/events/presentation/event_detail_screen.dart';
import '../features/events/presentation/events_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/time/presentation/time_screen.dart';

final _shellNavigatorKeys = [
  GlobalKey<NavigatorState>(debugLabel: 'events'),
  GlobalKey<NavigatorState>(debugLabel: 'alerts'),
  GlobalKey<NavigatorState>(debugLabel: 'time'),
  GlobalKey<NavigatorState>(debugLabel: 'settings'),
];

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    routes: [
      // Event detail — top-level route so it works with push from any tab.
      GoRoute(
        path: '/event-detail',
        name: 'event-detail',
        builder: (context, state) {
          final event = state.extra! as AstroEvent;
          return EventDetailScreen(event: event);
        },
      ),
      // Alert detail — same pattern as event detail.
      GoRoute(
        path: '/alert-detail',
        name: 'alert-detail',
        builder: (context, state) {
          final alert = state.extra! as TransientAlert;
          return AlertDetailScreen(alert: alert);
        },
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            navigatorKey: _shellNavigatorKeys[0],
            routes: [
              GoRoute(
                path: '/',
                name: 'events',
                builder: (context, state) => const EventsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: _shellNavigatorKeys[1],
            routes: [
              GoRoute(
                path: '/alerts',
                name: 'alerts',
                builder: (context, state) => const AlertsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: _shellNavigatorKeys[2],
            routes: [
              GoRoute(
                path: '/time',
                name: 'time',
                builder: (context, state) => const TimeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: _shellNavigatorKeys[3],
            routes: [
              GoRoute(
                path: '/settings',
                name: 'settings',
                builder: (context, state) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

/// Shell widget providing bottom navigation across top-level routes.
class AppShell extends ConsumerWidget {
  final StatefulNavigationShell navigationShell;

  const AppShell({super.key, required this.navigationShell});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unreadCount = ref.watch(unreadAlertCountProvider);

    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: (index) {
          navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          );
        },
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.event),
            selectedIcon: Icon(Icons.event_available),
            label: 'Events',
          ),
          NavigationDestination(
            icon: unreadCount > 0
                ? Badge(
                    label: Text('$unreadCount'),
                    child: const Icon(Icons.notifications_outlined),
                  )
                : const Icon(Icons.notifications_outlined),
            selectedIcon: unreadCount > 0
                ? Badge(
                    label: Text('$unreadCount'),
                    child: const Icon(Icons.notifications_active),
                  )
                : const Icon(Icons.notifications_active),
            label: 'Alerts',
          ),
          const NavigationDestination(
            icon: Icon(Icons.schedule_outlined),
            selectedIcon: Icon(Icons.schedule),
            label: 'Time',
          ),
          const NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
