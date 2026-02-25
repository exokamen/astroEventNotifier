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
// Element-based asteroid (Keplerian orbit)
// ---------------------------------------------------------------------------

/// Keplerian orbital elements for an asteroid not covered by Swiss Ephemeris.
///
/// The orbit is propagated analytically using mean anomaly at [epochJd].
class AsteroidElements {
  final String name;
  final int mpcNumber;
  final String description;

  /// Whether this object is classified as a Near-Earth Object.
  final bool isNeo;

  /// Julian Day of the osculating elements epoch.
  final double epochJd;

  /// Semi-major axis in AU.
  final double semiMajorAxis;

  /// Orbital eccentricity.
  final double eccentricity;

  /// Inclination in degrees (J2000 ecliptic).
  final double inclination;

  /// Longitude of the ascending node in degrees (J2000 ecliptic).
  final double ascNode;

  /// Argument of perihelion in degrees.
  final double argPerihelion;

  /// Mean anomaly at [epochJd] in degrees.
  final double meanAnomalyDeg;

  /// Absolute magnitude (H).
  final double absoluteMag;

  /// Slope parameter (G); default 0.15.
  final double slopeParam;

  const AsteroidElements({
    required this.name,
    required this.mpcNumber,
    required this.description,
    required this.isNeo,
    required this.epochJd,
    required this.semiMajorAxis,
    required this.eccentricity,
    required this.inclination,
    required this.ascNode,
    required this.argPerihelion,
    required this.meanAnomalyDeg,
    required this.absoluteMag,
    required this.slopeParam,
  });

  factory AsteroidElements.fromJson(Map<String, dynamic> json) {
    return AsteroidElements(
      name: json['name'] as String,
      mpcNumber: json['mpcNumber'] as int,
      description: (json['description'] as String?) ?? '',
      isNeo: (json['isNeo'] as bool?) ?? false,
      epochJd: (json['epochJd'] as num).toDouble(),
      semiMajorAxis: (json['semiMajorAxis'] as num).toDouble(),
      eccentricity: (json['eccentricity'] as num).toDouble(),
      inclination: (json['inclination'] as num).toDouble(),
      ascNode: (json['ascNode'] as num).toDouble(),
      argPerihelion: (json['argPerihelion'] as num).toDouble(),
      meanAnomalyDeg: (json['meanAnomalyDeg'] as num).toDouble(),
      absoluteMag: (json['absoluteMag'] as num).toDouble(),
      slopeParam: (json['slopeParam'] as num).toDouble(),
    );
  }
}

// ---------------------------------------------------------------------------
// Computed asteroid position (element-based)
// ---------------------------------------------------------------------------

/// Geocentric equatorial position of an element-based asteroid at a given
/// instant.
class AsteroidPosition {
  /// Right ascension in degrees [0, 360).
  final double raDeg;

  /// Declination in degrees [-90, 90].
  final double decDeg;

  /// Geocentric distance in AU.
  final double distanceAu;

  /// Heliocentric distance in AU.
  final double helioDistAu;

  /// Estimated visual magnitude (H-G system).
  final double magnitude;

  const AsteroidPosition({
    required this.raDeg,
    required this.decDeg,
    required this.distanceAu,
    required this.helioDistAu,
    required this.magnitude,
  });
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
  /// Asteroids with Swiss Ephemeris data (1-4: Ceres, Pallas, Juno, Vesta).
  final List<TrackedAsteroid> asteroids;

  /// Additional asteroids and NEOs computed from Keplerian elements.
  final List<AsteroidElements> elementAsteroids;

  final List<CometElements> comets;

  const MinorBodyCatalog({
    required this.asteroids,
    this.elementAsteroids = const [],
    required this.comets,
  });
}
