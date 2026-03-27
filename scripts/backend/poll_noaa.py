"""Poll NOAA SWPC for solar flare and geomagnetic storm alerts.

Uses public JSON feeds — no API key needed.
"""

import logging
from typing import Optional

import requests

from event_types import NOAA_EVENT_TYPES

logger = logging.getLogger(__name__)

# NOAA SWPC public JSON endpoints.
FLARE_URL = (
    "https://services.swpc.noaa.gov/json/goes/primary/xray-flares-latest.json"
)
KP_URL = (
    "https://services.swpc.noaa.gov/products/noaa-planetary-k-index.json"
)


def poll_noaa(
    last_flare_ids: list[str],
    last_kp_timestamp: str,
) -> tuple[list[dict], list[str], str]:
    """Poll NOAA for new space-weather events.

    Returns ``(alerts, new_flare_ids, new_kp_timestamp)``.
    All events are returned — no class or Kp filtering.
    """
    alerts: list[dict] = []
    new_flare_ids = list(last_flare_ids)
    new_kp_ts = last_kp_timestamp

    # --- Solar flares ---
    flare_alerts, new_flare_ids = _poll_flares(last_flare_ids)
    alerts.extend(flare_alerts)

    # --- Geomagnetic storms (Kp index) ---
    kp_alerts, new_kp_ts = _poll_kp(last_kp_timestamp)
    alerts.extend(kp_alerts)

    return alerts, new_flare_ids, new_kp_ts


def _poll_flares(last_ids: list[str]) -> tuple[list[dict], list[str]]:
    """Fetch recent X-ray flares from GOES."""
    try:
        resp = requests.get(
            FLARE_URL,
            headers={"User-Agent": "StarGAZER-Backend/1.0"},
            timeout=15,
        )
        resp.raise_for_status()
        flares = resp.json()
    except (requests.RequestException, ValueError) as exc:
        logger.error("NOAA flare fetch failed: %s", exc)
        return [], list(last_ids)

    if not isinstance(flares, list):
        return [], list(last_ids)

    topic = NOAA_EVENT_TYPES["solar_flare"]["fcm_topic"]
    alerts: list[dict] = []
    seen_ids = set(last_ids)
    new_ids: list[str] = []
    first_run = len(last_ids) == 0

    for flare in flares:
        flare_id = _flare_id(flare)
        if not flare_id:
            continue
        new_ids.append(flare_id)
        if flare_id in seen_ids:
            continue

        flare_class = flare.get("max_class", flare.get("current_class", ""))
        begin = flare.get("begin_time", "")
        max_time = flare.get("max_time", "")

        alert = {
            "source": "noaa",
            "event_type": "solar_flare",
            "fcm_topic": topic,
            "flare_id": flare_id,
            "flare_class": flare_class,
            "begin_time": begin,
            "max_time": max_time,
            "event_time": begin,
            "magnitude": "",
            "ra": "",
            "dec": "",
            "url": "https://www.swpc.noaa.gov/products/goes-x-ray-flux",
        }
        alerts.append(alert)
        logger.info("NOAA flare %s class=%s", flare_id, flare_class)

    # First run: only send the most recent alert; save all IDs as seen.
    if first_run and len(alerts) > 1:
        alerts = alerts[-1:]

    # Keep the most recent 50 IDs to bound state size.
    return alerts, new_ids[-50:]


def _flare_id(flare: dict) -> Optional[str]:
    """Build a unique ID for a flare event."""
    begin = flare.get("begin_time", "")
    cls = flare.get("max_class", flare.get("current_class", ""))
    if begin:
        return f"{begin}_{cls}"
    return None


def _poll_kp(last_timestamp: str) -> tuple[list[dict], str]:
    """Fetch the most recent planetary Kp index readings."""
    try:
        resp = requests.get(
            KP_URL,
            headers={"User-Agent": "StarGAZER-Backend/1.0"},
            timeout=15,
        )
        resp.raise_for_status()
        rows = resp.json()
    except (requests.RequestException, ValueError) as exc:
        logger.error("NOAA Kp fetch failed: %s", exc)
        return [], last_timestamp

    # First row is the header: ["time_tag", "Kp", "a_running", ...].
    if not isinstance(rows, list) or len(rows) < 2:
        return [], last_timestamp

    topic = NOAA_EVENT_TYPES["geomagnetic"]["fcm_topic"]
    alerts: list[dict] = []
    new_ts = last_timestamp

    for row in rows[1:]:
        if not isinstance(row, list) or len(row) < 2:
            continue
        ts = str(row[0])
        if ts <= last_timestamp:
            continue

        try:
            kp = float(row[1])
        except (TypeError, ValueError):
            continue

        # Skip quiet conditions — only alert on Kp >= 3 (unsettled or above).
        if kp < 3.0:
            new_ts = max(new_ts, ts)
            continue

        alert = {
            "source": "noaa",
            "event_type": "geomagnetic",
            "fcm_topic": topic,
            "timestamp": ts,
            "event_time": ts,
            "kp_index": str(kp),
            "magnitude": "",
            "ra": "",
            "dec": "",
            "url": "https://www.swpc.noaa.gov/products/planetary-k-index",
        }
        alerts.append(alert)
        new_ts = max(new_ts, ts)

    # First run (no previous timestamp): only send the most recent reading.
    first_run = not last_timestamp
    if first_run and len(alerts) > 1:
        alerts = alerts[-1:]

    if alerts:
        logger.info("NOAA Kp: %d new readings (latest Kp=%s)",
                     len(alerts), alerts[-1]["kp_index"])

    return alerts, new_ts
