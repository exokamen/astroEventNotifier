import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../alerts/domain/alert_type.dart';
import '../application/settings_provider.dart';
import '../domain/user_settings.dart';
import '../../catalog_update/application/catalog_update_provider.dart';
import '../../exoplanets/data/exoplanet_catalog_provider.dart';
import '../../location/presentation/location_screen.dart';
import '../../references/presentation/references_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          // Location
          ListTile(
            leading: const Icon(Icons.location_on),
            title: const Text('Observation Location'),
            subtitle: const Text('Set your location for event visibility'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const LocationScreen(),
                ),
              );
            },
          ),
          const Divider(),

          // Event categories
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'Event Categories',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          ...EventCategory.values.map((category) {
            final enabled = settings.enabledCategories.contains(category);
            return SwitchListTile(
              title: Text(category.displayName),
              subtitle: Text(category.description),
              value: enabled,
              onChanged: (_) {
                ref.read(settingsProvider.notifier).toggleCategory(category);
              },
            );
          }),

          const Divider(),

          // Time display
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'Time Display',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          SwitchListTile(
            title: const Text('Use UTC'),
            subtitle: Text(
              settings.useUtc
                  ? 'Times shown in UTC'
                  : 'Times shown in local / daylight-saving time',
            ),
            secondary: const Icon(Icons.schedule),
            value: settings.useUtc,
            onChanged: (v) {
              ref.read(settingsProvider.notifier).setUseUtc(v);
            },
          ),

          const Divider(),

          // Notifications
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'Notifications',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          SwitchListTile(
            title: const Text('Enable Notifications'),
            subtitle: Text(
              settings.notificationsEnabled
                  ? 'You will be reminded before events'
                  : 'Notifications are off',
            ),
            secondary: const Icon(Icons.notifications_active),
            value: settings.notificationsEnabled,
            onChanged: (v) {
              ref.read(settingsProvider.notifier).setNotificationsEnabled(v);
            },
          ),
          if (settings.notificationsEnabled)
            ListTile(
              title: const Text('Lead Times'),
              subtitle: Text(
                settings.notificationLeadMinutes
                    .map(_leadLabel)
                    .join(', '),
              ),
              leading: const SizedBox(width: 24),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _showLeadTimePicker(context, ref, settings),
            ),
          if (settings.notificationsEnabled)
            ListTile(
              title: const Text('Background Refresh'),
              subtitle: Text(
                settings.backgroundRefreshHours > 0
                    ? 'Every ${_refreshLabel(settings.backgroundRefreshHours)}'
                    : 'Disabled — notifications only update when app is open',
              ),
              leading: const SizedBox(width: 24),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _showRefreshIntervalPicker(context, ref, settings),
            ),

          const Divider(),

          // Observation thresholds
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'Observation Thresholds',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          ListTile(
            title: const Text('Minimum Altitude'),
            subtitle: Text('${settings.minimumAltitude.toStringAsFixed(0)}°'),
            trailing: SizedBox(
              width: 200,
              child: Slider(
                value: settings.minimumAltitude,
                min: 0,
                max: 45,
                divisions: 9,
                label: '${settings.minimumAltitude.toStringAsFixed(0)}°',
                onChanged: (v) {
                  ref
                      .read(settingsProvider.notifier)
                      .setMinimumAltitude(v);
                },
              ),
            ),
          ),
          ListTile(
            title: const Text('Limiting Magnitude'),
            subtitle:
                Text(settings.limitingMagnitude.toStringAsFixed(1)),
            trailing: SizedBox(
              width: 200,
              child: Slider(
                value: settings.limitingMagnitude,
                min: 2.0,
                max: 12.0,
                divisions: 20,
                label: settings.limitingMagnitude.toStringAsFixed(1),
                onChanged: (v) {
                  ref
                      .read(settingsProvider.notifier)
                      .setLimitingMagnitude(v);
                },
              ),
            ),
          ),
          ListTile(
            title: const Text('Exoplanet Host Star Max Mag'),
            subtitle: Text(
              settings.exoplanetMaxMagnitude.toStringAsFixed(1),
            ),
            trailing: SizedBox(
              width: 200,
              child: Slider(
                value: settings.exoplanetMaxMagnitude,
                min: 4.0,
                max: 15.0,
                divisions: 22,
                label:
                    settings.exoplanetMaxMagnitude.toStringAsFixed(1),
                onChanged: (v) {
                  ref
                      .read(settingsProvider.notifier)
                      .setExoplanetMaxMagnitude(v);
                },
              ),
            ),
          ),
          _ExoplanetCatalogInfo(),

          const Divider(),

          // Data & Updates
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'Data & Updates',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          SwitchListTile(
            title: const Text('Allow Mobile Data'),
            subtitle: Text(
              settings.allowMobileData
                  ? 'Catalog updates use any connection'
                  : 'Catalog updates use WiFi only',
            ),
            secondary: const Icon(Icons.cell_tower),
            value: settings.allowMobileData,
            onChanged: (v) {
              ref.read(settingsProvider.notifier).setAllowMobileData(v);
            },
          ),
          _CatalogFreshnessWidget(),

          const Divider(),

          // Transient Alerts
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'Transient Alerts',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Choose which transient event types to receive as push notifications. '
              'Requires Firebase setup (google-services.json).',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: 8),
          // All-on / All-off buttons
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                TextButton(
                  onPressed: () {
                    ref.read(settingsProvider.notifier).enableAllAlertTypes();
                  },
                  child: const Text('Enable All'),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () {
                    ref.read(settingsProvider.notifier).disableAllAlertTypes();
                  },
                  child: const Text('Disable All'),
                ),
              ],
            ),
          ),
          ...AlertType.values.map((type) {
            final enabled = settings.enabledAlertTypes.contains(type);
            return SwitchListTile(
              title: Text(type.displayName),
              value: enabled,
              onChanged: (_) {
                ref.read(settingsProvider.notifier).toggleAlertType(type);
              },
            );
          }),
          const SizedBox(height: 8),
          ListTile(
            title: const Text('Alert Magnitude Threshold'),
            subtitle: Text(
              settings.alertMagnitudeThreshold != null
                  ? 'Show only alerts brighter than mag ${settings.alertMagnitudeThreshold!.toStringAsFixed(1)}'
                  : 'No magnitude filter (show all)',
            ),
            trailing: SizedBox(
              width: 200,
              child: Row(
                children: [
                  Expanded(
                    child: Slider(
                      value: settings.alertMagnitudeThreshold ?? 20.0,
                      min: 5.0,
                      max: 20.0,
                      divisions: 30,
                      label: settings.alertMagnitudeThreshold != null
                          ? settings.alertMagnitudeThreshold!.toStringAsFixed(1)
                          : 'Off',
                      onChanged: (v) {
                        ref
                            .read(settingsProvider.notifier)
                            .setAlertMagnitudeThreshold(
                                v >= 20.0 ? null : v);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),

          const Divider(),

          // About
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'About',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('StarGAZER'),
            subtitle: Text('v0.1.0 • Open source under MIT license'),
          ),
          ListTile(
            leading: const Icon(Icons.library_books_outlined),
            title: const Text('Data Sources & References'),
            subtitle: const Text('Papers, catalogues, and software used'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const ReferencesScreen(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Catalog freshness widget
// ---------------------------------------------------------------------------

class _CatalogFreshnessWidget extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final freshnessAsync = ref.watch(catalogFreshnessProvider);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        freshnessAsync.when(
          data: (freshness) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const SizedBox(width: 24),
                  title: const Text('Last Updated'),
                  subtitle: Text(freshness.summary),
                  trailing: const Icon(Icons.info_outline, size: 18),
                  onTap: () => _showFreshnessDetails(
                    context, freshness.details,
                  ),
                ),
              ],
            );
          },
          loading: () => const ListTile(
            leading: SizedBox(width: 24),
            title: Text('Last Updated'),
            subtitle: Text('Checking…'),
          ),
          error: (_, _) => const ListTile(
            leading: SizedBox(width: 24),
            title: Text('Last Updated'),
            subtitle: Text('Unable to read'),
          ),
        ),
        ListTile(
          leading: const SizedBox(width: 24),
          title: const Text('Update Now'),
          trailing: const Icon(Icons.sync),
          onTap: () => _updateNow(context, ref),
        ),
      ],
    );
  }

  void _showFreshnessDetails(
    BuildContext context,
    List details,
  ) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Catalog Details',
              style: Theme.of(ctx).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            ...details.map(
              (d) => ListTile(
                dense: true,
                title: Text(d.name),
                trailing: Text(d.statusText),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _updateNow(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Updating catalogs…'),
        duration: Duration(seconds: 1),
      ),
    );

    final service = ref.read(catalogUpdateServiceProvider);
    final settings = ref.read(settingsProvider);
    final result = await service.updateAll(
      allowMobileData: settings.allowMobileData,
      exoplanetMaxMag: settings.exoplanetMaxMagnitude,
      forceRefresh: true,
    );

    ref.invalidate(catalogFreshnessProvider);
    ref.invalidate(exoplanetCatalogProvider);

    messenger.showSnackBar(
      SnackBar(
        content: Text(result.message),
        duration: const Duration(seconds: 3),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

/// Human-readable label for a notification lead time in minutes.
String _leadLabel(int minutes) {
  if (minutes >= 60) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (m == 0) return '$h hr';
    return '${h}h ${m}m';
  }
  return '$minutes min';
}

/// Available lead time options (minutes) shown in the picker.
const _availableLeadMinutes = [5, 10, 15, 30, 60, 120, 360, 1440];

/// Shows a bottom-sheet chip selector for notification lead times.
void _showLeadTimePicker(
  BuildContext context,
  WidgetRef ref,
  UserSettings settings,
) {
  showModalBottomSheet<void>(
    context: context,
    builder: (ctx) {
      // Initialise outside StatefulBuilder so it survives rebuilds.
      final selected = Set<int>.from(settings.notificationLeadMinutes);

      return StatefulBuilder(
        builder: (ctx, setLocalState) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Remind me before event',
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: _availableLeadMinutes.map((m) {
                    final isSelected = selected.contains(m);
                    return FilterChip(
                      label: Text(_leadLabel(m)),
                      selected: isSelected,
                      onSelected: (on) {
                        setLocalState(() {
                          if (on) {
                            selected.add(m);
                          } else if (selected.length > 1) {
                            // Keep at least one lead time.
                            selected.remove(m);
                          }
                        });
                        final sorted = selected.toList()..sort();
                        ref
                            .read(settingsProvider.notifier)
                            .setNotificationLeadMinutes(sorted);
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
              ],
            ),
          );
        },
      );
    },
  );
}

// ---------------------------------------------------------------------------
// Background refresh helpers
// ---------------------------------------------------------------------------

/// Human-readable label for a background-refresh interval in hours.
String _refreshLabel(int hours) {
  if (hours >= 24) {
    final d = hours ~/ 24;
    return d == 1 ? '24 hours' : '$d days';
  }
  return '$hours ${hours == 1 ? 'hour' : 'hours'}';
}

/// Available background-refresh intervals (hours). 0 = disabled.
const _availableRefreshHours = [0, 1, 3, 6, 12, 24];

/// Shows a bottom-sheet selector for background refresh interval.
void _showRefreshIntervalPicker(
  BuildContext context,
  WidgetRef ref,
  UserSettings settings,
) {
  showModalBottomSheet<void>(
    context: context,
    builder: (ctx) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Background Refresh Interval',
              style: Theme.of(ctx).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'How often to reschedule notifications in the background',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            RadioGroup<int>(
              groupValue: settings.backgroundRefreshHours,
              onChanged: (value) {
                if (value == null) return;
                ref
                    .read(settingsProvider.notifier)
                    .setBackgroundRefreshHours(value);
                Navigator.of(ctx).pop();
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: _availableRefreshHours.map((h) {
                  final label = h == 0 ? 'Disabled' : _refreshLabel(h);
                  return RadioListTile<int>(
                    title: Text(label),
                    value: h,
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
}

// ---------------------------------------------------------------------------
// Exoplanet catalog info & update widget
// ---------------------------------------------------------------------------

class _ExoplanetCatalogInfo extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final freshness = ref.watch(catalogFreshnessProvider);
    final settings = ref.watch(settingsProvider);

    return freshness.when(
      data: (f) {
        final String subtitle;
        if (f.exoplanetsUpdatedAt != null) {
          final ago = DateTime.now()
              .toUtc()
              .difference(f.exoplanetsUpdatedAt!)
              .inDays;
          final agoLabel = ago == 0
              ? 'today'
              : ago == 1
                  ? '1 day ago'
                  : '$ago days ago';
          subtitle =
              '${f.exoplanetCount ?? '?'} planets (mag < ${f.exoplanetMagLimit?.toStringAsFixed(1) ?? '?'}) · Updated $agoLabel';
        } else {
          subtitle = 'Using bundled catalog · Tap to update from NASA Archive';
        }

        final needsUpdate = f.exoplanetMagLimit == null ||
            f.exoplanetMagLimit! < settings.exoplanetMaxMagnitude;

        return ListTile(
          dense: true,
          leading: const SizedBox(width: 24),
          title: const Text('Exoplanet Catalog'),
          subtitle: Text(subtitle),
          trailing: needsUpdate
              ? TextButton.icon(
                  icon: const Icon(Icons.sync, size: 16),
                  label: const Text('Update'),
                  onPressed: () => _updateExoplanets(context, ref),
                )
              : const Icon(Icons.check_circle_outline,
                  size: 18, color: Colors.green),
          onTap: needsUpdate ? () => _updateExoplanets(context, ref) : null,
        );
      },
      loading: () => const ListTile(
        dense: true,
        leading: SizedBox(width: 24),
        title: Text('Exoplanet Catalog'),
        subtitle: Text('Checking…'),
      ),
      error: (_, _) => const ListTile(
        dense: true,
        leading: SizedBox(width: 24),
        title: Text('Exoplanet Catalog'),
        subtitle: Text('Unable to read'),
      ),
    );
  }

  Future<void> _updateExoplanets(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final settings = ref.read(settingsProvider);

    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Fetching exoplanets (mag < ${settings.exoplanetMaxMagnitude.toStringAsFixed(1)}) from NASA Exoplanet Archive…',
        ),
        duration: const Duration(seconds: 2),
      ),
    );

    try {
      final service = ref.read(exoplanetCatalogServiceProvider);
      final planets = await service.fetchCatalog(
        maxMag: settings.exoplanetMaxMagnitude,
        forceRefresh: true,
      );

      ref.invalidate(catalogFreshnessProvider);
      ref.invalidate(exoplanetCatalogProvider);

      messenger.showSnackBar(
        SnackBar(
          content: Text('Exoplanet catalog updated: ${planets.length} planets'),
          duration: const Duration(seconds: 3),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Update failed: $e'),
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }
}
