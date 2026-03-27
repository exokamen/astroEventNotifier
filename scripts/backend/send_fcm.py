"""Send push notifications via Firebase Cloud Messaging.

Requires the FCM_SERVICE_ACCOUNT environment variable containing the
Firebase service-account JSON.  If not set, alerts are logged but not sent.
"""

import json
import logging
import os

logger = logging.getLogger(__name__)

_firebase_ready = False


def init_firebase() -> bool:
    """Initialize the Firebase Admin SDK. Returns True on success."""
    global _firebase_ready  # noqa: PLW0603

    sa_json = os.environ.get("FCM_SERVICE_ACCOUNT", "")
    if not sa_json:
        logger.warning("FCM_SERVICE_ACCOUNT not set — notifications disabled")
        return False

    try:
        import firebase_admin
        from firebase_admin import credentials

        # FCM_SERVICE_ACCOUNT can be either a file path or raw JSON content.
        if sa_json.strip().startswith("{"):
            cred = credentials.Certificate(json.loads(sa_json))
        else:
            cred = credentials.Certificate(sa_json.strip())
        firebase_admin.initialize_app(cred)
        _firebase_ready = True
        logger.info("Firebase initialized")
        return True
    except Exception as exc:
        logger.error("Firebase init failed: %s", exc)
        return False


def send_alert(alert: dict) -> None:
    """Send a single alert to the appropriate FCM topic.

    The alert dict must contain at least ``fcm_topic`` and ``subject``
    (or ``name`` for TNS / ``flare_class`` for NOAA).
    """
    if not _firebase_ready:
        logger.info("FCM not ready — would send to %s: %s",
                     alert.get("fcm_topic"), _title(alert))
        return

    from firebase_admin import messaging

    topic = alert["fcm_topic"]
    title = _title(alert)
    body = _body(alert)

    # All alert fields go into the data payload so the client can
    # filter by type, magnitude, etc.
    data = {k: str(v) for k, v in alert.items() if v}

    # Data-only message — no 'notification' block.
    # This ensures the background handler ALWAYS fires on Android/iOS
    # (messages with a notification block are handled by the OS when the
    # app is backgrounded, bypassing our Hive persistence).
    # The Flutter client shows a local notification via _showLocalNotification
    # when the app is in the foreground.
    message = messaging.Message(
        data=data,
        topic=topic,
    )

    try:
        messaging.send(message)
        logger.info("Sent FCM → %s: %s", topic, title)
    except Exception as exc:
        logger.error("FCM send failed for %s: %s", topic, exc)


def _title(alert: dict) -> str:
    source = alert.get("source", "")
    if source == "gcn":
        return alert.get("subject", "New GCN Notice")[:100]
    if source == "tns":
        name = alert.get("name", "Unknown")
        obj_type = alert.get("object_type", "transient")
        return f"TNS: {name} ({obj_type})"
    if source == "noaa":
        if alert.get("event_type") == "solar_flare":
            return f"Solar Flare: {alert.get('flare_class', '?')}-class"
        return f"Geomagnetic Storm: Kp {alert.get('kp_index', '?')}"
    if source == "alerce":
        return alert.get("subject", "ALeRCE Transient")[:100]
    return "StarGAZER Alert"


def _body(alert: dict) -> str:
    parts: list[str] = []
    event_time = alert.get("event_time", "")
    if event_time:
        # Trim to readable precision (drop sub-seconds / timezone suffix).
        parts.append(event_time[:19].replace("T", " "))
    mag = alert.get("magnitude")
    if mag:
        parts.append(f"Mag {mag}")
    ra = alert.get("ra")
    dec = alert.get("dec")
    if ra and dec:
        parts.append(f"RA {ra}° Dec {dec}°")
    url = alert.get("url", "")
    if url:
        parts.append(url)
    return " · ".join(parts) if parts else "Tap for details"
