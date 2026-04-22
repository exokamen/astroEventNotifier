import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest_10y.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../ephemeris/application/ephemeris_provider.dart';
import '../../location/application/location_provider.dart';
import '../../location/domain/geo_location.dart';
import '../../settings/application/settings_provider.dart';
import '../../settings/domain/user_settings.dart';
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