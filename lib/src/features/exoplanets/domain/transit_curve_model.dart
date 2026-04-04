import 'dart:math';

/// Transit light-curve model using uniform-source occultation geometry with
/// linear limb-darkening correction (small-planet approximation).
///
/// This avoids the edge-case pitfalls of the full Mandel & Agol (2002)
/// elliptic-integral formulas by using:
///   1. Exact geometric overlap area for two circles (uniform source).
///   2. Linear limb-darkening weighting at the planet's projected position
///      (accurate to O(p²) for p = Rp/Rs ≪ 1, covering all known
///      transiting exoplanets).
///
/// References:
///   Mandel & Agol (2002), ApJ 580, L171 (geometry)
///   Claret & Bloemen (2011), A&A 529, A75 (limb-darkening tables)
class TransitCurveModel {
  /// Planet-to-star radius ratio (Rp/Rs).
  final double rpRs;

  /// Scaled semi-major axis (a/Rs).
  final double aRs;

  /// Orbital inclination in radians.
  final double incRad;

  /// Linear limb-darkening coefficient.
  final double u;

  /// Orbital period in days.
  final double periodDays;

  /// Eccentricity (0 for circular).
  final double eccentricity;

  /// Argument of periastron in radians.
  final double omegaRad;

  TransitCurveModel({
    required this.rpRs,
    required this.aRs,
    required this.incRad,
    required this.u,
    required this.periodDays,
    this.eccentricity = 0.0,
    this.omegaRad = 0.0,
  });

  /// Construct from physical parameters.
  factory TransitCurveModel.fromPhysical({
    required double planetRadiusRjup,
    required double starRadiusRsun,
    required double inclinationDeg,
    required double semiMajorAxisAu,
    required double periodDays,
    double? starTeffK,
    double ecc = 0.0,
    double? omegaDeg,
    double? impactParameter,
  }) {
    // 1 R_Jup = 0.10045 R_Sun;  1 AU = 215.032 R_Sun
    final rpRs = (planetRadiusRjup * _rJupInRSun) / starRadiusRsun;
    final aRs = (semiMajorAxisAu * _auInRSun) / starRadiusRsun;
    final omegaRad = (omegaDeg ?? 90.0) * pi / 180.0;
    final uLd = limbDarkeningFromTeff(starTeffK ?? 5800.0);

    // Derive inclination.  If a catalog impact parameter is available, use
    // it (b = aRs·cos i  →  i = acos(b/aRs)).  Otherwise use the catalog
    // inclination, but clamp the effective impact parameter to ensure the
    // geometry produces a transit (the planet *is* confirmed transiting).
    double incRad;
    if (impactParameter != null && aRs > 0) {
      final bClamped = impactParameter.clamp(0.0, 1.0 + rpRs - 0.01);
      incRad = acos((bClamped / aRs).clamp(-1.0, 1.0));
    } else {
      incRad = inclinationDeg * pi / 180.0;
      final b = aRs * cos(incRad);
      if (b > 1.0 + rpRs) {
        // Catalog inclination is inconsistent with transiting geometry.
        // Clamp to a near-grazing transit.
        incRad = acos(((1.0 + rpRs - 0.01) / aRs).clamp(0.0, 1.0));
      }
    }

    return TransitCurveModel(
      rpRs: rpRs,
      aRs: aRs,
      incRad: incRad,
      u: uLd,
      periodDays: periodDays,
      eccentricity: ecc,
      omegaRad: omegaRad,
    );
  }

  // ---------------------------------------------------------------------------
  // Constants
  // ---------------------------------------------------------------------------
  static const double _rJupInRSun = 0.10045;
  static const double _auInRSun = 215.032;

  /// Whether the derived parameters are physically plausible for rendering.
  bool get isValid => rpRs > 0 && rpRs < 0.5 && aRs > 1.5;

  // ---------------------------------------------------------------------------
  // Linear limb-darkening lookup (V-band)
  // From Claret & Bloemen (2011), A&A 529, A75 — solar metallicity, log g ≈ 4.5
  // ---------------------------------------------------------------------------

  /// Returns the linear limb-darkening coefficient u for a given Teff.
  /// I(μ) = 1 − u(1 − μ)  where μ = cos(θ).
  static double limbDarkeningFromTeff(double teff) {
    const table = <(double, double)>[
      // (Teff, u)
      (3500, 0.85),
      (4000, 0.80),
      (4500, 0.74),
      (5000, 0.68),
      (5500, 0.62),
      (5800, 0.60), // Solar
      (6000, 0.57),
      (6500, 0.50),
      (7000, 0.45),
      (7500, 0.40),
      (8000, 0.36),
    ];

    if (teff <= table.first.$1) return table.first.$2;
    if (teff >= table.last.$1) return table.last.$2;

    for (int i = 0; i < table.length - 1; i++) {
      final (t0, u0) = table[i];
      final (t1, u1) = table[i + 1];
      if (teff >= t0 && teff <= t1) {
        final frac = (teff - t0) / (t1 - t0);
        return u0 + frac * (u1 - u0);
      }
    }
    return 0.60; // solar fallback
  }

  // ---------------------------------------------------------------------------
  // Transit depth & duration
  // ---------------------------------------------------------------------------

  double get transitDepthFraction => rpRs * rpRs;
  double get transitDepthPpm => transitDepthFraction * 1e6;

