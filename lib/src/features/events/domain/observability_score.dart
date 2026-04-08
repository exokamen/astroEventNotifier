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

  /// Whether cloud-cover data was available.
  bool get hasWeather => cloudScore >= 0;

  /// Overall score 0–100.
  /// When weather is unavailable (`cloudScore == -1`), the total is computed
  /// from altitude + moon + twilight (out of 90) and scaled to 0–100.
  /// When the sky is fully overcast (`cloudScore == 0`), altitude is 0
  /// (below horizon), or dark sky score is 0 (daylight), the total is 0.
  double get total {
    if (altitudeScore == 0) return 0; // object below horizon / not visible
    if (twilightScore == 0) return 0; // full daylight
    if (!hasWeather) {
      // No weather data — score out of 90 then scale to 100.
      final raw = altitudeScore + moonScore + twilightScore;
      return (raw / 90 * 100).roundToDouble();
    }
    if (cloudScore == 0) return 0; // 100% overcast
    return altitudeScore + moonScore + twilightScore + cloudScore;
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
