"""Transient event type definitions shared between backend and app.

Each GCN event type maps to an FCM topic. Users subscribe/unsubscribe to
individual topics from the Flutter app. The backend classifies circulars
by subject line and sends to the matching topic — no pre-filtering.
"""

# GCN event types — the key is the type ID used in FCM data payloads.
GCN_EVENT_TYPES = {
    "grb": {
        "label": "Gamma-Ray Bursts",
        "fcm_topic": "astro_gcn_grb",
        "patterns": [r"\bGRB\b", r"gamma.ray burst"],
    },
    "gw": {
        "label": "Gravitational Waves",
        "fcm_topic": "astro_gcn_gw",
        "patterns": [
            r"\bLVK\b",
            r"\bLIGO\b",
            r"\bVirgo\b",
            r"\bKAGRA\b",
            r"\bGW\d{6}",
        ],
    },
    "neutrino": {
        "label": "Neutrinos",
        "fcm_topic": "astro_gcn_neutrino",
        "patterns": [r"\bIceCube\b", r"\bKM3NeT\b", r"\bneutrino\b"],
    },
    "xray": {
        "label": "X-ray Transients",
        "fcm_topic": "astro_gcn_xray",
        "patterns": [
            r"\bEP\d{6}",
            r"\bMAXI\s",
            r"X.ray transient",
        ],
    },
    "frb": {
        "label": "Fast Radio Bursts",
        "fcm_topic": "astro_gcn_frb",
        "patterns": [r"\bFRB\s?\d", r"fast radio burst"],
    },
    "supernova": {
        "label": "Supernovae",
        "fcm_topic": "astro_gcn_supernova",
        "patterns": [r"\bSN\s?\d{4}", r"\bsupernova\b"],
    },
    "optical": {
        "label": "Optical Transients",
        "fcm_topic": "astro_gcn_optical",
        "patterns": [r"\bAT\s?\d{4}", r"optical (?:counterpart|transient)"],
    },
    "other": {
        "label": "Other Transients",
        "fcm_topic": "astro_gcn_other",
        "patterns": [],  # catch-all for unclassified circulars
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

# TNS (Transient Name Server) event types.
TNS_EVENT_TYPES = {
    "tns_transient": {
        "label": "TNS Transients",
        "fcm_topic": "astro_tns_transient",
    },
}
