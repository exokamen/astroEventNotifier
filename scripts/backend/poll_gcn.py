"""Poll GCN for real-time transient alerts via Kafka.

Subscribes to two families of GCN Kafka topics:

1. ``gcn.notices.*``       – new-format JSON notices (Einstein Probe, SVOM, …)
2. ``gcn.classic.text.*``  – classic text notices (Swift BAT, Fermi GBM)

Requires GCN credentials: register at https://gcn.nasa.gov/quickstart
to obtain a client_id and client_secret, then set them as environment
variables GCN_CLIENT_ID and GCN_CLIENT_SECRET.

Kafka consumer-group offsets are committed after each successful poll
so the next run picks up where this one left off.
"""

import json
import logging
import os
import re
from typing import Optional

from event_types import GCN_EVENT_TYPES

logger = logging.getLogger(__name__)

# ---------- Topic → event-type classification ----------

_TOPIC_CLASSIFIERS: list[tuple[list[str], str]] = [
    (["swift_bat", "swift.bat", "fermi_gbm", "fermi.gbm", "fermi_lat",
      "fermi.lat", "svom", "integral", "calet", "burstcube", "gecam"],
     "grb"),
    (["lvc", "ligo", "virgo", "kagra"], "gw"),
    (["chime", "dsa110", "frb"], "frb"),
    (["sn", "supernova", "superk"], "supernova"),
]

# Event types we actually care about — used to filter gcn.notices.* topics.
_WANTED_EVENT_TYPES = {"grb", "gw", "frb", "supernova"}

# Classic text topics we explicitly subscribe to.
# These carry the main Swift BAT and Fermi GBM GRB alerts which are
# NOT available under gcn.notices.* (only gcn.classic.text.*).
_CLASSIC_TEXT_GRB_TOPICS = [
    "gcn.classic.text.FERMI_GBM_FIN_POS",
    "gcn.classic.text.FERMI_LAT_POS_UPD",
    "gcn.classic.text.SWIFT_BAT_GRB_POS_ACK",
    "gcn.classic.text.SWIFT_BAT_TRANS",
    "gcn.classic.text.SWIFT_XRT_POSITION",
    "gcn.classic.text.INTEGRAL_WAKEUP",
    "gcn.classic.text.INTEGRAL_REFINED",
    "gcn.classic.text.GECAM_FLT",
    "gcn.classic.text.GECAM_GND",
    "gcn.classic.text.CALET_GBM_FLT_LC",
]

# Topics whose names contain these substrings are test/simulation events
# and should be discarded before sending to users.
_TEST_TOPIC_FRAGMENTS = [".test.", ".test_", "_POS_TEST", "_GRB_POS_TEST"]

# Fermi JSON notice substrings that produce intermediate/duplicate alerts.
# We only want final position notices to avoid multiple alerts per GRB.
_FERMI_INTERMEDIATE_FRAGMENTS = [
    "fermi.gbm.alert", "fermi.gbm.flight",
    "fermi.gbm.ground", "fermi.gbm.subthreshold",
]

# Map topic fragments to GCN mission page URLs (fallback when no specific URL found).
_TOPIC_TO_MISSION_URL: dict[str, str] = {
    "swift": "https://gcn.nasa.gov/missions/swift",
    "fermi": "https://gcn.nasa.gov/missions/fermi",
    "einstein_probe": "https://gcn.nasa.gov/missions/einstein-probe",
    "svom": "https://gcn.nasa.gov/missions/svom",
    "lvc": "https://gcn.nasa.gov/missions/ligo-virgo-kagra",
    "ligo": "https://gcn.nasa.gov/missions/ligo-virgo-kagra",
    "kagra": "https://gcn.nasa.gov/missions/ligo-virgo-kagra",
    "icecube": "https://gcn.nasa.gov/missions/icecube",
    "integral": "https://gcn.nasa.gov/missions/integral",
    "gecam": "https://gcn.nasa.gov/missions/gecam",
    "calet": "https://gcn.nasa.gov/missions/calet",
    "burstcube": "https://gcn.nasa.gov/missions/burstcube",
    "chime": "https://gcn.nasa.gov/missions/chime",
    "maxi": "https://gcn.nasa.gov/missions/maxi",
    "amon": "https://gcn.nasa.gov/missions/amon",
    "konus": "https://gcn.nasa.gov/missions/konus",
    "agile": "https://gcn.nasa.gov/missions/agile",
    "snews": "https://gcn.nasa.gov/missions/snews",
    "dsa110": "https://gcn.nasa.gov/missions/dsa-110",
}


