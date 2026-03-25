"""Poll GCN Circulars for Swift/Fermi GRB detections.

GCN Circulars are human-written reports posted within minutes of a trigger.
They cover Swift BAT and Fermi GBM GRBs which have NOT yet migrated to the
Kafka-based GCN Notices stream.

API docs: https://gcn.nasa.gov/docs/circulars
No authentication is required for the public circulars REST API.
"""

import logging
import re
from typing import Optional

import requests

logger = logging.getLogger(__name__)

_CIRCULARS_API = "https://gcn.nasa.gov/circulars"
_REQUEST_TIMEOUT = 15

# Keyword patterns identifying GRB circulars
_GRB_PATTERNS = [
    re.compile(r"\bGRB\s+\d{6}[A-Z]?\b", re.IGNORECASE),
    re.compile(r"\bswift\b.*\bdetect", re.IGNORECASE),
    re.compile(r"\bfermi\b.*\bdetect", re.IGNORECASE),
    re.compile(r"\bSVOM\b.*\bdetect", re.IGNORECASE),
]

# Keyword patterns for other interesting circulars
_SN_PATTERNS = [
    re.compile(r"\b(SN|supernova)\s+\d{4}[A-Z]{1,3}\b", re.IGNORECASE),
]


def _is_grb_circular(subject: str, body: str = "") -> bool:
    text = f"{subject} {body}"
    return any(p.search(text) for p in _GRB_PATTERNS)


def _is_sn_circular(subject: str, body: str = "") -> bool:
    text = f"{subject} {body}"
    return any(p.search(text) for p in _SN_PATTERNS)


def _extract_grb_name(subject: str) -> Optional[str]:
    """Extract GRB name like 'GRB 250325A' from subject line."""
    m = re.search(r"\bGRB\s+(\d{6}[A-Z]?)\b", subject, re.IGNORECASE)
    return f"GRB {m.group(1)}" if m else None


def poll_gcn_circulars(last_circular_id: int) -> tuple[list[dict], int]:
    """Fetch new GCN Circulars since last_circular_id.

    Returns (alerts, new_last_id) where alerts is a list of dicts ready for
    send_alert() and new_last_id should be persisted to state.
    """
    try:
        resp = requests.get(
            _CIRCULARS_API,
            params={"page": 0, "limit": 25},
            timeout=_REQUEST_TIMEOUT,
            headers={"Accept": "application/json"},
        )
        resp.raise_for_status()
        data = resp.json()
    except Exception as exc:
        logger.error("GCN Circulars fetch failed: %s", exc)
        return [], last_circular_id

    # API returns list of circular summaries sorted newest-first.
    circulars = data if isinstance(data, list) else data.get("items", [])

    new_last_id = last_circular_id
    alerts: list[dict] = []

    for circ in circulars:
        circ_id = int(circ.get("circularId", 0) or circ.get("id", 0))
        if circ_id <= last_circular_id:
            continue

        new_last_id = max(new_last_id, circ_id)
        subject = circ.get("subject", "") or circ.get("title", "")
        submitter = circ.get("submitter", "")
        url = f"https://gcn.nasa.gov/circulars/{circ_id}"

        if _is_grb_circular(subject):
            grb_name = _extract_grb_name(subject)
            alerts.append({
                "source": "gcn",
                "event_type": "grb",
                "fcm_topic": "astro_gcn_grb",
                "notice_id": str(circ_id),
                "notice_topic": "gcn.circulars.grb",
                "subject": subject[:100],
                "event_time": "",
                "url": url,
                "ra": "",
                "dec": "",
                "magnitude": "",
            })
            logger.info("GCN Circular GRB [%d]: %s", circ_id, subject)

        elif _is_sn_circular(subject):
            alerts.append({
                "source": "gcn",
                "event_type": "supernova",
                "fcm_topic": "astro_gcn_supernova",
                "notice_id": str(circ_id),
                "notice_topic": "gcn.circulars.sn",
                "subject": subject[:100],
                "event_time": "",
                "url": url,
                "ra": "",
                "dec": "",
                "magnitude": "",
            })
            logger.info("GCN Circular SN [%d]: %s", circ_id, subject)

    if new_last_id > last_circular_id:
        logger.info(
            "GCN Circulars: %d new alert(s) (circulars %d → %d)",
            len(alerts), last_circular_id, new_last_id,
        )
    else:
        logger.info("GCN Circulars: no new circulars")

    return alerts, new_last_id
