import 'package:dio/dio.dart';

import '../domain/hourly_weather.dart';

/// Fetches hourly weather forecasts from the free Open-Meteo API.
class WeatherService {
  final Dio _dio;

  WeatherService({Dio? dio}) : _dio = dio ?? Dio();

  /// Fetch hourly cloud-cover for the next 7 days at [lat]/[lon].
  ///
  /// Returns a map keyed by UTC-hour-truncated [DateTime] to cloud-cover
  /// percentage (0–100). Returns an empty map on any failure.
  Future<Map<DateTime, int>> fetchCloudCover(
    double lat,
    double lon,
  ) async {
    final forecast = await fetchHourlyForecast(lat, lon);
    return forecast.map((k, v) => MapEntry(k, v.cloudCoverPct));
  }

  /// Fetch full hourly weather (temp, humidity, wind, cloud cover) for the
  /// next 7 days at [lat]/[lon].
  ///
  /// Returns a map keyed by UTC-hour-truncated [DateTime].
  /// Returns an empty map on any failure.
  Future<Map<DateTime, HourlyWeather>> fetchHourlyForecast(
    double lat,
    double lon,
  ) async {
    try {
      final response = await _dio.get(
        'https://api.open-meteo.com/v1/forecast',
        queryParameters: {
          'latitude': lat,
          'longitude': lon,
          'hourly':
              'temperature_2m,relative_humidity_2m,wind_speed_10m,wind_direction_10m,cloud_cover',
          'forecast_days': 7,
          'timezone': 'UTC',
        },
      );

      final data = response.data as Map<String, dynamic>;
      final hourly = data['hourly'] as Map<String, dynamic>?;
      if (hourly == null) return {};

      final times = (hourly['time'] as List).cast<String>();
      final temps = (hourly['temperature_2m'] as List).cast<num>();
      final hums = (hourly['relative_humidity_2m'] as List).cast<num>();
      final winds = (hourly['wind_speed_10m'] as List).cast<num>();
      final dirs = (hourly['wind_direction_10m'] as List).cast<num>();
      final covers = (hourly['cloud_cover'] as List).cast<num>();

      final result = <DateTime, HourlyWeather>{};
      for (var i = 0; i < times.length; i++) {
        final dt = DateTime.parse('${times[i]}Z');
        final key = DateTime.utc(dt.year, dt.month, dt.day, dt.hour);
        result[key] = HourlyWeather(
          temperatureC: temps[i].toDouble(),
          humidityPct: hums[i].toInt(),
          windSpeedKmh: winds[i].toDouble(),
          windDirectionDeg: dirs[i].toInt(),
          cloudCoverPct: covers[i].toInt(),
        );
      }
      return result;
    } catch (_) {
      return {};
    }
  }
}