def _mission_url(topic: str) -> str:
    """Return the best GCN mission-page URL for a Kafka topic."""
    lower = topic.lower()
    for key, url in _TOPIC_TO_MISSION_URL.items():
        if key in lower:
            return url
    return "https://gcn.nasa.gov/notices"


def _notice_url(data: dict, topic: str) -> str:
    """Extract the best notice-specific URL from a JSON payload.

    Prefers ``data_archive_page`` (HEASARC link), then
    ``light_curve_url``, then any string value ending in a common
    web-resource extension.  Falls back to the generic mission URL.
    """
    for key in ("data_archive_page", "light_curve_url", "skymap_url"):
        val = data.get(key)
        if isinstance(val, str) and val.startswith("http"):
            return val
    return _mission_url(topic)


# Limits
_MAX_ALERTS_PER_TYPE = 20   # cap per event type so one noisy topic can't starve others
_MAX_ALERTS_TOTAL = 220     # hard ceiling across all types
_CONSUME_TIMEOUT = 10.0     # seconds per consume() batch
_MAX_EMPTY_POLLS = 5        # stop after N consecutive empty batches (~50s covers rebalance)


def _classify_topic(topic: str) -> Optional[str]:
    """Map a GCN Kafka topic name to our event_type key.

    Returns None for topics that don't match any wanted type.
    """
    lower = topic.lower()
    for fragments, event_type in _TOPIC_CLASSIFIERS:
        for frag in fragments:
            if frag in lower:
                return event_type
    return None


def _extract_notice_id(data: dict) -> str:
    """Extract a unique identifier from a notice payload."""
    raw = data.get("id", "")
    if isinstance(raw, list):
        return str(raw[0]) if raw else ""
    return str(raw) if raw else ""


def _build_subject(topic: str, data: dict) -> str:
    """Build a human-readable subject line from notice metadata."""
    mission = topic.replace("gcn.notices.", "").replace(".", " / ").upper()
    trigger = data.get("trigger_time", "")
    if trigger:
        trigger = trigger[:19].replace("T", " ")
        return f"GCN: {mission} — {trigger}"
    return f"GCN: {mission}"


def _parse_notice(topic: str, raw: bytes) -> Optional[dict]:
    """Parse a raw Kafka message into an alert dict.

    Handles two formats:
    - JSON  (gcn.notices.*)
    - Classic text  (gcn.classic.text.*)
    """
    if topic.startswith("gcn.classic.text."):
        return _parse_classic_text(topic, raw)
    return _parse_json_notice(topic, raw)


def _parse_json_notice(topic: str, raw: bytes) -> Optional[dict]:
    """Parse a JSON-format notice (gcn.notices.*)."""
    try:
        data = json.loads(raw)
    except (json.JSONDecodeError, UnicodeDecodeError, TypeError):
        logger.warning("Could not parse notice from topic %s", topic)
        return None

    if not isinstance(data, dict):
        logger.warning("Skipping non-dict notice from topic %s", topic)
        return None

    event_type = _classify_topic(topic)
    if not event_type:
        return None  # unrecognised topic — skip
    fcm_topic = GCN_EVENT_TYPES[event_type]["fcm_topic"]

    notice_id = _extract_notice_id(data)
    subject = _build_subject(topic, data)

    # Coordinates — try multiple common field names and nested objects.
    ra = data.get("ra")
    if ra is None:
        ra = data.get("right_ascension")
    dec = data.get("dec")
    if dec is None:
        dec = data.get("declination")
    for nested_key in ("position", "best_position", "properties",
                        "localization", "event"):
        if ra is not None:
            break
        nested = data.get(nested_key)
        if isinstance(nested, dict):
            ra = nested.get("ra")
            if ra is None:
                ra = nested.get("right_ascension")
            dec = nested.get("dec")
            if dec is None:
                dec = nested.get("declination")

    # Event time — try trigger_time first, then event_tstart.
    event_time = data.get("trigger_time", "") or data.get("event_tstart", "")

    return {
        "source": "gcn",
        "event_type": event_type,
        "fcm_topic": fcm_topic,
        "notice_id": notice_id or topic,
        "notice_topic": topic,
        "subject": subject,
        "event_time": str(event_time) if event_time else "",
        "url": _notice_url(data, topic),
        "mission_url": _mission_url(topic),
        "ra": str(ra) if ra is not None else "",
        "dec": str(dec) if dec is not None else "",
        "magnitude": "",
    }


