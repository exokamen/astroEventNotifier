"""Poll the IAU Transient Name Server (TNS) for newly classified transients.

Requires a TNS bot API key (free registration at https://www.wis-tns.org/).
If TNS_API_KEY or TNS_BOT_ID are not set, polling is silently skipped.
"""

import logging
import os
from datetime import datetime, timedelta, timezone
from typing import Optional

import requests

from event_types import TNS_EVENT_TYPES

logger = logging.getLogger(__name__)

TNS_API_URL = "https://www.wis-tns.org/api/get"


def _tns_headers() -> dict:
    bot_id = os.environ.get("TNS_BOT_ID", "")
    bot_name = os.environ.get("TNS_BOT_NAME", "StarGAZER")
    return {
        "User-Agent": (
            f'tns_marker{{"tns_id": {bot_id}, '
            f'"type": "bot", "name": "{bot_name}"}}'
        ),
    }


def poll_tns(last_report_id: int) -> tuple[list[dict], int]:
    """Poll TNS for transients reported since *last_report_id*.

    Returns ``(alerts, new_last_id)``. All transients are returned
    without filtering — the app handles type/magnitude filtering.
    """
    api_key = os.environ.get("TNS_API_KEY", "")
    bot_id = os.environ.get("TNS_BOT_ID", "")
    if not api_key or not bot_id:
        logger.info("TNS credentials not configured — skipping TNS poll")
        return [], last_report_id

    # Search for recent transients (last 6 hours).
    since = datetime.now(timezone.utc) - timedelta(hours=6)

    try:
        resp = requests.post(
            f"{TNS_API_URL}/search",
            headers=_tns_headers(),
            data={
                "api_key": api_key,
                "data": (
                    '{"public_timestamp": "'
                    + since.strftime("%Y-%m-%d %H:%M:%S")
                    + '"}'
                ),
            },
            timeout=30,
        )
        resp.raise_for_status()
        data = resp.json()
    except (requests.RequestException, ValueError) as exc:
        logger.error("TNS search failed: %s", exc)
        return [], last_report_id

    results = data.get("data", {}).get("reply", [])
    if not results:
        return [], last_report_id

    topic = TNS_EVENT_TYPES["transient"]["fcm_topic"]
    alerts: list[dict] = []
    new_last_id = last_report_id

    for obj in results:
        obj_id = int(obj.get("objid", 0))
        if obj_id <= last_report_id:
            continue

        obj_name = obj.get("objname", "")

        # Fetch detailed object info for magnitude / coordinates.
        mag, ra, dec, obj_type, disc_date = _fetch_object_detail(api_key, obj_name)

        alert = {
            "source": "tns",
            "event_type": "transient",
            "fcm_topic": topic,
            "tns_id": str(obj_id),
            "name": obj_name,
            "object_type": obj_type or "",
            "event_time": disc_date or "",
            "url": f"https://www.wis-tns.org/object/{obj_name}",
            "magnitude": str(mag) if mag else "",
            "ra": ra or "",
            "dec": dec or "",
        }
        alerts.append(alert)
        new_last_id = max(new_last_id, obj_id)
        logger.info("TNS %s (id=%d): %s", obj_name, obj_id, obj_type or "?")

    # First run (no previous ID): only send the most recent alert.
    first_run = last_report_id == 0
    if first_run and len(alerts) > 1:
        alerts = alerts[-1:]

    return alerts, new_last_id


def _fetch_object_detail(
    api_key: str, obj_name: str
) -> tuple[Optional[float], Optional[str], Optional[str], Optional[str], Optional[str]]:
    """Fetch detailed TNS object info. Returns (mag, ra, dec, type, disc_date)."""
    try:
        resp = requests.post(
            f"{TNS_API_URL}/object",
            headers=_tns_headers(),
            data={
                "api_key": api_key,
                "data": f'{{"objname": "{obj_name}"}}',
            },
            timeout=15,
        )
        resp.raise_for_status()
        info = resp.json().get("data", {}).get("reply", {})
    except (requests.RequestException, ValueError):
        return None, None, None, None, None

    mag = info.get("discoverymagflux")
    ra = info.get("radeg")
    dec = info.get("decdeg")
    obj_type = info.get("object_type", {})
    type_name = obj_type.get("name") if isinstance(obj_type, dict) else None
    disc_date = info.get("discoverydate")

    try:
        mag = float(mag) if mag else None
    except (TypeError, ValueError):
        mag = None

    return (
        mag,
        str(ra) if ra else None,
        str(dec) if dec else None,
        type_name,
        str(disc_date) if disc_date else None,
    )
