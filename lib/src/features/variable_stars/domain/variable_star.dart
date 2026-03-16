/// Domain model for a periodic variable star from the GCVS catalog.
class VariableStar {
  /// GCVS designation (e.g. "omi Cet", "bet Per", "R Leo").
  final String name;

  /// Common / popular name if any (e.g. "Mira", "Algol").
  final String? common;

  /// Constellation abbreviation from VSX enrichment (e.g. "Cet").
  final String? constellation;

  /// GCVS variability type code (e.g. "M", "EA", "DCEP").
  final String type;

  /// Human-readable type label (e.g. "Mira", "Eclipsing (Algol)").
  final String typeLabel;

  /// Period in days.
  final double periodDays;

  /// Reference epoch in JD (UTC).
  final double epochJd;

  /// Whether the epoch represents maximum brightness (`max`) or
  /// minimum/eclipse (`min`).
  final String epochType;

  /// Maximum brightness (smallest magnitude number) in the given band.
  final double maxMag;

  /// Minimum brightness (largest magnitude number), if known.
  final double? minMag;

  /// Photometric band of the magnitude values (usually "V").
  final String band;

  /// Spectral type, if known.
  final String? spectralType;

  /// Right ascension in degrees (J2000).
  final double raDeg;

  /// Declination in degrees (J2000).
  final double decDeg;

  /// Optional note (e.g. for SRB approximate predictions).
  final String? note;

  const VariableStar({
    required this.name,
    this.common,
    this.constellation,
    required this.type,
    required this.typeLabel,
    required this.periodDays,
    required this.epochJd,
    required this.epochType,
    required this.maxMag,
    this.minMag,
    required this.band,
    this.spectralType,
    required this.raDeg,
    required this.decDeg,
    this.note,
  });

  /// The display name — prefer common name if available, otherwise GCVS name.
  String get displayName => common ?? name;

  /// Whether this is an eclipsing type (epoch = primary minimum).
  bool get isEclipsing => epochType == 'min';

  factory VariableStar.fromJson(Map<String, dynamic> json) {
    return VariableStar(
      name: json['name'] as String,
      common: json['common'] as String?,
      constellation: json['con'] as String?,
      type: json['type'] as String,
      typeLabel: json['typeLabel'] as String,
      periodDays: (json['per'] as num).toDouble(),
      epochJd: (json['epoch'] as num).toDouble(),
      epochType: json['epochType'] as String? ?? 'max',
      maxMag: (json['maxMag'] as num).toDouble(),
      minMag: (json['minMag'] as num?)?.toDouble(),
      band: json['band'] as String? ?? 'V',
      spectralType: json['sp'] as String?,
      raDeg: (json['ra'] as num).toDouble(),
      decDeg: (json['dec'] as num).toDouble(),
      note: json['note'] as String?,
    );
  }
}
