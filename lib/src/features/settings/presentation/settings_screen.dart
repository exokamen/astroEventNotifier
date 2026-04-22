import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../alerts/domain/alert_type.dart';
import '../application/settings_provider.dart';
import '../domain/user_settings.dart';
import '../../catalog_update/application/catalog_update_provider.dart';
import '../../exoplanets/data/exoplanet_catalog_provider.dart';
import '../../location/application/location_provider.dart';
import '../../location/domain/geo_location.dart';
import '../../references/presentation/references_screen.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _locationTileController = ExpansibleController();
  final _locationTileKey = GlobalKey();
  final _dataUpdatesTileController = ExpansibleController();
  final _dataUpdatesTileKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final shouldExpandLocation = ref.watch(expandLocationProvider);
    final shouldExpandDataUpdates = ref.watch(expandDataUpdatesProvider);

    if (shouldExpandLocation) {
      // Reset flag first (via microtask to avoid modifying provider during build).
      Future.microtask(() => ref.read(expandLocationProvider.notifier).reset());
      // Expand after two frames so the tab switch has fully settled.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _locationTileController.expand();
          final ctx = _locationTileKey.currentContext;
          if (ctx != null) {
            Scrollable.ensureVisible(ctx,
                duration: const Duration(milliseconds: 300));
          }
        });
      });
    }

    if (shouldExpandDataUpdates) {
      Future.microtask(
          () => ref.read(expandDataUpdatesProvider.notifier).reset());
      WidgetsBinding.instance.addPostFrameCallback((_) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _dataUpdatesTileController.expand();
          final ctx = _dataUpdatesTileKey.currentContext;
          if (ctx != null) {
            Scrollable.ensureVisible(ctx,
                duration: const Duration(milliseconds: 300));
          }
        });
      });
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          // ── Observation Location ───────────────────────────────
          ExpansionTile(
            key: _locationTileKey,
            controller: _locationTileController,
            leading: const Icon(Icons.location_on),
            title: const Text('Observation Location'),
            children: const [_LocationForm()],
          ),

          // ── Notifications ──────────────────────────────────────
          ExpansionTile(
            leading: const Icon(Icons.notifications_active),
            title: const Text('Notifications'),
            children: [
              SwitchListTile(
                title: const Text('Enable Notifications'),
                subtitle: Text(
                  settings.notificationsEnabled
                      ? 'You will be reminded before events'
                      : 'Notifications are off',
                ),
                value: settings.notificationsEnabled,
                onChanged: (v) {
                  ref
                      .read(settingsProvider.notifier)
                      .setNotificationsEnabled(v);
                },
              ),
              if (settings.notificationsEnabled) ...[
                ListTile(
                  title: const Text('Lead Times'),
                  subtitle: Text(
                    settings.notificationLeadMinutes
                        .map(_leadLabel)
                        .join(', '),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      _showLeadTimePicker(context, ref, settings),
                ),
                ListTile(
                  title: const Text('Background Refresh'),
                  subtitle: Text(
                    settings.backgroundRefreshHours > 0
                        ? 'Every ${_refreshLabel(settings.backgroundRefreshHours)}'
                        : 'Disabled — notifications only update when app is open',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _showRefreshIntervalPicker(
                      context, ref, settings),
                ),
              ],
            ],
          ),

          // ── Regular Event Subscriptions ────────────────────────
          ExpansionTile(
            leading: const Icon(Icons.category),
            title: const Text('Regular Event Subscriptions'),
            children: [
              ...EventCategory.values.map((category) {
                final enabled =
                    settings.enabledCategories.contains(category);
                return SwitchListTile(
                  title: Text(category.displayName),
                  subtitle: Text(category.description),
                  value: enabled,
                  onChanged: (_) {
                    ref
                        .read(settingsProvider.notifier)
                        .toggleCategory(category);
                  },
                );
              }),
            ],
          ),

          // ── Transient Event Subscriptions ──────────────────────
          ExpansionTile(
            leading: const Icon(Icons.campaign),
            title: const Text('Transient Event Subscriptions'),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Choose which transient event types to receive as '
                  'push notifications. '
                  'Requires Firebase setup (google-services.json).',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    TextButton(
                      onPressed: () {
                        ref
                            .read(settingsProvider.notifier)
                            .enableAllAlertTypes();
                      },
                      child: const Text('Enable All'),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () {
                        ref
                            .read(settingsProvider.notifier)
                            .disableAllAlertTypes();
                      },
                      child: const Text('Disable All'),
                    ),
                  ],
                ),
              ),
              ...AlertType.values.map((type) {
                final enabled =
                    settings.enabledAlertTypes.contains(type);
                return SwitchListTile(
                  title: Text(type.displayName),
                  value: enabled,
                  onChanged: (_) {
                    ref
                        .read(settingsProvider.notifier)
                        .toggleAlertType(type);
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
                  child: Slider(
                    value:
                        settings.alertMagnitudeThreshold ?? 20.0,
                    min: 5.0,
                    max: 20.0,
                    divisions: 30,
                    label: settings.alertMagnitudeThreshold != null
                        ? settings.alertMagnitudeThreshold!
                            .toStringAsFixed(1)
                        : 'Off',
                    onChanged: (v) {
                      ref
                          .read(settingsProvider.notifier)
                          .setAlertMagnitudeThreshold(
                              v >= 20.0 ? null : v);
                    },
                  ),
                ),
              ),
            ],
          ),

          // ── Observation Thresholds ─────────────────────────────
          ExpansionTile(
            leading: const Icon(Icons.tune),
            title: const Text('Observation Thresholds'),
            children: [
              ListTile(
                title: const Text('Minimum Altitude'),
                subtitle: Text(
                    '${settings.minimumAltitude.toStringAsFixed(0)}°'),
                trailing: SizedBox(
                  width: 200,
                  child: Slider(
                    value: settings.minimumAltitude,
                    min: 0,
                    max: 45,
                    divisions: 9,
                    label:
                        '${settings.minimumAltitude.toStringAsFixed(0)}°',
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
                subtitle: Text(
                    settings.limitingMagnitude.toStringAsFixed(1)),
                trailing: SizedBox(
                  width: 200,
                  child: Slider(
                    value: settings.limitingMagnitude,
                    min: 2.0,
                    max: 12.0,
                    divisions: 20,
                    label:
                        settings.limitingMagnitude.toStringAsFixed(1),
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
                    label: settings.exoplanetMaxMagnitude
                        .toStringAsFixed(1),
                    onChanged: (v) {
                      ref
                          .read(settingsProvider.notifier)
                          .setExoplanetMaxMagnitude(v);
                    },
                  ),
                ),
              ),
              _ExoplanetCatalogInfo(),
            ],
          ),

          // ── Data & Updates ─────────────────────────────────────
          ExpansionTile(
            key: _dataUpdatesTileKey,
            controller: _dataUpdatesTileController,
            leading: const Icon(Icons.cloud_sync),
            title: const Text('Data & Updates'),
            children: [
              SwitchListTile(
                title: const Text('Allow Mobile Data'),
                subtitle: Text(
                  settings.allowMobileData
                      ? 'Catalog updates use any connection'
                      : 'Catalog updates use WiFi only',
                ),
                value: settings.allowMobileData,
                onChanged: (v) {
                  ref
                      .read(settingsProvider.notifier)
                      .setAllowMobileData(v);
                },
              ),
              _CatalogFreshnessWidget(),
            ],
          ),

          // ── Theme ──────────────────────────────────────────────
          ExpansionTile(
            leading: const Icon(Icons.palette),
            title: const Text('Theme'),
            children: [
              RadioGroup<AppThemeMode>(
                groupValue: settings.themeMode,
                onChanged: (v) {
                  if (v != null) {
                    ref.read(settingsProvider.notifier).setThemeMode(v);
                  }
                },
                child: Column(
                  children: AppThemeMode.values.map((mode) {
                    return RadioListTile<AppThemeMode>(
                      title: Text(mode.displayName),
                      subtitle: Text(mode.description),
                      value: mode,
                    );
                  }).toList(),
                ),
              ),
            ],
          ),

          // ── Time Display ───────────────────────────────────────
          ExpansionTile(
            leading: const Icon(Icons.schedule),
            title: const Text('Time Display'),
            children: [
              SwitchListTile(
                title: const Text('Use UTC'),
                subtitle: Text(
                  settings.useUtc
                      ? 'Times shown in UTC'
                      : 'Times shown in local / daylight-saving time',
                ),
                value: settings.useUtc,
                onChanged: (v) {
                  ref.read(settingsProvider.notifier).setUseUtc(v);
                },
              ),
            ],
          ),

          // ── About ──────────────────────────────────────────────
          ExpansionTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('About'),
            children: [
              const ListTile(
                title: Text('StarGAZER'),
                subtitle:
                    Text('v0.1.0 • Open source under MIT license'),
              ),
              ListTile(
                leading: const Icon(Icons.library_books_outlined),
                title: const Text('Data Sources & References'),
                subtitle: const Text(
                    'Papers, catalogues, and software used'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ReferencesScreen(),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Inline location form
// ---------------------------------------------------------------------------

/// Well-known observatory presets.
const _observatoryPresets = <({String name, double lat, double lon, double alt})>[
  (name: 'Paranal Observatory', lat: -24.6275, lon: -70.4044, alt: 2635),
  (name: 'ESO ELT (Cerro Armazones)', lat: -24.5893, lon: -70.1916, alt: 3046),
  (name: 'Vera C. Rubin Observatory', lat: -30.2446, lon: -70.7494, alt: 2663),
  (name: 'Gemini South (Cerro Pachón)', lat: -30.2407, lon: -70.7367, alt: 2722),
  (name: 'Cerro Tololo (CTIO)', lat: -30.1691, lon: -70.8065, alt: 2207),
  (name: 'La Silla Observatory', lat: -29.2563, lon: -70.7300, alt: 2347),
  (name: 'Las Campanas Observatory', lat: -29.0146, lon: -70.6926, alt: 2516),
  (name: 'Mauna Kea Observatories', lat: 19.8207, lon: -155.4681, alt: 4205),
  (name: 'TMT (Mauna Kea)', lat: 19.8283, lon: -155.4722, alt: 4050),
  (name: 'Haleakalā Observatory', lat: 20.7075, lon: -156.2561, alt: 3052),
  (name: 'Palomar Observatory', lat: 33.3564, lon: -116.8650, alt: 1712),
  (name: 'Kitt Peak (KPNO)', lat: 31.9583, lon: -111.5967, alt: 2096),
  (name: 'Lowell Observatory', lat: 35.2029, lon: -111.6646, alt: 2210),
  (name: 'McDonald Observatory', lat: 30.6717, lon: -104.0217, alt: 2070),
  (name: 'Mount Wilson Observatory', lat: 34.2236, lon: -118.0575, alt: 1742),
  (name: 'Lick Observatory', lat: 37.3414, lon: -121.6429, alt: 1283),
  (name: 'Apache Point Observatory', lat: 32.7803, lon: -105.8200, alt: 2788),
  (name: 'Arecibo Observatory', lat: 18.3464, lon: -66.7528, alt: 497),
  (name: 'Olin Observatory (Connecticut College)', lat: 41.3792, lon: -72.1060, alt: 25),
  (name: 'Royal Observatory Greenwich', lat: 51.4769, lon: -0.0005, alt: 47),
  (name: 'Leiden Observatory', lat: 52.1547, lon: 4.4833, alt: 5),
  (name: 'Nice Observatory', lat: 43.7272, lon: 7.2994, alt: 372),
  (name: 'IPAG Grenoble', lat: 45.1919, lon: 5.7636, alt: 220),
  (name: 'Rozhen Observatory', lat: 41.6931, lon: 24.7378, alt: 1759),
  (name: 'Roque de los Muchachos', lat: 28.7606, lon: -17.8919, alt: 2396),
  (name: 'Calar Alto Observatory', lat: 37.2236, lon: -2.5461, alt: 2168),
  (name: 'Pic du Midi Observatory', lat: 42.9364, lon: 0.1425, alt: 2877),
  (name: 'South African Astronomical Obs.', lat: -33.9347, lon: 18.4776, alt: 18),
  (name: 'Siding Spring Observatory', lat: -31.2733, lon: 149.0617, alt: 1165),
  (name: 'Subaru Telescope (Mauna Kea)', lat: 19.8256, lon: -155.4761, alt: 4163),
];

class _LocationForm extends ConsumerStatefulWidget {
  const _LocationForm();

  @override
  ConsumerState<_LocationForm> createState() => _LocationFormState();
}

class _LocationFormState extends ConsumerState<_LocationForm> {
  final _latController = TextEditingController();
  final _lonController = TextEditingController();
  final _altController = TextEditingController(text: '0');
  final _nameController = TextEditingController();
  bool _populated = false;

  @override
  void dispose() {
    _latController.dispose();
    _lonController.dispose();
    _altController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final locationState = ref.watch(locationProvider);

    // Populate fields from provider (once, or after GPS fetch).
    locationState.whenOrNull(data: (loc) {
      if (!_populated) {
        _latController.text = loc.latitude.toStringAsFixed(6);
        _lonController.text = loc.longitude.toStringAsFixed(6);
        _altController.text = loc.altitude.toStringAsFixed(0);
        if (loc.name != null) _nameController.text = loc.name!;
        _populated = true;
      }
    });

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Current location display
          locationState.when(
            data: (loc) => Text(
              '${loc.name != null ? '${loc.name} · ' : ''}'
              '${loc.latitude.toStringAsFixed(4)}° N, '
              '${loc.longitude.toStringAsFixed(4)}° E, '
              '${loc.altitude.toStringAsFixed(0)} m',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            loading: () => const Text('No location set'),
            error: (e, _) => Text(
              'Error: $e',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
          const SizedBox(height: 12),

          // GPS button
          FilledButton.icon(
            onPressed: () {
              _populated = false;
              ref.read(locationProvider.notifier).fetchCurrentPosition();
            },
            icon: const Icon(Icons.my_location),
            label: const Text('Use GPS Location'),
          ),

          const SizedBox(height: 12),

          // Observatory presets dropdown
          DropdownButtonFormField<int>(
            decoration: const InputDecoration(
              labelText: 'Or pick an observatory',
              border: OutlineInputBorder(),
            ),
            isExpanded: true,
            initialValue: null,
            items: [
              for (var i = 0; i < _observatoryPresets.length; i++)
                DropdownMenuItem(
                  value: i,
                  child: Text(
                    _observatoryPresets[i].name,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (idx) {
              if (idx == null) return;
              final p = _observatoryPresets[idx];
              _latController.text = p.lat.toStringAsFixed(6);
              _lonController.text = p.lon.toStringAsFixed(6);
              _altController.text = p.alt.toStringAsFixed(0);
              _nameController.text = p.name;
              _submitManualLocation();
            },
          ),

          const SizedBox(height: 12),
          Text('Or enter manually:',
              style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),

          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _latController,
                  decoration: const InputDecoration(
                    labelText: 'Latitude',
                    hintText: '42.6977',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                      decimal: true, signed: true),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _lonController,
                  decoration: const InputDecoration(
                    labelText: 'Longitude',
                    hintText: '23.3219',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                      decimal: true, signed: true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _altController,
                  decoration: const InputDecoration(
                    labelText: 'Altitude (m)',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                      decimal: true),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Name (optional)',
                    hintText: 'e.g., Sofia',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _submitManualLocation,
            icon: const Icon(Icons.check),
            label: const Text('Set Location'),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  void _submitManualLocation() {
    final lat = double.tryParse(_latController.text);
    final lon = double.tryParse(_lonController.text);
    final alt = double.tryParse(_altController.text) ?? 0.0;

    if (lat == null || lon == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter valid coordinates.')),
      );
      return;
    }
    if (lat < -90 || lat > 90 || lon < -180 || lon > 180) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Coordinates out of range.')),
      );
      return;
    }

    final location = GeoLocation(
      latitude: lat,
      longitude: lon,
      altitude: alt,
      name: _nameController.text.isNotEmpty ? _nameController.text : null,
    );
    ref.read(locationProvider.notifier).setManualLocation(location);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Location set to $location')),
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
            title: Text('Last Updated'),
            subtitle: Text('Checking…'),
          ),
          error: (_, _) => const ListTile(
            title: Text('Last Updated'),
            subtitle: Text('Unable to read'),
          ),
        ),
        ListTile(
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
        title: Text('Exoplanet Catalog'),
        subtitle: Text('Checking…'),
      ),
      error: (_, _) => const ListTile(
        dense: true,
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
