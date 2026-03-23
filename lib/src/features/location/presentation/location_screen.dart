import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/location_provider.dart';
import '../domain/geo_location.dart';

/// A screen for viewing and setting the user's observation location.
class LocationScreen extends ConsumerStatefulWidget {
  const LocationScreen({super.key});

  @override
  ConsumerState<LocationScreen> createState() => _LocationScreenState();
}

class _LocationScreenState extends ConsumerState<LocationScreen> {
  final _latController = TextEditingController();
  final _lonController = TextEditingController();
  final _altController = TextEditingController(text: '0');
  final _nameController = TextEditingController();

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

    // If GPS fetch succeeds, update manual fields.
    locationState.whenOrNull(data: (loc) {
      _latController.text = loc.latitude.toStringAsFixed(6);
      _lonController.text = loc.longitude.toStringAsFixed(6);
      _altController.text = loc.altitude.toStringAsFixed(0);
      if (loc.name != null) _nameController.text = loc.name!;
        });

    return Scaffold(
      appBar: AppBar(title: const Text('Observation Location')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Current location display
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: locationState.when(
                  data: (loc) => _LocationDisplay(location: loc),
                  loading: () => const Center(
                    child: Text('No location set'),
                  ),
                  error: (e, _) => Text(
                    'Error: $e',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 24),

            // GPS button
            FilledButton.icon(
              onPressed: () {
                ref.read(locationProvider.notifier).fetchCurrentPosition();
              },
              icon: const Icon(Icons.my_location),
              label: const Text('Use GPS Location'),
            ),

            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 8),
            Text(
              'Or enter manually:',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 12),

            // Manual entry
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
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true, signed: true),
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
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true, signed: true),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _altController,
                    decoration: const InputDecoration(
                      labelText: 'Altitude (m)',
                      border: OutlineInputBorder(),
                    ),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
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
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _submitManualLocation,
              icon: const Icon(Icons.check),
              label: const Text('Set Location'),
            ),
          ],
        ),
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

class _LocationDisplay extends StatelessWidget {
  final GeoLocation location;

  const _LocationDisplay({required this.location});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (location.name != null)
          Text(
            location.name!,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        const SizedBox(height: 4),
        Text(
          '${location.latitude.toStringAsFixed(4)}° N, '
          '${location.longitude.toStringAsFixed(4)}° E',
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        Text(
          'Altitude: ${location.altitude.toStringAsFixed(0)} m',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    );
  }
}
