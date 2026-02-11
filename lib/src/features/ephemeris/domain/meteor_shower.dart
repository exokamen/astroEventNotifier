/// Model for a meteor shower loaded from the bundled JSON calendar.
class MeteorShower {
  final String name;
  final int peakMonth;
  final int peakDay;
  final int startMonth;
  final int startDay;
  final int endMonth;
  final int endDay;
  final int zhr;
  final double speed; // km/s
  final double radiantRA; // degrees
  final double radiantDec; // degrees
  final String parentBody;

  const MeteorShower({
    required this.name,
    required this.peakMonth,
    required this.peakDay,
    required this.startMonth,
    required this.startDay,
    required this.endMonth,
    required this.endDay,
    required this.zhr,
    required this.speed,
    required this.radiantRA,
    required this.radiantDec,
    required this.parentBody,
  });

  factory MeteorShower.fromJson(Map<String, dynamic> json) {
    return MeteorShower(
      name: json['name'] as String,
      peakMonth: json['peakMonth'] as int,
      peakDay: json['peakDay'] as int,
      startMonth: json['startMonth'] as int,
      startDay: json['startDay'] as int,
      endMonth: json['endMonth'] as int,
      endDay: json['endDay'] as int,
      zhr: json['zhr'] as int,
      speed: (json['speed'] as num).toDouble(),
      radiantRA: (json['radiantRA'] as num).toDouble(),
      radiantDec: (json['radiantDec'] as num).toDouble(),
      parentBody: json['parentBody'] as String,
    );
  }

  /// Peak date in the given year.
  DateTime peakDateUtc(int year) => DateTime.utc(year, peakMonth, peakDay);

  /// Activity start date in the given year.
  DateTime startDateUtc(int year) => DateTime.utc(year, startMonth, startDay);

  /// Activity end date in the given year.
  DateTime endDateUtc(int year) => DateTime.utc(year, endMonth, endDay);
}
