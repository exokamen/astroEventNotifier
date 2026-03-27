/// Weather conditions for a single hour.
class HourlyWeather {
  /// Temperature in °C.
  final double temperatureC;

  /// Relative humidity 0–100 %.
  final int humidityPct;

  /// Wind speed in km/h.
  final double windSpeedKmh;

  /// Meteorological wind direction in degrees (0 = N, 90 = E, …).
  final int windDirectionDeg;

  /// Cloud cover 0–100 %.
  final int cloudCoverPct;

  const HourlyWeather({
    required this.temperatureC,
    required this.humidityPct,
    required this.windSpeedKmh,
    required this.windDirectionDeg,
    required this.cloudCoverPct,
  });

  /// Compass label for [windDirectionDeg].
  String get windDirection {
    const dirs = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    final idx = ((windDirectionDeg + 22.5) % 360 / 45).floor();
    return dirs[idx];
  }
}
