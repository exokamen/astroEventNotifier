import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/custom_targets_provider.dart';
import '../data/custom_target_repository.dart';
import '../data/simbad_service.dart';

/// Dialog for adding a custom observation target or event.
class AddCustomTargetDialog extends ConsumerStatefulWidget {
  const AddCustomTargetDialog({super.key});

  @override
  ConsumerState<AddCustomTargetDialog> createState() =>
      _AddCustomTargetDialogState();
}

class _AddCustomTargetDialogState
    extends ConsumerState<AddCustomTargetDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _raCtrl = TextEditingController();
  final _decCtrl = TextEditingController();
  final _magCtrl = TextEditingController();

  DateTime _date = DateTime.now().toUtc();
  TimeOfDay _time = TimeOfDay.now();
  bool _lookingUp = false;
  String? _simbadError;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _raCtrl.dispose();
    _decCtrl.dispose();
    _magCtrl.dispose();
    super.dispose();
  }

  Future<void> _lookupSimbad() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;

    setState(() {
      _lookingUp = true;
      _simbadError = null;
    });

    final result = await SimbadService.resolve(name);

    if (!mounted) return;

    setState(() {
      _lookingUp = false;
      if (result != null) {
        _raCtrl.text = result.raDeg.toStringAsFixed(5);
        _decCtrl.text = result.decDeg.toStringAsFixed(5);
        _nameCtrl.text = result.name;
        _descCtrl.text = result.objectType;
        if (result.magnitude != null) {
          _magCtrl.text = result.magnitude!.toStringAsFixed(2);
        }
        _simbadError = null;
      } else {
        _simbadError = 'Object not found in SIMBAD';
      }
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime.utc(2000),
      lastDate: DateTime.utc(2100),
    );
    if (picked != null && mounted) {
      setState(() => _date = DateTime.utc(
            picked.year, picked.month, picked.day,
            _time.hour, _time.minute));
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time,
    );
    if (picked != null && mounted) {
      setState(() {
        _time = picked;
        _date = DateTime.utc(
            _date.year, _date.month, _date.day,
            picked.hour, picked.minute);
      });
    }
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;

    final ra = double.tryParse(_raCtrl.text);
    final dec = double.tryParse(_decCtrl.text);
    final mag = double.tryParse(_magCtrl.text);

    final target = CustomTargetRepository.createTarget(
      name: _nameCtrl.text.trim(),
      dateTimeUtc: _date,
      description: _descCtrl.text.trim(),
      raDeg: ra,
      decDeg: dec,
      magnitude: mag,
    );

    ref.read(customTargetsProvider.notifier).add(target);
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final months = [
      '', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final dateStr =
        '${months[_date.month]} ${_date.day}, ${_date.year}';
    final timeStr =
        '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')} UTC';

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Add Custom Target',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 20),

                  // Name + SIMBAD lookup
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _nameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Target name *',
                            hintText: 'e.g. M31, Vega, NGC 7000',
                          ),
                          validator: (v) =>
                              (v == null || v.trim().isEmpty)
                                  ? 'Enter a name'
                                  : null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: _lookingUp
                            ? const SizedBox(
                                width: 36,
                                height: 36,
                                child: Padding(
                                  padding: EdgeInsets.all(8),
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2),
                                ),
                              )
                            : IconButton(
                                icon: const Icon(Icons.search),
                                tooltip: 'Look up in SIMBAD',
                                onPressed: _lookupSimbad,
                              ),
                      ),
                    ],
                  ),
                  if (_simbadError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        _simbadError!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                          fontSize: 12,
                        ),
                      ),
                    ),

                  const SizedBox(height: 12),

                  // Description
                  TextFormField(
                    controller: _descCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Description',
                      hintText: 'Optional notes',
                    ),
                  ),

                  const SizedBox(height: 16),

                  // RA / Dec
                  Text(
                    'Coordinates (degrees)',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.white54,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _raCtrl,
                          decoration: const InputDecoration(
                            labelText: 'RA (°)',
                            hintText: '0–360',
                          ),
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                                RegExp(r'[0-9.\-]')),
                          ],
                          validator: (v) {
                            if (v == null || v.isEmpty) return null;
                            final val = double.tryParse(v);
                            if (val == null || val < 0 || val >= 360) {
                              return '0–360';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _decCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Dec (°)',
                            hintText: '-90 to +90',
                          ),
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true, signed: true),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                                RegExp(r'[0-9.\-]')),
                          ],
                          validator: (v) {
                            if (v == null || v.isEmpty) return null;
                            final val = double.tryParse(v);
                            if (val == null || val < -90 || val > 90) {
                              return '-90 to 90';
                            }
                            return null;
                          },
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 12),

                  // Magnitude
                  TextFormField(
                    controller: _magCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Magnitude',
                      hintText: 'Optional (e.g. 3.4)',
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                        decimal: true, signed: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                          RegExp(r'[0-9.\-]')),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // Date / Time
                  Text(
                    'Event Date & Time (UTC)',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.white54,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.calendar_today, size: 16),
                          label: Text(dateStr),
                          onPressed: _pickDate,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.access_time, size: 16),
                          label: Text(timeStr),
                          onPressed: _pickTime,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 24),

                  // Actions
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(false),
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add Target'),
                        onPressed: _submit,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
