/// Represents a user's geographic location for astronomical computations.
class GeoLocation {
  final double latitude;
  final double longitude;
  final double altitude; // meters above sea level
  final String? name; // optional display name

  const GeoLocation({
    required this.latitude,
    required this.longitude,
    this.altitude = 0.0,
    this.name,
  });

  GeoLocation copyWith({
    double? latitude,
    double? longitude,
    double? altitude,
    String? name,
  }) {
    return GeoLocation(
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      altitude: altitude ?? this.altitude,
      name: name ?? this.name,
    );
  }

  Map<String, dynamic> toJson() => {
        'latitude': latitude,
        'longitude': longitude,
        'altitude': altitude,
        'name': name,
      };

  factory GeoLocation.fromJson(Map<String, dynamic> json) => GeoLocation(
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        altitude: (json['altitude'] as num?)?.toDouble() ?? 0.0,
        name: json['name'] as String?,
      );

  @override
  String toString() =>
      'GeoLocation(${latitude.toStringAsFixed(4)}, ${longitude.toStringAsFixed(4)}, alt=${altitude.toStringAsFixed(0)}m${name != null ? ', $name' : ''})';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GeoLocation &&
          runtimeType == other.runtimeType &&
          latitude == other.latitude &&
          longitude == other.longitude &&
          altitude == other.altitude;

  @override
  int get hashCode => Object.hash(latitude, longitude, altitude);
}
