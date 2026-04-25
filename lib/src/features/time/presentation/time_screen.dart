import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest_10y.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../alerts/application/alerts_provider.dart';
import '../../alerts/domain/transient_alert.dart';
import '../../ephemeris/application/ephemeris_provider.dart';
import '../../events/application/events_provider.dart';
import '../../events/domain/astro_event.dart';
import '../../location/application/location_provider.dart';
import '../../location/domain/geo_location.dart';
import '../../settings/application/settings_provider.dart';
import '../../settings/domain/user_settings.dart';
import '../application/time_coordinate_provider.dart';
import '../data/time_calculator_service.dart';

class TimeScreen extends ConsumerStatefulWidget {
  const TimeScreen({super.key});

  @override
  ConsumerState<TimeScreen> createState() => _TimeScreenState();
}

class _TimeScreenState extends ConsumerState<TimeScreen> {
  static final List<String> _allTimeZones = () {
    tzdata.initializeTimeZones();
    final zones = tz.timeZoneDatabase.locations.keys.toList()..sort();
    return zones;
  }();

  final _service = const TimeCalculatorService();
  final _timeZoneController = TextEditingController();
  final _raController = TextEditingController(text: '0.0');
  final _decController = TextEditingController(text: '0.0');

  DateTime _selectedDate = DateTime.now();
  TimeOfDay _selectedTime = TimeOfDay.now();
  TimeCalculationResult? _result;
  String? _errorText;
  String? _selectedTargetName;

  @override
  void initState() {
    super.initState();
    _timeZoneController.text = tz.local.name;
  }

  @override
  void dispose() {
    _timeZoneController.dispose();
    _raController.dispose();
    _decController.dispose();
    super.dispose();
  }

