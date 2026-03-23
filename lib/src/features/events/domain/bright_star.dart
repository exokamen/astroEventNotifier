/// A bright star from the Hipparcos catalogue used as a
/// background reference in finder charts.
class BrightStar {
  final int hip;
  final String name;
  final double ra; // J2000 degrees
  final double dec; // J2000 degrees
  final double vmag;

  const BrightStar({
    required this.hip,
    required this.name,
    required this.ra,
    required this.dec,
    required this.vmag,
  });

  factory BrightStar.fromJson(Map<String, dynamic> j) => BrightStar(
        hip: j['hip'] as int,
        name: (j['name'] as String?) ?? '',
        ra: (j['ra'] as num).toDouble(),
        dec: (j['dec'] as num).toDouble(),
        vmag: (j['vmag'] as num).toDouble(),
      );
}
