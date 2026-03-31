/// A constellation stick-figure definition: a name and a list of
/// polylines given as RA/Dec coordinate chains (degrees).
class ConstellationLines {
  final String abbreviation;

  /// Each element is a polyline: a list of [ra, dec] points (degrees).
  final List<List<List<double>>> lines;

  const ConstellationLines({
    required this.abbreviation,
    required this.lines,
  });

  factory ConstellationLines.fromJson(Map<String, dynamic> j) {
    final lines = (j['lines'] as List)
        .map((polyline) => (polyline as List)
            .map((pt) =>
                (pt as List).map((e) => (e as num).toDouble()).toList())
            .toList())
        .toList();
    return ConstellationLines(
      abbreviation: j['con'] as String,
      lines: lines,
    );
  }
}
