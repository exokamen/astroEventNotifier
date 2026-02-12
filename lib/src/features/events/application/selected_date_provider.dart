import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The date from which to compute upcoming events.
///
/// Defaults to the current UTC date (today). When the user picks a different
/// date the provider is overridden and all event sources recompute.
final selectedDateProvider =
    NotifierProvider<SelectedDateNotifier, DateTime>(SelectedDateNotifier.new);

class SelectedDateNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = DateTime.now().toUtc();
    return DateTime.utc(now.year, now.month, now.day);
  }

  void select(DateTime date) {
    state = DateTime.utc(date.year, date.month, date.day);
  }
}
