import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';

import '../../ephemeris/presentation/moon_phase_icon.dart';
import '../../catalog_update/application/catalog_update_provider.dart';
import '../../settings/application/settings_provider.dart';
import '../../settings/domain/user_settings.dart';
import '../../weather/application/weather_provider.dart';
import '../application/events_provider.dart';
import '../application/favorite_events_provider.dart';
import '../application/selected_date_provider.dart';
import '../domain/astro_event.dart';
import '../../location/application/location_provider.dart';
import '../../custom_targets/presentation/add_custom_target_dialog.dart';

class EventsScreen extends ConsumerStatefulWidget {
  const EventsScreen({super.key});

  @override
  ConsumerState<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends ConsumerState<EventsScreen>
    with WidgetsBindingObserver {
  static const _months = [
    '', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(selectedDateProvider.notifier).tick();
    }
  }

  @override
  Widget build(BuildContext context) {
    final eventsAsync = ref.watch(upcomingEventsProvider);
    final locationAsync = ref.watch(locationProvider);
    final useUtc = ref.watch(settingsProvider).useUtc;
    final selectedDate = ref.watch(selectedDateProvider);
    final todayDate = SelectedDateNotifier.today(useUtc);
    final isToday = selectedDate == todayDate;

    return Scaffold(
      appBar: AppBar(
        title: GestureDetector(
          onTap: () => _pickDate(context, selectedDate),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const MoonPhaseIcon(size: 22),
              const SizedBox(width: 8),
              Text(
                isToday
                    ? 'Today'
                    : '${_months[selectedDate.month]} ${selectedDate.day}, ${selectedDate.year}',
              ),
              const SizedBox(width: 4),
              const Icon(Icons.calendar_today, size: 18),
            ],
          ),
        ),
        actions: [
          if (!isToday)
            IconButton(
              icon: const Icon(Icons.today),
              tooltip: 'Back to today',
              onPressed: () {
                ref.read(selectedDateProvider.notifier).goToToday();
              },
            ),
          IconButton(
            icon: const Icon(Icons.chevron_left),
            tooltip: 'Previous day',
            onPressed: () {
              ref.read(selectedDateProvider.notifier).select(
                  selectedDate.subtract(const Duration(days: 1)));
            },
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            tooltip: 'Next day',
            onPressed: () {
              ref.read(selectedDateProvider.notifier).select(
                  selectedDate.add(const Duration(days: 1)));
            },
          ),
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
          GestureDetector(
            onTap: () {
              ref.read(expandLocationProvider.notifier).request();
              context.go('/settings');
            },
            child: locationAsync.when(
              data: (loc) => _LocationBanner(
                text: loc.name ?? '${loc.latitude.toStringAsFixed(2)}°, ${loc.longitude.toStringAsFixed(2)}°',
              ),
              loading: () => const _LocationBanner(
                text: 'No location set — tap to configure',
                isWarning: true,
              ),
              error: (e, _) => _LocationBanner(
                text: 'Location error: $e',
                isWarning: true,
              ),
            ),
          ),

          // Staleness banner (shown when catalog data is old)
          _StaleBanner(),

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
                      _EventCard(event: events[index], useUtc: useUtc),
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
      floatingActionButton: FloatingActionButton(
        mini: true,
        tooltip: 'Add custom target',
        onPressed: () async {
          final added = await showDialog<bool>(
            context: context,
            builder: (_) => const AddCustomTargetDialog(),
          );
          if (added == true) {
            ref.read(upcomingEventsProvider.notifier).refresh();
          }
        },
        child: const Icon(Icons.add),
      ),
    );
  }

  Future<void> _pickDate(
    BuildContext context,
    DateTime current,
  ) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime.utc(2000),
      lastDate: DateTime.utc(2100),
    );
    if (picked != null) {
      ref.read(selectedDateProvider.notifier).select(
          DateTime.utc(picked.year, picked.month, picked.day));
    }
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

