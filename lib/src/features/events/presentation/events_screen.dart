import 'dart:async';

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

  final _scrollController = ScrollController();
  final _nowKey = GlobalKey();
  bool _hasScrolledToNow = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(selectedDateProvider.notifier).tick();
      _hasScrolledToNow = false; // re-scroll on resume
    }
  }

  DateTime? _lastSelectedDate;

  @override
  Widget build(BuildContext context) {
    final eventsAsync = ref.watch(upcomingEventsProvider);
    final locationAsync = ref.watch(locationProvider);
    final useUtc = ref.watch(settingsProvider).useUtc;
    final selectedDate = ref.watch(selectedDateProvider);
    final todayDate = SelectedDateNotifier.today(useUtc);
    final isToday = selectedDate == todayDate;

    // Reset scroll-to-now when the selected date changes.
    if (_lastSelectedDate != selectedDate) {
      _lastSelectedDate = selectedDate;
      _hasScrolledToNow = false;
    }

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: Icon(
            Icons.visibility,
            color: ref.watch(settingsProvider.select((s) => s.themeMode)) == AppThemeMode.observatory
                ? Theme.of(context).colorScheme.primary
                : null,
          ),
          tooltip: 'Toggle observatory mode',
          onPressed: () {
            ref.read(settingsProvider.notifier).toggleObservatoryTheme();
          },
        ),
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
                // Build list items, inserting a NOW separator for today.
                final items = <Widget>[];
                bool nowInserted = false;
                for (final event in events) {
                  if (isToday && !nowInserted && !event.isPast && !event.isInProgress) {
                    items.add(_NowSeparator(key: _nowKey, useUtc: useUtc));
                    nowInserted = true;
                  }
                  items.add(_EventCard(
                    event: event,
                    useUtc: useUtc,
                  ));
                }
                // If all events are past, put NOW at the end.
                if (isToday && !nowInserted) {
                  items.add(_NowSeparator(key: _nowKey, useUtc: useUtc));
                }

                // Auto-scroll to the NOW line once.
                if (isToday && !_hasScrolledToNow) {
                  _hasScrolledToNow = true;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    final ctx = _nowKey.currentContext;
                    if (ctx != null) {
                      Scrollable.ensureVisible(ctx,
                          duration: const Duration(milliseconds: 400),
                          alignmentPolicy:
                              ScrollPositionAlignmentPolicy.keepVisibleAtStart);
                    }
                  });
                }

                return ListView(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(8),
                  children: items,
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
    final eventDates = ref.read(eventDatesProvider);
    final nextPerCategory = ref.read(nextEventPerCategoryProvider);
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (_) => _EventDatePickerDialog(
        initialDate: current,
        eventCounts: eventDates,
        nextPerCategory: nextPerCategory,
      ),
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
        // Step 55: show only when stale by >10 days and make it actionable.
        if (days == null || days <= 10) return const SizedBox.shrink();
        return InkWell(
          onTap: () {
            ref.read(expandDataUpdatesProvider.notifier).request();
            context.go('/settings');
          },
          child: Container(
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
                    'Catalog data is $days ${days == 1 ? 'day' : 'days'} old • tap to open Data & Updates',
                    style: TextStyle(
                      color:
                          Theme.of(context).colorScheme.onTertiaryContainer,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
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

class _NowSeparator extends StatefulWidget {
  final bool useUtc;
  const _NowSeparator({super.key, required this.useUtc});

  @override
  State<_NowSeparator> createState() => _NowSeparatorState();
}

class _NowSeparatorState extends State<_NowSeparator> {
  late Timer _timer;
  late DateTime _now;

  @override
  void initState() {
    super.initState();
    _now = _currentTime();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() => _now = _currentTime());
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  DateTime _currentTime() =>
      widget.useUtc ? DateTime.now().toUtc() : DateTime.now();

  @override
  Widget build(BuildContext context) {
    final hh = _now.hour.toString().padLeft(2, '0');
    final mm = _now.minute.toString().padLeft(2, '0');
    final ss = _now.second.toString().padLeft(2, '0');
    final tz = _now.isUtc ? 'UTC' : '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Container(height: 1, color: Theme.of(context).colorScheme.primary),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              'Now · $hh:$mm:$ss $tz',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
            ),
          ),
          Expanded(
            child: Container(height: 1, color: Theme.of(context).colorScheme.primary),
          ),
        ],
      ),
    );
  }
}

/// A date picker dialog that shows event counts on dates and jump-to-next
/// buttons per category.
class _EventDatePickerDialog extends StatefulWidget {
  final DateTime initialDate;
  final Map<DateTime, int> eventCounts;
  final Map<EventCategory, AstroEvent> nextPerCategory;

  const _EventDatePickerDialog({
    required this.initialDate,
    required this.eventCounts,
    required this.nextPerCategory,
  });

  @override
  State<_EventDatePickerDialog> createState() => _EventDatePickerDialogState();
}

