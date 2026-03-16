"""Poll GCN Circulars for new transient alerts.

Fetches the GCN Circulars index page, parses circular IDs and subjects,
classifies each new circular by event type, and optionally extracts
magnitude and coordinates from the body text.

No events are filtered — every new circular is returned as an alert.
Filtering by type and magnitude is left to the Flutter client.
"""

import logging
import re
from typing import Optional

import requests
from bs4 import BeautifulSoup

from event_types import GCN_EVENT_TYPES

logger = logging.getLogger(__name__)

GCN_BASE = "https://gcn.nasa.gov"

# Patterns for best-effort magnitude extraction from body text.
_MAG_PATTERNS = [
    re.compile(r"(?:mag|magnitude)\s*(?:=|~|≈|:)\s*(\d+\.?\d*)", re.I),
    re.compile(r"(\d+\.?\d*)\s*(?:\+/?-\s*\d+\.?\d*)?\s*mag\b", re.I),
    re.compile(
        r"(?:R|V|I|B|r|g|i|z|G|clear)\s*(?:=|~)\s*(\d+\.?\d*)", re.I
    ),
]

# Patterns for RA/Dec extraction (decimal degrees).
_RA_PATTERN = re.compile(
    r"RA\s*(?:\(J2000\))?\s*(?:=|:)\s*(\d+\.?\d*)", re.I
)
_DEC_PATTERN = re.compile(
    r"Dec\s*(?:\(J2000\))?\s*(?:=|:)\s*([+-]?\d+\.?\d*)", re.I
)


def _classify(subject: str) -> str:
    """Classify a GCN circular by its subject line. Returns the type key."""
    for type_key, info in GCN_EVENT_TYPES.items():
        for pattern in info["patterns"]:
            if re.search(pattern, subject, re.I):
                return type_key
    return "other"


def _extract_magnitude(body: str) -> Optional[str]:
    """Best-effort magnitude extraction from circular body text."""
    for pat in _MAG_PATTERNS:
        m = pat.search(body)
        if m:
            try:
                val = float(m.group(1))
                if 0 < val < 35:  # plausible magnitude range
                    return str(val)
            except ValueError:
                continue
    return None


def _extract_coords(body: str) -> tuple[Optional[str], Optional[str]]:
    """Best-effort RA/Dec extraction (decimal degrees)."""
    ra_match = _RA_PATTERN.search(body)
    dec_match = _DEC_PATTERN.search(body)
    ra = ra_match.group(1) if ra_match else None
    dec = dec_match.group(1) if dec_match else None
    return ra, dec


def _get_latest_circular_id() -> int:
    """Fetch the GCN circulars index and return the highest circular ID."""
    resp = requests.get(
        f"{GCN_BASE}/circulars",
        params={"limit": 5},
        headers={"User-Agent": "AstroApp-Backend/1.0"},
        timeout=30,
    )
    resp.raise_for_status()
    soup = BeautifulSoup(resp.text, "html.parser")
    max_id = 0
    for link in soup.find_all("a", href=True):
        m = re.search(r"/circulars/(\d+)$", link["href"])
        if m:
            cid = int(m.group(1))
            if cid > max_id:
                max_id = cid
    if max_id == 0:
        raise RuntimeError("Could not determine latest GCN circular ID")
    return max_id


def _fetch_circular_body(circular_id: int) -> Optional[str]:
    """Fetch the body text of a single GCN circular."""
    resp = requests.get(
        f"{GCN_BASE}/circulars/{circular_id}",
        headers={"User-Agent": "AstroApp-Backend/1.0"},
        timeout=15,
    )
    if resp.status_code != 200:
        return None

    # Try JSON response first.
    try:
        data = resp.json()
        if isinstance(data, dict) and "body" in data:
            return data["body"]
    except (ValueError, KeyError):
        pass

    # Fallback: parse HTML — the body is typically in a <pre> or <code> block.
    soup = BeautifulSoup(resp.text, "html.parser")
    pre = soup.find("pre")
    if pre:
        return pre.get_text()
    # Last resort: get the main content text.
    main = soup.find("main") or soup.find("article")
    if main:
        return main.get_text()
    return resp.text[:5000]


def _parse_index_page(html: str) -> list[dict]:
    """Parse the circulars index page to extract IDs and subjects."""
    soup = BeautifulSoup(html, "html.parser")
    circulars = []
    for link in soup.find_all("a", href=True):
        m = re.search(r"/circulars/(\d+)$", link["href"])
        if m:
            cid = int(m.group(1))
            subject = link.get_text(strip=True)
            circulars.append({"id": cid, "subject": subject})
    return circulars


def poll_gcn(last_circular_id: int) -> tuple[list[dict], int]:
    """Poll GCN for new circulars since *last_circular_id*.

    Returns ``(alerts, new_last_id)`` where *alerts* is a list of dicts
    containing event metadata and *new_last_id* is the updated watermark.
    All circulars are returned — no type or magnitude filtering.
    """
    if last_circular_id == 0:
        # First run: seed state with the current latest ID.
        latest = _get_latest_circular_id()
        logger.info("First run — seeding last_gcn_circular_id = %d", latest)
        return [], latest

    # Fetch recent circulars from the index page.
    resp = requests.get(
        f"{GCN_BASE}/circulars",
        params={"limit": 100},
        headers={"User-Agent": "AstroApp-Backend/1.0"},
        timeout=30,
    )
    resp.raise_for_status()
    all_circulars = _parse_index_page(resp.text)

    # Keep only new ones.
    new_circulars = [c for c in all_circulars if c["id"] > last_circular_id]
    new_circulars.sort(key=lambda c: c["id"])

    if not new_circulars:
        return [], last_circular_id

    # Cap to avoid hammering GCN on first real run after a long gap.
    new_circulars = new_circulars[:20]

    alerts: list[dict] = []
    new_last_id = last_circular_id

    for circ in new_circulars:
        event_type = _classify(circ["subject"])
        topic = GCN_EVENT_TYPES[event_type]["fcm_topic"]

        # Fetch body for magnitude / coordinate extraction.
        body = _fetch_circular_body(circ["id"]) or ""
        magnitude = _extract_magnitude(body)
        ra, dec = _extract_coords(body)

        alert = {
            "source": "gcn",
            "event_type": event_type,
            "fcm_topic": topic,
            "circular_id": str(circ["id"]),
            "subject": circ["subject"],
            "url": f"{GCN_BASE}/circulars/{circ['id']}",
            "magnitude": magnitude or "",
            "ra": ra or "",
            "dec": dec or "",
        }
        alerts.append(alert)
        new_last_id = max(new_last_id, circ["id"])
        logger.info(
            "GCN #%d [%s]: %s", circ["id"], event_type, circ["subject"]
        )

    return alerts, new_last_id
