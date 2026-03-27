/// Observability quality score for an astronomical event.
///
/// Each sub-score contributes to a 0–100 total:
/// - **altitude** (0–40): higher = better
/// - **moon** (0–30): less Moon interference = better
/// - **twilight** (0–20): darker sky = better
/// - **cloud** (0–10): clearer sky = better
class ObservabilityScore {
  final double altitudeScore;
  final double moonScore;
  final double twilightScore;
  final double cloudScore;

  const ObservabilityScore({
    required this.altitudeScore,
    required this.moonScore,
    required this.twilightScore,
    required this.cloudScore,
  });

  const ObservabilityScore.zero()
      : altitudeScore = 0,
        moonScore = 0,
        twilightScore = 0,
        cloudScore = 0;

  /// Overall score 0–100.
  /// When cloud cover data is available and the sky is overcast (cloudScore == 0),
  /// the total is forced to 0 — clouds block everything.
  double get total {
    final raw = altitudeScore + moonScore + twilightScore + cloudScore;
    // cloudScore == 0 means 100% overcast → nothing is observable.
    // cloudScore == 5 means no weather data (neutral) → don't penalise.
    if (cloudScore == 0) return 0;
    return raw;
  }

  /// 0.5–5.0 star rating with half-star granularity.
  double get starRating {
    final t = total;
    // Map 0–100 → 0.5–5.0, rounded to nearest 0.5.
    final raw = (t / 100 * 5).clamp(0.0, 5.0);
    return (raw * 2).roundToDouble() / 2; // snap to 0.5 steps
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ObservabilityScore &&
          altitudeScore == other.altitudeScore &&
          moonScore == other.moonScore &&
          twilightScore == other.twilightScore &&
          cloudScore == other.cloudScore;

  @override
  int get hashCode => Object.hash(altitudeScore, moonScore, twilightScore, cloudScore);

  @override
  String toString() =>
      'ObservabilityScore(alt=$altitudeScore, moon=$moonScore, '
      'twilight=$twilightScore, cloud=$cloudScore, total=$total, '
      'starRating=${starRating.toStringAsFixed(1)}★)';
}
