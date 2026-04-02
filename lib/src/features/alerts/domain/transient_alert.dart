import 'alert_type.dart';

/// A transient alert received via FCM push notification.
class TransientAlert {
  /// Unique identifier (e.g. "gcn_12345" or "noaa_flare_abc").
  final String id;

  /// Source system: "gcn", "alerce", or "noaa".
  final String source;

  /// The alert type (matches an [AlertType]).
  final AlertType alertType;

  /// Short title (e.g. GCN subject line, flare class).
  final String title;

  /// Detailed body text.
  final String body;

  /// URL to the full report (GCN circular, SWPC page, ALeRCE page).
  final String url;

  /// URL to the generic mission page (e.g. GCN mission overview).
  /// Empty for non-GCN alerts.
  final String missionUrl;

  /// Apparent magnitude, if extracted. Null if unavailable.
  final double? magnitude;

  /// Right ascension in degrees, if available.
  final double? raDeg;

  /// Declination in degrees, if available.
  final double? decDeg;

  /// When the alert was received by the app.
  final DateTime receivedAt;

  /// When the actual event occurred (from the source). Null if unavailable.
  final DateTime? eventTime;

  /// Whether the user has read/viewed this alert.
  final bool read;

  /// Whether the user has favorited this alert.
  final bool favorited;

  const TransientAlert({
    required this.id,
    required this.source,
    required this.alertType,
    required this.title,
    required this.body,
    required this.url,
    this.missionUrl = '',
    this.magnitude,
    this.raDeg,
    this.decDeg,
    required this.receivedAt,
    this.eventTime,
    this.read = false,
    this.favorited = false,
  });

  TransientAlert copyWith({bool? read, bool? favorited}) {
    return TransientAlert(
      id: id,
      source: source,
      alertType: alertType,
      title: title,
      body: body,
      url: url,
      missionUrl: missionUrl,
      magnitude: magnitude,
      raDeg: raDeg,
      decDeg: decDeg,
      receivedAt: receivedAt,
      eventTime: eventTime,
      read: read ?? this.read,
      favorited: favorited ?? this.favorited,
    );
  }

  /// Parse from an FCM data payload.
  factory TransientAlert.fromFcmData(Map<String, dynamic> data) {
    final source = data['source'] as String? ?? '';
    final eventType = data['event_type'] as String? ?? '';
    final alertType =
        AlertType.fromEventType(eventType, source) ?? AlertType.grb;

    // Build a unique ID
    String id;
    if (source == 'gcn') {
      id = 'gcn_${data['notice_id'] ?? DateTime.now().millisecondsSinceEpoch}';
    } else if (source == 'alerce') {
      id = 'alerce_${data['alerce_oid'] ?? DateTime.now().millisecondsSinceEpoch}';
    } else if (source == 'noaa') {
      // Use stable payload fields for deduplication.
      final flareId = data['flare_id'] as String?;
      final eventTimeStr = data['event_time'] as String?;
      final stableKey = flareId ?? eventTimeStr ?? '${DateTime.now().millisecondsSinceEpoch}';
      id = 'noaa_${eventType}_$stableKey';
    } else {
      id = 'alert_${DateTime.now().millisecondsSinceEpoch}';
    }

    // Build title
    String title;
    final subject = data['subject'];
    final flareClass = data['flare_class'];
    final name = data['name'];
    if (subject is String && subject.isNotEmpty) {
      title = subject;
    } else if (flareClass is String && flareClass.isNotEmpty) {
      title = 'Solar Flare: $flareClass-class';
    } else if (name is String && name.isNotEmpty) {
      title = name;
    } else if (data.containsKey('kp_index')) {
      title = 'Geomagnetic Storm: Kp ${data['kp_index']}';
    } else {
      title = 'Transient Alert';
    }

    // Build body
    final parts = <String>[];
    final mag = data['magnitude'];
    if (mag != null && mag.toString().isNotEmpty) {
      parts.add('Mag $mag');
    }
    final ra = data['ra'];
    final dec = data['dec'];
    if (ra != null &&
        ra.toString().isNotEmpty &&
        dec != null &&
        dec.toString().isNotEmpty) {
      parts.add('RA $ra° Dec $dec°');
    }
    final body = parts.isNotEmpty ? parts.join(' · ') : 'Tap for details';

    return TransientAlert(
      id: id,
      source: source,
      alertType: alertType,
      title: title,
      body: body,
      url: data['url'] as String? ?? '',
      missionUrl: data['mission_url'] as String? ?? '',
      magnitude: _parseDouble(mag),
      raDeg: _parseDouble(ra),
      decDeg: _parseDouble(dec),
      receivedAt: DateTime.now().toUtc(),
      eventTime: _parseDateTime(data['event_time']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'source': source,
        'alertType': alertType.name,
        'title': title,
        'body': body,
        'url': url,
        if (missionUrl.isNotEmpty) 'missionUrl': missionUrl,
        if (magnitude != null) 'magnitude': magnitude,
        if (raDeg != null) 'raDeg': raDeg,
        if (decDeg != null) 'decDeg': decDeg,
        'receivedAt': receivedAt.toIso8601String(),
        if (eventTime != null) 'eventTime': eventTime!.toIso8601String(),
        'read': read,
        'favorited': favorited,
      };

  factory TransientAlert.fromJson(Map<String, dynamic> json) {
    return TransientAlert(
      id: json['id'] as String? ?? '',
      source: json['source'] as String? ?? '',
      alertType: AlertType.values.firstWhere(
        (t) => t.name == json['alertType'],
        orElse: () => AlertType.grb,
      ),
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      url: json['url'] as String? ?? '',
      missionUrl: json['missionUrl'] as String? ?? '',
      magnitude: (json['magnitude'] as num?)?.toDouble(),
      raDeg: (json['raDeg'] as num?)?.toDouble(),
      decDeg: (json['decDeg'] as num?)?.toDouble(),
      receivedAt: DateTime.tryParse(json['receivedAt'] as String? ?? '') ??
          DateTime.now().toUtc(),
      eventTime: json['eventTime'] != null
          ? DateTime.tryParse(json['eventTime'].toString())
          : null,
      read: (json['read'] as bool?) ?? false,
      favorited: (json['favorited'] as bool?) ?? false,
    );
  }

  static double? _parseDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    if (value is String && value.isNotEmpty) return double.tryParse(value);
    return null;
  }

  static DateTime? _parseDateTime(dynamic value) {
    if (value == null) return null;
    if (value is String && value.isNotEmpty) return DateTime.tryParse(value);
    return null;
  }
}
