/// A constellation stick-figure definition: a name and a list of
/// line segments connecting stars by Hipparcos ID.
class ConstellationLines {
  final String abbreviation;
  final List<List<int>> segments; // each segment is [hip1, hip2]

  const ConstellationLines({
    required this.abbreviation,
    required this.segments,
  });

  factory ConstellationLines.fromJson(Map<String, dynamic> j) {
    final segs = (j['segments'] as List)
        .map((s) => (s as List).map((e) => (e as num).toInt()).toList())
        .toList();
    return ConstellationLines(
      abbreviation: j['con'] as String,
      segments: segs,
    );
  }
}
