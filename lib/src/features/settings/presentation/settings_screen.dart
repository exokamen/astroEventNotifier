import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/settings_provider.dart';
import '../domain/user_settings.dart';
import '../../location/presentation/location_screen.dart';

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
            title: Text('AstroApp'),
            subtitle: Text('v0.1.0 • Open source under MIT license'),
          ),
        ],
      ),
    );
  }
}
