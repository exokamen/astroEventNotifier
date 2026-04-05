/// Represents the freshness state of all online-updatable catalogs.
class CatalogFreshness {
  /// When comet elements were last fetched from MPC (or null if never).
  final DateTime? cometsUpdatedAt;

  /// When the ISS TLE was last fetched from CelesTrak (or null if never).
  final DateTime? issTleUpdatedAt;

  /// When the exoplanet catalog was last fetched from NASA Exoplanet Archive.
  final DateTime? exoplanetsUpdatedAt;

  /// The V-magnitude limit used for the most recent exoplanet catalog fetch.
  final double? exoplanetMagLimit;

  /// Number of planets in the most recent exoplanet catalog fetch.
  final int? exoplanetCount;

  const CatalogFreshness({
    this.cometsUpdatedAt,
    this.issTleUpdatedAt,
    this.exoplanetsUpdatedAt,
    this.exoplanetMagLimit,
    this.exoplanetCount,
  });

  /// The oldest update timestamp across all catalogs, or null if none have
  /// ever been updated online.
  DateTime? get oldestUpdate {
    final stamps = [
      cometsUpdatedAt,
      issTleUpdatedAt,
      exoplanetsUpdatedAt,
    ].nonNulls.toList();
    if (stamps.isEmpty) return null;
    stamps.sort();
    return stamps.first;
  }

  /// How many days since the oldest catalog was refreshed, or null if no
  /// catalog has ever been updated.
  int? get oldestStaleDays {
    final oldest = oldestUpdate;
    if (oldest == null) return null;
    return DateTime.now().toUtc().difference(oldest).inDays;
  }

  /// Whether any catalog data is considered stale (> 7 days since last
  /// update, or never updated).
  bool get anyStale {
    final days = oldestStaleDays;
    return days == null || days > 7;
  }

  /// Human-readable summary of the overall freshness, for display in the
  /// settings "Data & Updates" section.
  String get summary {
    final oldest = oldestUpdate;
    if (oldest == null) return 'Never updated';
    final diff = DateTime.now().toUtc().difference(oldest);
    if (diff.inMinutes < 2) return 'Just now';
    if (diff.inHours < 1) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) {
      final h = diff.inHours;
      return '$h ${h == 1 ? 'hour' : 'hours'} ago';
    }
    final d = diff.inDays;
    return '$d ${d == 1 ? 'day' : 'days'} ago';
  }

  /// Per-catalog freshness details for the settings screen.
  List<CatalogDetail> get details => [
        CatalogDetail(
          name: 'Comet elements (MPC)',
          updatedAt: cometsUpdatedAt,
        ),
        CatalogDetail(
          name: 'ISS TLE (CelesTrak)',
          updatedAt: issTleUpdatedAt,
        ),
        CatalogDetail(
          name: exoplanetCount != null
              ? 'Exoplanets (NASA, $exoplanetCount planets, mag < ${exoplanetMagLimit?.toStringAsFixed(1) ?? "?"})'
              : 'Exoplanets (NASA Archive)',
          updatedAt: exoplanetsUpdatedAt,
        ),
      ];
}

/// Detail about a single catalog's freshness.
class CatalogDetail {
  final String name;
  final DateTime? updatedAt;

  const CatalogDetail({required this.name, this.updatedAt});

  String get statusText {
    if (updatedAt == null) return 'Bundled only';
    final diff = DateTime.now().toUtc().difference(updatedAt!);
    if (diff.inMinutes < 2) return 'Just now';
    if (diff.inHours < 1) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}