class _EventDatePickerDialogState extends State<_EventDatePickerDialog> {
  static const _months = [
    '', 'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];
  static const _dayLabels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  late DateTime _selected;
  late int _displayYear;
  late int _displayMonth;

  @override
  void initState() {
    super.initState();
    _selected = widget.initialDate;
    _displayYear = _selected.year;
    _displayMonth = _selected.month;
  }

  void _prevMonth() {
    setState(() {
      _displayMonth--;
      if (_displayMonth < 1) { _displayMonth = 12; _displayYear--; }
    });
  }

  void _nextMonth() {
    setState(() {
      _displayMonth++;
      if (_displayMonth > 12) { _displayMonth = 1; _displayYear++; }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final firstOfMonth = DateTime.utc(_displayYear, _displayMonth, 1);
    // Monday = 1, Sunday = 7
    final startWeekday = firstOfMonth.weekday; // 1-7 (Mon-Sun)
    final daysInMonth = DateTime.utc(_displayYear, _displayMonth + 1, 0).day;
    final today = DateTime.now().toUtc();
    final todayDate = DateTime.utc(today.year, today.month, today.day);

    return Dialog(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Month/Year header with navigation
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: _prevMonth,
                ),
                Text(
                  '${_months[_displayMonth]} $_displayYear',
                  style: theme.textTheme.titleMedium,
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: _nextMonth,
                ),
              ],
            ),
            const SizedBox(height: 8),
            // Day-of-week headers
            Row(
              children: [
                for (final d in _dayLabels)
                  Expanded(
                    child: Center(
                      child: Text(d,
                          style: theme.textTheme.labelSmall
                              ?.copyWith(color: theme.colorScheme.outline)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            // Day grid
            ...List.generate(6, (week) {
              return Row(
                children: List.generate(7, (col) {
                  final dayNum =
                      week * 7 + col - (startWeekday - 2); // Mon-based offset
                  if (dayNum < 1 || dayNum > daysInMonth) {
                    return const Expanded(child: SizedBox(height: 40));
                  }
                  final date =
                      DateTime.utc(_displayYear, _displayMonth, dayNum);
                  final isSelected = date == _selected;
                  final isToday = date == todayDate;
                  final count = widget.eventCounts[date] ?? 0;

                  return Expanded(
                    child: GestureDetector(
                      onTap: () => Navigator.of(context).pop(date),
                      child: Container(
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isSelected
                              ? theme.colorScheme.primary
                              : null,
                          border: isToday && !isSelected
                              ? Border.all(
                                  color: theme.colorScheme.primary, width: 1.5)
                              : null,
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Text(
                              '$dayNum',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: isSelected
                                    ? theme.colorScheme.onPrimary
                                    : null,
                                fontWeight:
                                    isToday ? FontWeight.bold : null,
                              ),
                            ),
                            if (count > 0)
                              Positioned(
                                bottom: 2,
                                child: Text(
                                  '$count',
                                  style: TextStyle(
                                    fontSize: 8,
                                    fontWeight: FontWeight.bold,
                                    color: isSelected
                                        ? theme.colorScheme.onPrimary
                                        : theme.colorScheme.primary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              );
            }),
            // Jump-to-next section
            if (widget.nextPerCategory.isNotEmpty) ...[
              const Divider(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: Text('Jump to next…',
                    style: theme.textTheme.labelMedium
                        ?.copyWith(color: theme.colorScheme.outline)),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: widget.nextPerCategory.entries.map((entry) {
                  final cat = entry.key;
                  final event = entry.value;
                  final dt = event.dateTimeUtc;
                  final label =
                      '${cat.displayName} · ${dt.day}/${dt.month}';
                  return ActionChip(
                    label: Text(label, style: const TextStyle(fontSize: 11)),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(context).pop(
                      DateTime.utc(dt.year, dt.month, dt.day),
                    ),
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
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
    final past = event.isPast;
    final inProgress = event.isInProgress;

    Widget card = Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        leading: _categoryIcon(event.category),
        title: Row(
          children: [
            Expanded(child: Text(event.title)),
            if (inProgress)
              Container(
                margin: const EdgeInsets.only(left: 6),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'LIVE',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onPrimaryContainer,
                        fontWeight: FontWeight.bold,
                        fontSize: 10,
                      ),
                ),
              ),
          ],
        ),
        subtitle: _buildSubtitle(context, event),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (weatherAtEvent != null)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Icon(
                  _weatherIcon(weatherAtEvent.cloudCoverPct,
                      isDaytime: event.observabilityScore?.twilightScore == 0),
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
              width: 72,
              child: Text(
                _formatTime(displayDt),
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

    if (past) {
      card = Opacity(opacity: 0.45, child: card);
    }

    return card;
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

  static IconData _weatherIcon(int cloudPct, {bool isDaytime = false}) {
    if (cloudPct <= 25) return isDaytime ? Icons.wb_sunny : Icons.brightness_2;
    if (cloudPct <= 75) return Icons.cloud_queue;
    return Icons.cloud;
  }

  static Color _weatherColor(int cloudPct) {
    if (cloudPct <= 25) return Colors.amber;
    if (cloudPct <= 75) return Colors.white54;
    return Colors.blueGrey;
  }

  String _formatTime(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final ss = dt.second.toString().padLeft(2, '0');
    final tzLabel = dt.isUtc ? 'UTC' : _localTzAbbrev(dt);
    return '$hh:$mm:$ss\n$tzLabel';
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
                final isLight = Theme.of(context).brightness == Brightness.light;
                final fillColor = isLight
                    ? const Color(0xFFB26A00)
                    : Theme.of(context).colorScheme.tertiary;
                final outlineColor = isLight
                    ? Theme.of(context).colorScheme.onSurfaceVariant
                    : Theme.of(context).colorScheme.tertiary;
                return Icon(
                  icon,
                  size: 14,
                  color: icon == Icons.star_border ? outlineColor : fillColor,
                );
              }),
          ],
        ),
      ],
    );
  }
}