def _parse_classic_text(topic: str, raw: bytes) -> Optional[dict]:
    """Parse a GCN Classic text-format notice (key: value lines)."""
    try:
        text = raw.decode("utf-8", errors="replace")
    except Exception:
        return None

    def _val(key: str) -> str:
        m = re.search(rf"^{key}:\s*(.+)$", text, re.MULTILINE | re.IGNORECASE)
        return m.group(1).strip() if m else ""

    # Extract coordinates — classic notices use key names like
    # GRB_RA / SRC_RA / EVENT_RA / BURST_RA / TRIGGER_RA depending on mission.
    ra_str = (_val(r"(?:GRB|SRC|EVENT|BURST|TRIGGER|OBJ)_RA")
              or _val("RA") or _val("CURR_RA"))
    dec_str = (_val(r"(?:GRB|SRC|EVENT|BURST|TRIGGER|OBJ)_DEC")
               or _val("DEC") or _val("CURR_DEC"))
    ra = _extract_float(ra_str)
    dec = _extract_float(dec_str)

    trigger_time = _val("GRB_DATE") or _val("EVENT_DATE")
    trigger_num = _val("TRIGGER_NUM")
    title = _val("TITLE") or _val("NOTICE_TYPE") or topic.split(".")[-1]

    mission = topic.replace("gcn.classic.text.", "").replace("_", " ")
    subject = f"GCN Classic: {mission}"
    if trigger_time:
        subject += f" — {trigger_time}"

    event_type = _classify_topic(topic)
    if not event_type:
        return None
    fcm_topic = GCN_EVENT_TYPES[event_type]["fcm_topic"]
    notice_id = f"classic_{topic.split('.')[-1]}_{trigger_num}" if trigger_num else ""

    # Try to extract a URL from the classic text body.
    url_match = re.search(r'https?://\S+', text)
    notice_url = url_match.group(0).rstrip('.,)>') if url_match else _mission_url(topic)

    return {
        "source": "gcn",
        "event_type": event_type,
        "fcm_topic": fcm_topic,
        "notice_id": notice_id or topic,
        "notice_topic": topic,
        "subject": subject[:100],
        "event_time": trigger_time,
        "url": notice_url,
        "mission_url": _mission_url(topic),
        "ra": f"{ra:.5f}" if ra is not None else "",
        "dec": f"{dec:.5f}" if dec is not None else "",
        "magnitude": "",
    }


def _extract_float(s: str) -> Optional[float]:
    """Pull the first floating-point number from a string."""
    m = re.search(r"[+-]?\d+\.?\d*", s)
    return float(m.group()) if m else None


