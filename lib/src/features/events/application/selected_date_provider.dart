import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../settings/application/settings_provider.dart';

/// The date from which to compute upcoming events.
///
/// Defaults to today (local or UTC depending on the useUtc setting).
/// Includes a midnight timer that auto-advances the date when the day rolls
/// over, as long as the user hasn't manually navigated away from today.
final selectedDateProvider =
    NotifierProvider<SelectedDateNotifier, DateTime>(SelectedDateNotifier.new);

class SelectedDateNotifier extends Notifier<DateTime> {
  bool _isAutoToday = true;
  Timer? _midnightTimer;

  @override
  DateTime build() {
    final useUtc = ref.watch(settingsProvider.select((s) => s.useUtc));
    _isAutoToday = true;
    _scheduleMidnightReset(useUtc);
    ref.onDispose(() => _midnightTimer?.cancel());
    return _today(useUtc);
  }

  /// Current "today" as a UTC-midnight DateTime, derived from local or UTC
  /// clock depending on [useUtc].
  static DateTime _today(bool useUtc) {
    final now = useUtc ? DateTime.now().toUtc() : DateTime.now();
    return DateTime.utc(now.year, now.month, now.day);
  }

  /// Also exposed as a static so the UI can compute isToday consistently.
  static DateTime today(bool useUtc) => _today(useUtc);

  void select(DateTime date) {
    _isAutoToday = false;
    state = DateTime.utc(date.year, date.month, date.day);
  }

  /// Reset to today and resume auto-tracking.
  void goToToday() {
    final useUtc = ref.read(settingsProvider).useUtc;
    _isAutoToday = true;
    state = _today(useUtc);
  }

  /// Called on app resume or midnight timer to advance the date if the user
  /// hasn't manually navigated away from today.
  void tick() {
    if (!_isAutoToday) return;
    final useUtc = ref.read(settingsProvider).useUtc;
    final t = _today(useUtc);
    if (state != t) {
      state = t;
      _scheduleMidnightReset(useUtc);
    }
  }

  void _scheduleMidnightReset(bool useUtc) {
    _midnightTimer?.cancel();
    final now = useUtc ? DateTime.now().toUtc() : DateTime.now();
    final nextMidnight = useUtc
        ? DateTime.utc(now.year, now.month, now.day + 1)
        : DateTime(now.year, now.month, now.day + 1);
    // +1 s buffer so DateTime.now() is solidly in the new day.
    final delay = nextMidnight.difference(now) + const Duration(seconds: 1);
    _midnightTimer = Timer(delay, () {
      tick();
      // Reschedule even if tick() was a no-op (user on a different date).
      final currentUseUtc = ref.read(settingsProvider).useUtc;
      _scheduleMidnightReset(currentUseUtc);
    });
  }
}
