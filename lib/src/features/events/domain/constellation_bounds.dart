/// A constellation boundary definition: an abbreviation and a list of
/// closed polygon rings given as RA/Dec coordinate chains (degrees).
class ConstellationBounds {
  final String abbreviation;

  /// Each element is a closed ring: a list of [ra, dec] points (degrees).
  final List<List<List<double>>> rings;

  const ConstellationBounds({
    required this.abbreviation,
    required this.rings,
  });

  factory ConstellationBounds.fromJson(Map<String, dynamic> j) {
    final rings = (j['rings'] as List)
        .map((ring) => (ring as List)
            .map((pt) =>
                (pt as List).map((e) => (e as num).toDouble()).toList())
            .toList())
        .toList();
    return ConstellationBounds(
      abbreviation: j['con'] as String,
      rings: rings,
    );
  }
}
