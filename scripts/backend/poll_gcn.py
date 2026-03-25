"""Poll GCN Notices for real-time transient alerts via Kafka.

Uses the gcn-kafka client to consume machine-generated notices from
GCN's Kafka stream.  Notices arrive seconds to minutes after an
event — much faster than GCN Circulars, which are written later by
humans.

Requires GCN credentials: register at https://gcn.nasa.gov/quickstart
to obtain a client_id and client_secret, then set them as environment
variables (GCN_CLIENT_ID, GCN_CLIENT_SECRET).

Kafka consumer-group offsets are committed after each successful poll
so the next run picks up where this one left off.

No events are filtered — every notice is returned as an alert.
Filtering by type and magnitude is left to the Flutter client.
"""

import json
import logging
import os
from typing import Optional

from event_types import GCN_EVENT_TYPES

logger = logging.getLogger(__name__)

# ---------- Topic → event-type classification ----------

_TOPIC_CLASSIFIERS: list[tuple[list[str], str]] = [
    (["swift.bat", "fermi.gbm", "fermi.lat", "svom", "integral", "calet",
      "burstcube"],
     "grb"),
    (["lvc", "ligo", "virgo", "kagra"], "gw"),
    (["icecube", "km3net"], "neutrino"),
    (["einstein_probe", "maxi"], "xray"),
    (["chime", "dsa110", "frb"], "frb"),
    (["sn", "supernova", "superk"], "supernova"),
]

# Topics whose names contain these substrings are test/simulation events
# and should be discarded before sending to users.
_TEST_TOPIC_FRAGMENTS = [".test.", ".test_"]

# Limits
_MAX_ALERTS_PER_TYPE = 20   # cap per event type so one noisy topic can't starve others
_MAX_ALERTS_TOTAL = 220     # hard ceiling across all types
_CONSUME_TIMEOUT = 15.0     # seconds per consume() batch
_MAX_EMPTY_POLLS = 10       # stop after N consecutive empty batches (allows ~60s for rebalance)


def _classify_topic(topic: str) -> str:
    """Map a GCN Kafka topic name to our event_type key."""
    lower = topic.lower()
    for fragments, event_type in _TOPIC_CLASSIFIERS:
        for frag in fragments:
            if frag in lower:
                return event_type
    return "other"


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
    """Parse a raw Kafka message into an alert dict."""
    try:
        data = json.loads(raw)
    except (json.JSONDecodeError, UnicodeDecodeError, TypeError):
        logger.warning("Could not parse notice from topic %s", topic)
        return None

    if not isinstance(data, dict):
        logger.warning("Skipping non-dict notice from topic %s", topic)
        return None

    event_type = _classify_topic(topic)
    fcm_topic = GCN_EVENT_TYPES[event_type]["fcm_topic"]

    notice_id = _extract_notice_id(data)
    subject = _build_subject(topic, data)

    # Coordinates — try top-level first, then nested 'position' object.
    ra = data.get("ra")
    dec = data.get("dec")
    if ra is None and isinstance(data.get("position"), dict):
        pos = data["position"]
        ra = pos.get("ra")
        dec = pos.get("dec")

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
        "url": f"https://gcn.nasa.gov/notices/{notice_id}"
        if notice_id and not notice_id.startswith("gcn.")
        else "",
        "ra": str(ra) if ra is not None else "",
        "dec": str(dec) if dec is not None else "",
        "magnitude": "",
    }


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
    consumer = Consumer(
        client_id=client_id,
        client_secret=client_secret,
        config={
            "group.id": group_id,
            "auto.offset.reset": "latest",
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
        )
        if not notice_topics:
            logger.warning("No gcn.notices.* topics found on GCN Kafka")
            return []

        logger.info(
            "Subscribing to %d GCN notice topic(s)", len(notice_topics)
        )
        consumer.subscribe(notice_topics)

        alerts: list[dict] = []
        empty_polls = 0
        # Track per-type counts so one noisy topic can't exhaust the budget.
        type_counts: dict[str, int] = {}

        while empty_polls < _MAX_EMPTY_POLLS and len(alerts) < _MAX_ALERTS_TOTAL:
            msgs = consumer.consume(
                num_messages=50, timeout=_CONSUME_TIMEOUT
            )
            if not msgs:
                empty_polls += 1
                continue
            empty_polls = 0
            for msg in msgs:
                if msg.error():
                    logger.warning("Kafka error: %s", msg.error())
                    continue
                try:
                    alert = _parse_notice(msg.topic(), msg.value())
                except Exception:
                    logger.warning(
                        "Skipping unparseable message on %s", msg.topic(),
                        exc_info=True,
                    )
                    continue
                if alert:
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

        if alerts:
            consumer.commit()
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
