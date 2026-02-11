import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../settings/domain/user_settings.dart';
import '../application/events_provider.dart';
import '../domain/astro_event.dart';
import '../../location/application/location_provider.dart';

class EventsScreen extends ConsumerWidget {
  const EventsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final eventsAsync = ref.watch(upcomingEventsProvider);
    final locationAsync = ref.watch(locationProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Upcoming Events'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              ref.read(upcomingEventsProvider.notifier).refresh();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Location status banner
          locationAsync.when(
            data: (loc) => _LocationBanner(
              text: loc.name ?? '${loc.latitude.toStringAsFixed(2)}°, ${loc.longitude.toStringAsFixed(2)}°',
            ),
            loading: () => const _LocationBanner(
              text: 'No location set — tap Settings to configure',
              isWarning: true,
            ),
            error: (e, _) => _LocationBanner(
              text: 'Location error: $e',
              isWarning: true,
            ),
          ),

          // Events list
          Expanded(
            child: eventsAsync.when(
              data: (events) {
                if (events.isEmpty) {
                  return const _EmptyState();
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(8),
                  itemCount: events.length,
                  itemBuilder: (context, index) =>
                      _EventCard(event: events[index]),
                );
              },
              loading: () => const Center(
                child: CircularProgressIndicator(),
              ),
              error: (e, _) => Center(
                child: Text('Error loading events: $e'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LocationBanner extends StatelessWidget {
  final String text;
  final bool isWarning;

  const _LocationBanner({required this.text, this.isWarning = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: isWarning
          ? Theme.of(context).colorScheme.errorContainer
          : Theme.of(context).colorScheme.primaryContainer,
      child: Row(
        children: [
          Icon(
            isWarning ? Icons.warning_amber : Icons.location_on,
            size: 16,
            color: isWarning
                ? Theme.of(context).colorScheme.onErrorContainer
                : Theme.of(context).colorScheme.onPrimaryContainer,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: isWarning
                    ? Theme.of(context).colorScheme.onErrorContainer
                    : Theme.of(context).colorScheme.onPrimaryContainer,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.auto_awesome,
              size: 64,
              color: Theme.of(context).colorScheme.primary.withAlpha(128),
            ),
            const SizedBox(height: 16),
            Text(
              'No upcoming events yet',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Set your location in Settings to see\n'
              'upcoming astronomical events for your area.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withAlpha(179),
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EventCard extends StatelessWidget {
  final AstroEvent event;

  const _EventCard({required this.event});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        leading: _categoryIcon(event.category),
        title: Text(event.title),
        subtitle: Text(event.description),
        trailing: Text(
          _formatDateTime(event.dateTimeUtc.toLocal()),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    );
  }

  Widget _categoryIcon(dynamic category) {
    final IconData icon;
    switch (category) {
      case EventCategory.lunarPhases:
        icon = Icons.nightlight_round;
      case EventCategory.meteorShowers:
        icon = Icons.grain;
      case EventCategory.planetRiseSet:
        icon = Icons.public;
      case EventCategory.issPasses:
        icon = Icons.satellite_alt;
      case EventCategory.eclipses:
        icon = Icons.lens_blur;
      default:
        icon = Icons.star;
    }
    return CircleAvatar(child: Icon(icon, size: 18));
  }

  String _formatDateTime(DateTime dt) {
    final now = DateTime.now();
    final diff = dt.difference(now);
    final time = '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

    if (diff.inDays > 7) {
      const months = ['', 'Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
      return '${months[dt.month]} ${dt.day}\n$time';
    }
    if (diff.inDays > 1) return 'in ${diff.inDays}d\n$time';
    if (diff.inDays == 1) return 'Tomorrow\n$time';
    if (diff.inHours > 1) return 'in ${diff.inHours}h';
    if (diff.inMinutes > 1) return 'in ${diff.inMinutes}m';
    return 'now';
  }
}
