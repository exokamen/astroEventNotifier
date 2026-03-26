"""Gist-based persistent state for the transient-alert polling backend."""

import json
import logging
import os

import requests

logger = logging.getLogger(__name__)

GIST_FILENAME = "stargazer_poll_state.json"

DEFAULT_STATE = {
    "last_alerce_poll_iso": "",
    "last_noaa_flare_ids": [],
    "last_noaa_kp_timestamp": "",
    "last_gcn_circular_id": 0,
}


def read_state() -> dict:
    """Read polling state from a GitHub Gist."""
    gist_id = os.environ.get("STATE_GIST_ID", "")
    token = os.environ.get("GIST_TOKEN", "")
    if not gist_id or not token:
        logger.warning("STATE_GIST_ID or GIST_TOKEN not set, using defaults")
        return dict(DEFAULT_STATE)

    resp = requests.get(
        f"https://api.github.com/gists/{gist_id}",
        headers={
            "Authorization": f"Bearer {token}",
            "Accept": "application/vnd.github+json",
        },
        timeout=15,
    )
    if resp.status_code != 200:
        logger.error("Failed to read gist (HTTP %d)", resp.status_code)
        return dict(DEFAULT_STATE)

    try:
        content = resp.json()["files"][GIST_FILENAME]["content"]
        state = json.loads(content)
        # Merge with defaults so newly-added keys are always present
        merged = dict(DEFAULT_STATE)
        merged.update(state)
        return merged
    except (KeyError, json.JSONDecodeError) as exc:
        logger.error("Failed to parse gist content: %s", exc)
        return dict(DEFAULT_STATE)


def write_state(state: dict) -> None:
    """Persist polling state to a GitHub Gist."""
    gist_id = os.environ.get("STATE_GIST_ID", "")
    token = os.environ.get("GIST_TOKEN", "")
    if not gist_id or not token:
        logger.warning("STATE_GIST_ID or GIST_TOKEN not set, state not saved")
        return

    resp = requests.patch(
        f"https://api.github.com/gists/{gist_id}",
        headers={
            "Authorization": f"Bearer {token}",
            "Accept": "application/vnd.github+json",
        },
        json={
            "files": {
                GIST_FILENAME: {"content": json.dumps(state, indent=2)},
            },
        },
        timeout=15,
    )
    if resp.status_code != 200:
        logger.error("Failed to update gist (HTTP %d)", resp.status_code)
