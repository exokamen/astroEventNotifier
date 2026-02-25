/// Domain model for a confirmed transiting exoplanet.
///
/// Transit epoch [transitEpochBjdTdb] is in BJD-TDB (Barycentric Julian Date,
/// Barycentric Dynamical Time) as published in the NASA Exoplanet Archive.
/// The orbital [periodDays] is used to propagate future mid-transit times.
class ExoplanetTarget {
  /// Planet name, e.g. "HD 219134 b".
  final String planetName;

  /// Host star name, e.g. "HD 219134".
  final String hostStar;

  /// Host star apparent V magnitude.
  final double vMag;

  /// Orbital period in days.
  final double periodDays;

  /// Reference mid-transit epoch in BJD-TDB.
  final double transitEpochBjdTdb;

  /// Transit duration in hours, or null if unknown.
  final double? transitDurationHours;

  /// J2000 right ascension of the host star in degrees.
  final double raDeg;

  /// J2000 declination of the host star in degrees.
  final double decDeg;

  /// MK spectral type of the host star, e.g. "K3V", or null if unknown.
  final String? spectralType;

  const ExoplanetTarget({
    required this.planetName,
    required this.hostStar,
    required this.vMag,
    required this.periodDays,
    required this.transitEpochBjdTdb,
    required this.transitDurationHours,
    required this.raDeg,
    required this.decDeg,
    required this.spectralType,
  });

  factory ExoplanetTarget.fromJson(Map<String, dynamic> json) {
    return ExoplanetTarget(
      planetName: json['pl'] as String,
      hostStar: json['star'] as String,
      vMag: (json['vmag'] as num).toDouble(),
      periodDays: (json['per'] as num).toDouble(),
      transitEpochBjdTdb: (json['t0'] as num).toDouble(),
      transitDurationHours: (json['dur'] as num?)?.toDouble(),
      raDeg: (json['ra'] as num).toDouble(),
      decDeg: (json['dec'] as num).toDouble(),
      spectralType: json['sp'] as String?,
    );
  }
}
