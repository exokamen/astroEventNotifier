import 'package:sweph/sweph.dart';

// ---------------------------------------------------------------------------
// Asteroid model
// ---------------------------------------------------------------------------

/// A tracked asteroid with its Swiss Ephemeris body identifier.
class TrackedAsteroid {
  final String name;
  final int mpcNumber;
  final HeavenlyBody body;
  final String description;

  const TrackedAsteroid({
    required this.name,
    required this.mpcNumber,
    required this.body,
    required this.description,
  });

  factory TrackedAsteroid.fromJson(Map<String, dynamic> json) {
    return TrackedAsteroid(
      name: json['name'] as String,
      mpcNumber: json['mpcNumber'] as int,
      body: HeavenlyBody(json['swephId'] as int),
      description: (json['description'] as String?) ?? '',
    );
  }
}

// ---------------------------------------------------------------------------
// Comet orbital elements (J2000 ecliptic)
// ---------------------------------------------------------------------------

/// Keplerian orbital elements for a comet, referred to the J2000 ecliptic.
class CometElements {
  final String name;

  /// IAU designation, e.g. "1P/Halley".
  final String designation;

  final String description;

  /// Perihelion distance in AU.
  final double perihelionDist;

  /// Orbital eccentricity.
  final double eccentricity;

  /// Inclination in degrees (J2000 ecliptic).
  final double inclination;

  /// Longitude of the ascending node in degrees (J2000 ecliptic).
  final double ascNode;

  /// Argument of perihelion in degrees.
  final double argPerihelion;

  /// Julian Day of perihelion passage.
  final double perihelionJd;

  /// Absolute total magnitude (H).
  final double absoluteMag;

  /// Magnitude slope parameter (k); used in m = H + 5·log₁₀(Δ) + 2.5·k·log₁₀(r).
  final double slopeParam;

  const CometElements({
    required this.name,
    required this.designation,
    required this.description,
    required this.perihelionDist,
    required this.eccentricity,
    required this.inclination,
    required this.ascNode,
    required this.argPerihelion,
    required this.perihelionJd,
    required this.absoluteMag,
    required this.slopeParam,
  });

  factory CometElements.fromJson(Map<String, dynamic> json) {
    return CometElements(
      name: json['name'] as String,
      designation: json['designation'] as String,
      description: (json['description'] as String?) ?? '',
      perihelionDist: (json['perihelionDist'] as num).toDouble(),
      eccentricity: (json['eccentricity'] as num).toDouble(),
      inclination: (json['inclination'] as num).toDouble(),
      ascNode: (json['ascNode'] as num).toDouble(),
      argPerihelion: (json['argPerihelion'] as num).toDouble(),
      perihelionJd: (json['perihelionJd'] as num).toDouble(),
      absoluteMag: (json['absoluteMag'] as num).toDouble(),
      slopeParam: (json['slopeParam'] as num).toDouble(),
    );
  }
}

// ---------------------------------------------------------------------------
// Computed comet position
// ---------------------------------------------------------------------------

/// Geocentric equatorial position of a comet at a given instant.
class CometPosition {
  /// Right ascension in degrees [0, 360).
  final double raDeg;

  /// Declination in degrees [-90, 90].
  final double decDeg;

  /// Geocentric distance in AU.
  final double distanceAu;

  /// Heliocentric distance in AU.
  final double helioDistAu;

  /// Estimated visual magnitude.
  final double magnitude;

  const CometPosition({
    required this.raDeg,
    required this.decDeg,
    required this.distanceAu,
    required this.helioDistAu,
    required this.magnitude,
  });
}

// ---------------------------------------------------------------------------
// Catalog aggregate
// ---------------------------------------------------------------------------

/// Bundled catalog of bright asteroids and notable comets.
class MinorBodyCatalog {
  final List<TrackedAsteroid> asteroids;
  final List<CometElements> comets;

  const MinorBodyCatalog({
    required this.asteroids,
    required this.comets,
  });
}