  void _applyTarget(TimeCoordTarget target) {
    setState(() {
      _raController.text =
          target.raHours.toStringAsFixed(6);
      _decController.text =
          target.decDeg.toStringAsFixed(6);
      _selectedTargetName = target.name;
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      _selectedDate = picked;
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
    );
    if (picked == null) return;
    setState(() {
      _selectedTime = picked;
    });
  }

  void _calculate(GeoLocation? location) {
    final zoneName = _timeZoneController.text.trim();
    final raHours = double.tryParse(_raController.text.trim());
    final decDeg = double.tryParse(_decController.text.trim());

    if (zoneName.isEmpty) {
      setState(() {
        _errorText = 'Enter an IANA time zone like UTC or Europe/Sofia.';
      });
      return;
    }
    if (raHours == null || raHours < 0 || raHours >= 24) {
      setState(() {
        _errorText = 'RA must be a decimal hour value in the range [0, 24).';
      });
      return;
    }
    if (decDeg == null || decDeg < -90 || decDeg > 90) {
      setState(() {
        _errorText = 'Dec must be a decimal degree value in the range [-90, 90].';
      });
      return;
    }

    try {
      final zone = tz.getLocation(zoneName);
      final local = tz.TZDateTime(
        zone,
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _selectedTime.hour,
        _selectedTime.minute,
      );
      final result = _service.calculate(
        utc: local.toUtc(),
        targetRaHours: raHours,
        targetDecDeg: decDeg,
        location: location,
      );
      setState(() {
        _result = result;
        _errorText = null;
      });
    } catch (_) {
      setState(() {
        _errorText = 'Unknown time zone. Use an IANA zone like UTC, Europe/London, or America/New_York.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Auto-fill when another screen sets a coordinate target.
    ref.listen<TimeCoordTarget?>(timeCoordinateTargetProvider, (_, next) {
      if (next != null) _applyTarget(next);
    });

    final initState = ref.watch(ephemerisInitProvider);
    final location = ref.watch(locationProvider).asData?.value;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: Icon(
            Icons.visibility,
            color: ref.watch(settingsProvider.select((s) => s.themeMode)) ==
                    AppThemeMode.observatory
                ? Theme.of(context).colorScheme.primary
                : null,
          ),
          tooltip: 'Toggle observatory mode',
          onPressed: () {
            ref.read(settingsProvider.notifier).toggleObservatoryTheme();
          },
        ),
        title: const Text('Time'),
      ),
      body: initState.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('Ephemeris init failed: $error')),
        data: (_) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Input', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _pickDate,
                            icon: const Icon(Icons.calendar_today),
                            label: Text(_formatDate(_selectedDate)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _pickTime,
                            icon: const Icon(Icons.schedule),
                            label: Text(_selectedTime.format(context)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Autocomplete<String>(
                      initialValue: TextEditingValue(text: _timeZoneController.text),
                      optionsBuilder: (value) {
                        final query = value.text.trim().toLowerCase();
                        if (query.isEmpty) {
                          return _allTimeZones.take(20);
                        }
                        return _allTimeZones.where(
                          (zone) => zone.toLowerCase().contains(query),
                        ).take(20);
                      },
                      onSelected: (value) {
                        _timeZoneController.text = value;
                      },
                      fieldViewBuilder: (context, controller, focusNode, onSubmitted) {
                        controller
                          ..text = _timeZoneController.text
                          ..selection = TextSelection.collapsed(offset: controller.text.length);
                        return TextField(
                          controller: controller,
                          focusNode: focusNode,
                          decoration: const InputDecoration(
                            labelText: 'Time zone',
                            hintText: 'UTC or Europe/Sofia',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (value) {
                            _timeZoneController.text = value;
                          },
                          onSubmitted: (_) => onSubmitted(),
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final target = await showModalBottomSheet<TimeCoordTarget>(
                          context: context,
                          isScrollControlled: true,
                          builder: (_) => const _TargetPickerSheet(),
                        );
                        if (target != null) {
                          ref
                              .read(timeCoordinateTargetProvider.notifier)
                              .select(target);
                        }
                      },
                      icon: const Icon(Icons.my_location),
                      label: const Text('Pick target from events / alerts'),
                    ),
                    if (_selectedTargetName != null) ...[
                      const SizedBox(height: 8),
                      Chip(
                        avatar: const Icon(Icons.stars, size: 16),
                        label: Text(
                          _selectedTargetName!,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onDeleted: () {
                          ref
                              .read(timeCoordinateTargetProvider.notifier)
                              .select(null);
                          setState(() => _selectedTargetName = null);
                        },
                      ),
                    ],
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _raController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(
                              labelText: 'Target RA (hours)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _decController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                            decoration: const InputDecoration(
                              labelText: 'Target Dec (deg)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      location == null
                          ? 'Observer: geocenter fallback (set a location for topocentric BJD/HJD).'
                          : 'Observer: ${_formatLocation(location)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => _calculate(location),
                      icon: const Icon(Icons.calculate),
                      label: const Text('Calculate'),
                    ),
                    if (_errorText != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _errorText!,
                        style: TextStyle(color: Theme.of(context).colorScheme.error),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (_result != null) ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Results', style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 12),
                      _ResultRow('UTC', _formatTimestamp(_result!.utc, 'UTC')),
                      _ResultRow('TAI', _formatTimestamp(_result!.tai, 'TAI')),
                      _ResultRow('TT', _formatTimestamp(_result!.tt, 'TT')),
                      _ResultRow('JD (UTC, geocentric)', _formatJd(_result!.jdUtc)),
                      _ResultRow('MJD (UTC)', _formatJd(_result!.mjdUtc)),
                      _ResultRow('HJD (TT)', _formatJd(_result!.hjdTt)),
                      _ResultRow('BJD (TDB)', _formatJd(_result!.bjdTdb)),
                      _ResultRow('JD (TDB)', _formatJd(_result!.jdTdb)),
                      _ResultRow('TAI-UTC', '${_result!.taiMinusUtcSeconds} s'),
                      _ResultRow('Delta T', '${_result!.deltaTSeconds.toStringAsFixed(3)} s'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'BJD uses TDB with geometric barycentric correction and the observer location when available. '
                'HJD uses the heliocentric light-time correction in TT. The periodic TDB-TT term follows Eastman et al. (2010); Shapiro delay is omitted because it is far below the app’s intended precision.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }

  String _formatTimestamp(DateTime dt, String standard) {
    final month = dt.month.toString().padLeft(2, '0');
    final day = dt.day.toString().padLeft(2, '0');
    final hour = dt.hour.toString().padLeft(2, '0');
    final minute = dt.minute.toString().padLeft(2, '0');
    final second = dt.second.toString().padLeft(2, '0');
    final millis = dt.millisecond.toString().padLeft(3, '0');
    return '${dt.year}-$month-$day $hour:$minute:$second.$millis $standard';
  }

  String _formatJd(double value) => value.toStringAsFixed(8);

  String _formatLocation(GeoLocation location) {
    final name = location.name == null ? '' : '${location.name} · ';
    return '$name${location.latitude.toStringAsFixed(4)}°, ${location.longitude.toStringAsFixed(4)}°, ${location.altitude.toStringAsFixed(0)} m';
  }
}

class _ResultRow extends StatelessWidget {
  final String label;
  final String value;

  const _ResultRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
          ),
          Expanded(
            child: SelectableText(value, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Target picker — bottom sheet listing events and alerts that have RA/Dec.
// ---------------------------------------------------------------------------

class _TargetPickerSheet extends ConsumerStatefulWidget {
  const _TargetPickerSheet();

  @override
  ConsumerState<_TargetPickerSheet> createState() => _TargetPickerSheetState();
}

class _TargetPickerSheetState extends ConsumerState<_TargetPickerSheet> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final eventsAsync = ref.watch(eventsWithCoordsProvider);
    final allAlerts = ref.watch(alertsProvider);

    final events = eventsAsync.value ?? [];
    final alertsWithCoords = allAlerts
        .where((a) => a.raDeg != null && a.decDeg != null)
        .toList();

    List<AstroEvent> filteredEvents = events;
    List<TransientAlert> filteredAlerts = alertsWithCoords;
    if (_query.isNotEmpty) {
      final q = _query.toLowerCase();
      filteredEvents = events
          .where((e) =>
              (e.targetName ?? e.title).toLowerCase().contains(q))
          .toList();
      filteredAlerts = alertsWithCoords
          .where((a) => a.title.toLowerCase().contains(q))
          .toList();
    }

    final hasContent =
        filteredEvents.isNotEmpty || filteredAlerts.isNotEmpty;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      minChildSize: 0.35,
      maxChildSize: 0.92,
      builder: (context, scrollController) {
        return Column(
          children: [
            // --- Handle ---
            const SizedBox(height: 8),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Pick target',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            // --- Search ---
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: TextField(
                controller: _searchController,
                decoration: const InputDecoration(
                  hintText: 'Search by name…',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _query = v.trim()),
              ),
            ),
            const Divider(height: 1),
            // --- List ---
            Expanded(
              child: eventsAsync.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : !hasContent
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              _query.isEmpty
                                  ? 'No events or alerts with sky coordinates yet.'
                                  : 'No results for "$_query".',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .outline),
                            ),
                          ),
                        )
                      : ListView(
                          controller: scrollController,
                          children: [
                            if (filteredEvents.isNotEmpty) ...[
                              _PickerSectionHeader('Events (${filteredEvents.length})'),
                              for (final e in filteredEvents)
                                _EventTile(event: e),
                            ],
                            if (filteredAlerts.isNotEmpty) ...[
                              _PickerSectionHeader(
                                  'Alerts (${filteredAlerts.length})'),
                              for (final a in filteredAlerts)
                                _AlertTile(alert: a),
                            ],
                            const SizedBox(height: 24),
                          ],
                        ),
            ),
          ],
        );
      },
    );
  }
}

class _PickerSectionHeader extends StatelessWidget {
  final String title;
  const _PickerSectionHeader(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
      ),
    );
  }
}

class _EventTile extends ConsumerWidget {
  final AstroEvent event;
  const _EventTile({required this.event});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = event.targetName ?? event.title;
    final raH = event.raDeg! / 15.0;
    final subtitle =
        'RA ${raH.toStringAsFixed(4)}h  Dec ${event.decDeg!.toStringAsFixed(4)}°';

    return ListTile(
      leading: const Icon(Icons.star_outline),
      title: Text(name, overflow: TextOverflow.ellipsis),
      subtitle: Text(subtitle),
      onTap: () {
        Navigator.of(context).pop(
          TimeCoordTarget(
            name: name,
            raDeg: event.raDeg!,
            decDeg: event.decDeg!,
          ),
        );
      },
    );
  }
}

class _AlertTile extends ConsumerWidget {
  final TransientAlert alert;
  const _AlertTile({required this.alert});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final raH = alert.raDeg! / 15.0;
    final subtitle =
        'RA ${raH.toStringAsFixed(4)}h  Dec ${alert.decDeg!.toStringAsFixed(4)}°';

    return ListTile(
      leading: const Icon(Icons.notifications_outlined),
      title: Text(alert.title, overflow: TextOverflow.ellipsis),
      subtitle: Text(subtitle),
      onTap: () {
        Navigator.of(context).pop(
          TimeCoordTarget(
            name: alert.title,
            raDeg: alert.raDeg!,
            decDeg: alert.decDeg!,
          ),
        );
      },
    );
  }
}