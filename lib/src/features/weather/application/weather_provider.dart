import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../location/application/location_provider.dart';
import '../data/weather_service.dart';
import '../domain/hourly_weather.dart';

/// Provides the [WeatherService] singleton.
final weatherServiceProvider = Provider<WeatherService>((ref) {
  return WeatherService();
});

/// Full hourly forecast (UTC-hour → [HourlyWeather]) for the user's current
/// location.  Re-fetched when the location changes.
final hourlyForecastProvider =
    AsyncNotifierProvider<HourlyForecastNotifier, Map<DateTime, HourlyWeather>>(
  HourlyForecastNotifier.new,
);

class HourlyForecastNotifier
    extends AsyncNotifier<Map<DateTime, HourlyWeather>> {
  @override
  Future<Map<DateTime, HourlyWeather>> build() async {
    final locState = ref.watch(locationProvider);
    final loc = locState.value;
    if (loc == null) return {};

    final service = ref.read(weatherServiceProvider);
    return service.fetchHourlyForecast(loc.latitude, loc.longitude);
  }
}

/// Hourly cloud-cover map (UTC-hour → percentage 0–100) derived from the
/// full forecast.  Kept for backward-compatibility with observability scoring.
final cloudCoverProvider = Provider<AsyncValue<Map<DateTime, int>>>((ref) {
  final forecastState = ref.watch(hourlyForecastProvider);
  return forecastState.whenData(
    (forecast) => forecast.map((k, v) => MapEntry(k, v.cloudCoverPct)),
  );
});
