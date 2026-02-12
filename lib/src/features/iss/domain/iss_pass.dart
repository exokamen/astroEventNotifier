/// A single visible ISS pass over the observer's location.
class IssPass {
  final DateTime startUtc;
  final DateTime endUtc;
  final DateTime maxUtc;
  final double maxElevationDeg;
  final double maxAzimuthDeg;

  const IssPass({
    required this.startUtc,
    required this.endUtc,
    required this.maxUtc,
    required this.maxElevationDeg,
    required this.maxAzimuthDeg,
  });

  Duration get duration => endUtc.difference(startUtc);
}