def poll_gcn() -> list[dict]:
    """Consume new GCN notices from Kafka.

    Returns a list of alert dicts ready for ``send_alert()``.
    Kafka consumer-group offsets are committed so that the next run
    picks up where this one left off.

    Environment variables:
        GCN_CLIENT_ID      — GCN API client ID (from gcn.nasa.gov)
        GCN_CLIENT_SECRET  — GCN API client secret
        GCN_GROUP_ID       — Kafka consumer group (default: stargazer-poller)
    """
    client_id = os.environ.get("GCN_CLIENT_ID", "")
    client_secret = os.environ.get("GCN_CLIENT_SECRET", "")
    if not client_id or not client_secret:
        logger.warning(
            "GCN_CLIENT_ID / GCN_CLIENT_SECRET not set — skipping GCN notices"
        )
        return []

    try:
        from gcn_kafka import Consumer
    except ImportError:
        logger.error("gcn-kafka not installed — pip install gcn-kafka")
        return []

    group_id = os.environ.get("GCN_GROUP_ID", "stargazer-poller")

    # Track rebalance events for operational visibility.
    def _on_assign(consumer_obj, partitions):
        logger.info("Rebalance: assigned %d partition(s)", len(partitions))

    def _on_revoke(consumer_obj, partitions):
        logger.debug("Rebalance: revoked %d partition(s)", len(partitions))

    consumer = Consumer(
        client_id=client_id,
        client_secret=client_secret,
        config={
            "group.id": group_id,
            # "earliest" so we pick up backlog when offsets expire.
            "auto.offset.reset": "earliest",
            "enable.auto.commit": "false",
            "broker.address.family": "v4",
        },
    )

    try:
        # Discover all notice topics dynamically so new missions are
        # picked up automatically without code changes.
        # Filter out test/simulation topics — they produce high volumes of
        # fake events that would flood the user's alert feed.
        meta = consumer.list_topics(timeout=10)
        notice_topics = sorted(
            t for t in meta.topics
            if t.startswith("gcn.notices.")
            and not any(frag in t for frag in _TEST_TOPIC_FRAGMENTS)
            and not any(frag in t for frag in _FERMI_INTERMEDIATE_FRAGMENTS)
            and _classify_topic(t) in _WANTED_EVENT_TYPES
        )

        # Add classic text GRB topics (Swift BAT, Fermi GBM, etc.)
        classic_topics = [
            t for t in _CLASSIC_TEXT_GRB_TOPICS if t in meta.topics
        ]
        missing_classic = [
            t for t in _CLASSIC_TEXT_GRB_TOPICS if t not in meta.topics
        ]
        if missing_classic:
            logger.warning(
                "Classic topics NOT on broker: %s", ", ".join(missing_classic)
            )

        all_topics = sorted(set(notice_topics + classic_topics))
        if not all_topics:
            logger.warning("No GCN topics found on Kafka")
            return []

        logger.info(
            "Subscribing to %d GCN topic(s) (%d notices, %d classic)",
            len(all_topics), len(notice_topics), len(classic_topics),
        )
        consumer.subscribe(
            all_topics,
            on_assign=_on_assign,
            on_revoke=_on_revoke,
        )

        alerts: list[dict] = []
        empty_polls = 0
        poll_round = 0
        # Track per-type counts so one noisy topic can't exhaust the budget.
        type_counts: dict[str, int] = {}

        while empty_polls < _MAX_EMPTY_POLLS and len(alerts) < _MAX_ALERTS_TOTAL:
            poll_round += 1
            msgs = consumer.consume(
                num_messages=50, timeout=_CONSUME_TIMEOUT
            )
            if not msgs:
                empty_polls += 1
                logger.debug(
                    "Poll #%d: empty (%d/%d)",
                    poll_round, empty_polls, _MAX_EMPTY_POLLS,
                )
                continue
            empty_polls = 0
            logger.debug(
                "Poll #%d: received %d message(s)", poll_round, len(msgs),
            )
            for msg in msgs:
                if msg.error():
                    logger.warning("Kafka error: %s", msg.error())
                    continue
                topic = msg.topic()
                try:
                    alert = _parse_notice(topic, msg.value())
                except Exception:
                    logger.warning(
                        "Skipping unparseable message on %s", topic,
                        exc_info=True,
                    )
                    continue
                if not alert:
                    continue
                etype = alert["event_type"]
                if type_counts.get(etype, 0) >= _MAX_ALERTS_PER_TYPE:
                    logger.debug(
                        "Skipping %s (type cap reached: %d/%d)",
                        etype,
                        type_counts[etype],
                        _MAX_ALERTS_PER_TYPE,
                    )
                    continue  # skip — this type has hit its cap
                type_counts[etype] = type_counts.get(etype, 0) + 1
                alerts.append(alert)
                logger.info(
                    "GCN [%s] (%d/%d) [total %d/%d] %s",
                    etype,
                    type_counts[etype],
                    _MAX_ALERTS_PER_TYPE,
                    len(alerts),
                    _MAX_ALERTS_TOTAL,
                    alert["subject"],
                )

        # Always commit offsets to prevent expiry, even when no alerts
        # are produced.  This avoids re-consuming the entire backlog
        # on the next run.
        consumer.commit()

        if alerts:
            logger.info(
                "Consumed %d new GCN notice(s): %s",
                len(alerts),
                ", ".join(f"{k}={v}" for k, v in sorted(type_counts.items())),
            )
        else:
            logger.info("No new GCN notices")

        return alerts

    except Exception:
        logger.exception("GCN Kafka consumption failed")
        return []
    finally:
        consumer.close()
