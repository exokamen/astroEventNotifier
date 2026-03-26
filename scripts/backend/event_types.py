"""Transient event type definitions shared between backend and app.

Each GCN event type maps to an FCM topic. Users subscribe/unsubscribe to
individual topics from the Flutter app. The backend classifies GCN Notices
by Kafka topic name and sends to the matching FCM topic — no pre-filtering.
"""

# GCN event types — the key is the type ID used in FCM data payloads.
# Classification is done by Kafka topic name in poll_gcn.py.
GCN_EVENT_TYPES = {
    "grb": {
        "label": "Gamma-Ray Bursts",
        "fcm_topic": "astro_gcn_grb",
    },
    "gw": {
        "label": "Gravitational Waves",
        "fcm_topic": "astro_gcn_gw",
    },
    "neutrino": {
        "label": "Neutrinos",
        "fcm_topic": "astro_gcn_neutrino",
    },
    "xray": {
        "label": "X-ray Transients",
        "fcm_topic": "astro_gcn_xray",
    },
    "frb": {
        "label": "Fast Radio Bursts",
        "fcm_topic": "astro_gcn_frb",
    },
    "supernova": {
        "label": "Supernovae",
        "fcm_topic": "astro_gcn_supernova",
    },
    "optical": {
        "label": "Optical Transients",
        "fcm_topic": "astro_gcn_optical",
    },
    "other": {
        "label": "Other Transients",
        "fcm_topic": "astro_gcn_other",
    },
}

# NOAA space-weather event types.
NOAA_EVENT_TYPES = {
    "solar_flare": {
        "label": "Solar Flares",
        "fcm_topic": "astro_noaa_solar_flare",
    },
    "geomagnetic": {
        "label": "Geomagnetic Storms",
        "fcm_topic": "astro_noaa_geomagnetic",
    },
}

# ALeRCE broker event types (ML-classified ZTF transients).
ALERCE_EVENT_TYPES = {
    "supernova": {
        "label": "Supernovae (ALeRCE)",
        "fcm_topic": "astro_alerce_supernova",
    },
    "nova": {
        "label": "Novae (ALeRCE)",
        "fcm_topic": "astro_alerce_nova",
    },
}