class _StaleBanner extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final freshnessAsync = ref.watch(catalogFreshnessProvider);
    return freshnessAsync.when(
      data: (freshness) {
        final days = freshness.oldestStaleDays;
        // Only show the banner when data is genuinely old (> 7 days).
        if (days == null || days <= 7) return const SizedBox.shrink();
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          color: Theme.of(context).colorScheme.tertiaryContainer,
          child: Row(
            children: [
              Icon(
                Icons.update,
                size: 14,
                color: Theme.of(context).colorScheme.onTertiaryContainer,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Catalog data is $days ${days == 1 ? 'day' : 'days'} old',
                  style: TextStyle(
                    color:
                        Theme.of(context).colorScheme.onTertiaryContainer,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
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

class _EventCard extends ConsumerWidget {
  final AstroEvent event;
  final bool useUtc;

  const _EventCard({required this.event, required this.useUtc});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final displayDt = useUtc ? event.dateTimeUtc : event.dateTimeUtc.toLocal();
    final isFavorite = ref.watch(favoriteEventIdsProvider).contains(event.id);
    final forecastMap = ref.watch(hourlyForecastProvider).value ?? {};
    final eventKey = DateTime.utc(
      event.dateTimeUtc.year,
      event.dateTimeUtc.month,
      event.dateTimeUtc.day,
      event.dateTimeUtc.hour,
    );
    final weatherAtEvent = forecastMap[eventKey];

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        leading: _categoryIcon(event.category),
        title: Text(event.title),
        subtitle: _buildSubtitle(context, event),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (weatherAtEvent != null)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Icon(
                  _weatherIcon(weatherAtEvent.cloudCoverPct),
                  size: 16,
                  color: _weatherColor(weatherAtEvent.cloudCoverPct),
                ),
              ),
            SizedBox(
              width: 36,
              child: IconButton(
                padding: EdgeInsets.zero,
                icon: Icon(
                  isFavorite ? Icons.favorite : Icons.favorite_border,
                  size: 20,
                  color: isFavorite ? Colors.red : null,
                ),
                onPressed: () {
                  ref
                      .read(favoriteEventIdsProvider.notifier)
                      .toggleFavorite(event.id);
                },
              ),
            ),
            SizedBox(
              width: 120,
              child: Text(
                _formatDateTime(displayDt),
                textAlign: TextAlign.end,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
        onTap: () {
          context.push('/event-detail', extra: event);
        },
      ),
    );
  }

  Widget _categoryIcon(dynamic category) {
    final IconData icon;
    switch (category) {
      case EventCategory.meteorShowers:
        icon = Icons.grain;
      case EventCategory.planetRiseSet:
        icon = Icons.public;
      case EventCategory.issPasses:
        icon = Icons.satellite_alt;
      case EventCategory.eclipses:
        icon = Icons.lens_blur;
      case EventCategory.variableStars:
        icon = Icons.auto_awesome;
      case EventCategory.customTargets:
        icon = Icons.my_location;
      default:
        icon = Icons.star;
    }
    return CircleAvatar(child: Icon(icon, size: 18));
  }

  static IconData _weatherIcon(int cloudPct) {
    if (cloudPct <= 25) return Icons.wb_sunny;
    if (cloudPct <= 75) return Icons.cloud_queue;
    return Icons.cloud;
  }

  static Color _weatherColor(int cloudPct) {
    if (cloudPct <= 25) return Colors.amber;
    if (cloudPct <= 75) return Colors.white54;
    return Colors.blueGrey;
  }

  String _formatDateTime(DateTime dt) {
    const months = [
      '', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final ss = dt.second.toString().padLeft(2, '0');
    final tzLabel = dt.isUtc ? 'UTC' : _localTzAbbrev(dt);
    final datePart = dt.year != DateTime.now().year
        ? '${months[dt.month]} ${dt.day}, ${dt.year}'
        : '${months[dt.month]} ${dt.day}';
    return '$datePart\n$hh:$mm:$ss $tzLabel';
  }

  /// Best-effort local timezone abbreviation from the DateTime offset.
  String _localTzAbbrev(DateTime dt) {
    final offset = dt.timeZoneOffset;
    if (offset == Duration.zero) return 'UTC';
    final sign = offset.isNegative ? '−' : '+';
    final h = offset.inHours.abs();
    final m = offset.inMinutes.abs() % 60;
    if (m == 0) return 'UTC$sign$h';
    return 'UTC$sign$h:${m.toString().padLeft(2, '0')}';
  }

  Widget _buildSubtitle(BuildContext context, AstroEvent event) {
    final extras = <String>[];
    if (event.altitudeDeg != null) {
      extras.add('${event.altitudeDeg!.toStringAsFixed(1)}° alt');
    }
    if (event.azimuthDeg != null) {
      extras.add('${event.azimuthDeg!.toStringAsFixed(1)}° az');
    }
    if (event.magnitude != null) {
      extras.add('mag ${event.magnitude!.toStringAsFixed(1)}');
    }
    final hasExtras = extras.isNotEmpty;
    final hasStars = event.observabilityScore != null;

    if (!hasExtras && !hasStars) return Text(event.description);

    final style = Theme.of(context).textTheme.bodyMedium;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(event.description, style: style),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 0,
          runSpacing: 2,
          children: [
            if (hasExtras)
              Text(extras.join(' • '), style: style),
            if (hasExtras && hasStars)
              Text(' • ', style: style),
            if (hasStars)
              ...List.generate(5, (i) {
                final pos = i + 1;
                final rating = event.observabilityScore!.starRating;
                final IconData icon;
                if (rating >= pos) {
                  icon = Icons.star;
                } else if (rating >= pos - 0.5) {
                  icon = Icons.star_half;
                } else {
                  icon = Icons.star_border;
                }
                return Icon(icon, size: 14, color: Colors.white70);
              }),
          ],
        ),
      ],
    );
  }
}
