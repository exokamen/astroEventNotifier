import 'dart:convert';

import 'package:geolocator/geolocator.dart';
import 'package:hive/hive.dart';

import '../domain/geo_location.dart';

/// Service that wraps the geolocator package and persists location to Hive.
class LocationService {
  static const String _boxKey = 'user_location';
  final Box _settingsBox;

  LocationService(this._settingsBox);

  /// Retrieve the last saved location from local storage, if any.
  GeoLocation? getSavedLocation() {
    final raw = _settingsBox.get(_boxKey);
    if (raw == null) return null;
    try {
      final map = jsonDecode(raw as String) as Map<String, dynamic>;
      return GeoLocation.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  /// Save a location to local storage.
  Future<void> saveLocation(GeoLocation location) async {
    await _settingsBox.put(_boxKey, jsonEncode(location.toJson()));
  }

  /// Request the device's current GPS position.
  /// Handles permission requests internally.
  Future<GeoLocation> getCurrentPosition() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw LocationServiceException('Location services are disabled.');
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw LocationServiceException('Location permission denied.');
      }
    }

    if (permission == LocationPermission.deniedForever) {
      throw LocationServiceException(
        'Location permission permanently denied. '
        'Please enable it in app settings.',
      );
    }

    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
      ),
    );

    final location = GeoLocation(
      latitude: position.latitude,
      longitude: position.longitude,
      altitude: position.altitude,
    );

    await saveLocation(location);
    return location;
  }
}

class LocationServiceException implements Exception {
  final String message;
  LocationServiceException(this.message);

  @override
  String toString() => 'LocationServiceException: $message';
}