  /// Approximate total transit duration (T14) in hours.
  double get transitDurationHours {
    final b = aRs * cos(incRad);
    final arg = (1.0 + rpRs) * (1.0 + rpRs) - b * b;
    if (arg <= 0) return 0.0;
    final sinArg = sqrt(arg) / aRs;
    if (sinArg >= 1.0) return periodDays * 24.0 / 2.0;
    final eccFactor = sqrt(1.0 - eccentricity * eccentricity);
    return (periodDays * 24.0 / pi) * asin(sinArg) / eccFactor;
  }

  // ---------------------------------------------------------------------------
  // Light-curve computation
  // ---------------------------------------------------------------------------

  /// Compute the transit light curve as (hoursFromMid, relativeFlux) points.
  List<(double, double)> computeCurve({
    int nPoints = 500,
    double? windowHours,
  }) {
    final dur = transitDurationHours;
    final halfWindow = (windowHours ?? (dur * 3.0).clamp(1.0, 24.0)) / 2.0;

    final result = <(double, double)>[];
    for (int i = 0; i < nPoints; i++) {
      final t = -halfWindow + 2.0 * halfWindow * i / (nPoints - 1);
      final z = _projectedSeparation(t / 24.0);
      final flux = _flux(z);
      result.add((t, flux));
    }
    return result;
  }

  /// Relative flux at projected separation z, using geometric overlap area
  /// with linear limb-darkening correction.
  double _flux(double z) {
    final p = rpRs;
    if (z >= 1.0 + p) return 1.0; // no overlap

    // Geometric overlap area divided by π (uniform-source occultation).
    final area = _overlapArea(z, p);

    // Linear LD intensity at the planet's projected position on the stellar
    // disk: I(z) = 1 − u(1 − μ) where μ = √(1 − z²) for z < 1.
    // Normalisation: ⟨I⟩ = 1 − u/3.
    //
    // For z >= 1 (planet partially off the limb), use the limb intensity.
    double intensity;
    if (z < 1.0) {
      final mu = sqrt(1.0 - z * z);
      intensity = (1.0 - u * (1.0 - mu)) / (1.0 - u / 3.0);
    } else {
      intensity = (1.0 - u) / (1.0 - u / 3.0);
    }

    return (1.0 - area * intensity).clamp(0.0, 1.0);
  }

  /// Area of overlap between a circle of radius [p] at distance [z] from the
  /// centre of a unit circle, divided by π.
  static double _overlapArea(double z, double p) {
    if (z >= 1.0 + p) return 0.0;
    if (z <= p - 1.0) return 1.0; // planet larger than star
    if (z <= 1.0 - p) return p * p; // planet fully on disk

    // Partial overlap — intersection area of two circles.
    final z2 = z * z;
    final p2 = p * p;
    final k0 = acos(((p2 + z2 - 1.0) / (2.0 * p * z)).clamp(-1.0, 1.0));
    final k1 = acos(((1.0 - p2 + z2) / (2.0 * z)).clamp(-1.0, 1.0));
    final arg = 4.0 * z2 - (1.0 + z2 - p2) * (1.0 + z2 - p2);
    return (p2 * k0 + k1 - 0.5 * sqrt(max(0.0, arg))) / pi;
  }

  // ---------------------------------------------------------------------------
  // Orbital geometry
  // ---------------------------------------------------------------------------

  /// Projected star–planet separation in units of Rs at time offset [dtDays]
  /// from mid-transit.
  double _projectedSeparation(double dtDays) {
    final dPhase = 2.0 * pi * dtDays / periodDays;

    if (eccentricity < 1e-6) {
      // Circular orbit: transit at phase=0 by convention.
      final x = aRs * sin(dPhase);
      final y = -aRs * cos(dPhase) * cos(incRad);
      return sqrt(x * x + y * y);
    }

    // Eccentric orbit.
    // At mid-transit (inferior conjunction) the true anomaly is
    //   ν_tr = π/2 − ω.
    // Convert to the mean anomaly M_tr so we can offset from it.
    final nuTr = pi / 2.0 - omegaRad;
    final tanHalfETr = sqrt((1.0 - eccentricity) / (1.0 + eccentricity)) *
        tan(nuTr / 2.0);
    final eTr = 2.0 * atan(tanHalfETr);
    final mTr = eTr - eccentricity * sin(eTr);

    // Mean anomaly at time dtDays from mid-transit.
    final M = mTr + dPhase;
    final ecAnom = _solveKepler(M, eccentricity);
    final tanHalfTrue =
        sqrt((1.0 + eccentricity) / (1.0 - eccentricity)) *
            tan(ecAnom / 2.0);
    final trueAnomaly = 2.0 * atan(tanHalfTrue);

    final rOverA = (1.0 - eccentricity * eccentricity) /
        (1.0 + eccentricity * cos(trueAnomaly));
    final rOverRs = rOverA * aRs;

    final f = trueAnomaly + omegaRad - pi / 2.0;
    final x = rOverRs * sin(f);
    final y = -rOverRs * cos(f) * cos(incRad);
    return sqrt(x * x + y * y);
  }

  static double _solveKepler(double M, double e) {
    double E = M;
    for (int i = 0; i < 30; i++) {
      final dE = (E - e * sin(E) - M) / (1.0 - e * cos(E));
      E -= dE;
      if (dE.abs() < 1e-12) break;
    }
    return E;
  }
}
