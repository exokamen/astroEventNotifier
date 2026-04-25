import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A target sky position selected by the user for HJD/BJD calculations.
class TimeCoordTarget {
  final String name;
  /// Right ascension in **degrees** [0, 360).
  final double raDeg;
  /// Declination in degrees [-90, 90].
  final double decDeg;

  const TimeCoordTarget({
    required this.name,
    required this.raDeg,
    required this.decDeg,
  });

  /// RA converted to decimal hours (0–24) for use by [TimeCalculatorService].
  double get raHours => raDeg / 15.0;
}

class TimeCoordinateTargetNotifier extends Notifier<TimeCoordTarget?> {
  @override
  TimeCoordTarget? build() => null;

  void select(TimeCoordTarget? target) => state = target;
}

/// Holds the currently selected coordinate target for the Time calculator.
/// Set from an event/alert detail screen or from the picker inside TimeScreen.
/// Null means no target is selected (manual input).
final timeCoordinateTargetProvider =
    NotifierProvider<TimeCoordinateTargetNotifier, TimeCoordTarget?>(
  TimeCoordinateTargetNotifier.new,
);
