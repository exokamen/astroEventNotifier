"""Poll the ALeRCE broker for newly classified transients.

ALeRCE (Automatic Learning for the Rapid Classification of Events) is a
Chilean astronomy broker that ingests the ZTF alert stream and classifies
transients using machine-learning models.

Uses the official ``alerce`` Python client which handles API endpoint
routing internally — no need to track raw REST URLs.

Docs: https://alerce.readthedocs.io/en/latest/
Pip:  pip install alerce

We query for recently classified supernovae, novae, and other bright
transients — the same niche TNS covers, but without the months-long
API-key approval queue.
"""

import logging
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import datetime, timedelta, timezone
from typing import Optional

logger = logging.getLogger(__name__)

# ALeRCE light-curve classifier class names we care about.
# NOTE: CV/Nova is excluded — those are recurrent cataclysmic variables,
# not one-off transient events.  They dominate results (>80%) and are
# not the "new discoveries" we want.
_SN_CLASSES = {"SNIa", "SNIbc", "SNII", "SLSN"}
_NOVA_CLASSES = {"Nova"}
_INTERESTING_CLASSES = _SN_CLASSES | _NOVA_CLASSES

# Map ALeRCE class → our event_type
_CLASS_TO_TYPE = {
    "SNIa": "supernova",
    "SNIbc": "supernova",
    "SNII": "supernova",
    "SLSN": "supernova",
    "Nova": "nova",
}

_PAGE_SIZE = 100
_MAX_PAGES = 3  # safety limit: at most 300 objects per poll
_MIN_PROBABILITY = 0.5
_MAX_DISCOVERY_AGE_DAYS = 180  # ignore objects first detected > 180 days ago

# Surveys to query. LSST data on ALeRCE is still just ZTF under the hood
# (March 2026). Add "lsst" here once Rubin Observatory is live on ALeRCE.
_SURVEYS = ["ztf"]


def poll_alerce(last_poll_iso: str) -> tuple[list[dict], str]:
    """Poll ALeRCE for newly classified transients since *last_poll_iso*.

    Returns
    -------
    (alerts, new_last_poll_iso) : tuple[list[dict], str]
    """
    try:
        from alerce.core import Alerce
    except ImportError:
        logger.error("alerce package not installed — pip install alerce")
        return [], last_poll_iso or ""

    now = datetime.now(timezone.utc)
    new_last_poll = now.isoformat()

    if last_poll_iso:
        try:
            since = datetime.fromisoformat(last_poll_iso)
        except ValueError:
            since = now - timedelta(hours=24)
    else:
        since = now - timedelta(hours=24)

    since_mjd = _datetime_to_mjd(since)
    min_first_mjd = _datetime_to_mjd(now - timedelta(days=_MAX_DISCOVERY_AGE_DAYS))
    client = Alerce()
    alerts: list[dict] = []
    seen_oids: set[str] = set()

    # Query all survey×class combos concurrently.
    tasks = [
        (survey, cls)
        for survey in _SURVEYS
        for cls in sorted(_INTERESTING_CLASSES)
    ]
    with ThreadPoolExecutor(max_workers=len(tasks)) as pool:
        futures = {
            pool.submit(_query_class, client, survey, cls, since_mjd, min_first_mjd): (survey, cls)
            for survey, cls in tasks
        }
        for fut in as_completed(futures):
            survey, cls = futures[fut]
            try:
                for a in fut.result():
                    oid = a["alerce_oid"]
                    if oid not in seen_oids:
                        seen_oids.add(oid)
                        alerts.append(a)
            except Exception:
                logger.exception("ALeRCE query failed for %s/%s", survey, cls)

    if alerts:
        logger.info("ALeRCE: %d new transient(s) found", len(alerts))
    else:
        logger.info("ALeRCE: no new transients")

    # On first run, only send the 5 most recent to avoid flooding.
    first_run = not last_poll_iso
    if first_run and len(alerts) > 5:
        alerts.sort(key=lambda a: a.get("event_time", ""), reverse=True)
        alerts = alerts[:5]

    return alerts, new_last_poll


def _query_class(
    client, survey: str, cls: str, since_mjd: float, min_first_mjd: float
) -> list[dict]:
    """Query ALeRCE for objects of class *cls* with recent activity.

    The ``firstmjd`` query parameter is unreliable in the current ALeRCE API
    (returns 0 results), so we sort by ``lastmjd`` DESC and filter client-
    side.  An object passes if:
      - ``lastmjd >= since_mjd`` (observed since our last poll), **and**
      - ``firstmjd >= min_first_mjd`` (discovered recently enough).
    """
    event_type = _CLASS_TO_TYPE.get(cls, "transient")
    fcm_topic = f"astro_alerce_{event_type}"

    alerts: list[dict] = []
    page = 1

    while page <= _MAX_PAGES:
        try:
            result = client.query_objects(
                survey=survey,
                classifier="lc_classifier",
                class_name=cls,
                probability=_MIN_PROBABILITY,
                order_by="lastmjd",
                order_mode="DESC",
                page_size=_PAGE_SIZE,
                page=page,
                format="json",
            )
        except Exception as exc:
            logger.error("ALeRCE query error (%s/%s, page=%d): %s", survey, cls, page, exc)
            break

        items = result.get("items", []) if isinstance(result, dict) else []
        if not items:
            break

        hit_old = False
        for obj in items:
            last = obj.get("lastmjd")
            if last is not None and last < since_mjd:
                hit_old = True
                break
            first = obj.get("firstmjd")
            if first is not None and first < min_first_mjd:
                continue  # skip ancient objects still being observed
            alert = _parse_object(obj, cls, event_type, fcm_topic)
            if alert:
                alerts.append(alert)

        if hit_old or len(items) < _PAGE_SIZE:
            break
        page += 1

    return alerts


def _parse_object(
    obj: dict, cls: str, event_type: str, fcm_topic: str
) -> Optional[dict]:
    """Convert an ALeRCE object dict into our alert format."""
    oid = obj.get("oid", "")
    if not oid:
        return None

    ra = obj.get("meanra")
    dec = obj.get("meandec")
    first_mjd = obj.get("firstmjd")

    event_time = ""
    if first_mjd:
        try:
            event_time = _mjd_to_iso(first_mjd)
        except (ValueError, OverflowError):
            pass

    class_label = cls.replace("SN", "SN ")
    subject = f"ALeRCE: {class_label} candidate {oid}"

    return {
        "source": "alerce",
        "event_type": event_type,
        "fcm_topic": fcm_topic,
        "alerce_oid": oid,
        "name": oid,
        "object_type": cls,
        "subject": subject,
        "event_time": event_time,
        "url": f"https://alerce.online/object/{oid}",
        "magnitude": "",
        "ra": f"{ra:.5f}" if ra is not None else "",
        "dec": f"{dec:.5f}" if dec is not None else "",
    }


def _datetime_to_mjd(dt: datetime) -> float:
    """Convert a datetime to Modified Julian Date."""
    mjd_epoch = datetime(1858, 11, 17, tzinfo=timezone.utc)
    return (dt - mjd_epoch).total_seconds() / 86400.0


def _mjd_to_iso(mjd: float) -> str:
    """Convert Modified Julian Date to ISO-8601 string."""
    mjd_epoch = datetime(1858, 11, 17, tzinfo=timezone.utc)
    dt = mjd_epoch + timedelta(days=mjd)
    return dt.strftime("%Y-%m-%d %H:%M:%S")
