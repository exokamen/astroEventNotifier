/// Types of transient alerts the user can subscribe to.
///
/// Each type maps to an FCM topic. The backend classifies events by type
/// and sends to the matching topic — no pre-filtering. Users subscribe /
/// unsubscribe in the Flutter app; FCM handles delivery.
enum AlertType {
  // GCN event types
  grb('Gamma-Ray Bursts', 'astro_gcn_grb'),
  gw('Gravitational Waves', 'astro_gcn_gw'),
  neutrino('Neutrinos', 'astro_gcn_neutrino'),
  xray('X-ray Transients', 'astro_gcn_xray'),
  frb('Fast Radio Bursts', 'astro_gcn_frb'),
  supernova('Supernovae', 'astro_gcn_supernova'),
  optical('Optical Transients', 'astro_gcn_optical'),
  gcnOther('Other GCN Transients', 'astro_gcn_other'),

  // NOAA space-weather
  solarFlare('Solar Flares', 'astro_noaa_solar_flare'),
  geomagnetic('Geomagnetic Storms', 'astro_noaa_geomagnetic'),

  // ALeRCE (ML-classified ZTF transients)
  alerceSn('Supernovae (ALeRCE)', 'astro_alerce_supernova'),
  alerceNova('Novae (ALeRCE)', 'astro_alerce_nova');

  final String displayName;
  final String fcmTopic;

  const AlertType(this.displayName, this.fcmTopic);

  /// Look up an [AlertType] by its FCM topic name.
  static AlertType? fromTopic(String topic) {
    for (final t in values) {
      if (t.fcmTopic == topic) return t;
    }
    return null;
  }

  /// Look up an [AlertType] by the backend event_type key (e.g. "grb").
  static AlertType? fromEventType(String eventType, String source) {
    switch (source) {
      case 'gcn':
        return values.where((t) => t.fcmTopic == 'astro_gcn_$eventType').firstOrNull;
      case 'noaa':
        return values.where((t) => t.fcmTopic == 'astro_noaa_$eventType').firstOrNull;
      case 'alerce':
        return values.where((t) => t.fcmTopic == 'astro_alerce_$eventType').firstOrNull;
    }
    return null;
  }
}
