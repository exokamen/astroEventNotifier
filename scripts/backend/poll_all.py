"""Main entry point for the StarGAZER transient-alert polling backend.

Called by a GitHub Actions scheduled workflow every 60 minutes.
Runs GCN (notices + classic text + circulars), ALeRCE, and NOAA pollers
concurrently to minimise wall-clock time.

Usage:
    python poll_all.py

Environment variables can be set directly or loaded from scripts/backend/.env
"""

import argparse
import logging
import os
import sys
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

from poll_alerce import poll_alerce
from poll_gcn import poll_gcn
from poll_noaa import poll_noaa
from send_fcm import init_firebase, send_alert
from state import read_state, write_state

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
)
logger = logging.getLogger(__name__)

def load_env() -> None:
    """Load environment variables from .env if it exists."""
    env_file = Path(__file__).parent / ".env"
    if env_file.exists():
        with open(env_file) as f:
            for line in f:
                line = line.strip()
                if line and not line.startswith("#") and "=" in line:
                    key, val = line.split("=", 1)
                    os.environ.setdefault(key.strip(), val.strip())


def run_cycle() -> None:
    """Execute one poll-and-notify cycle for all sources.

    GCN Kafka (notices + classic text + circulars), ALeRCE, and NOAA
    are polled concurrently to minimise wall-clock time.
    """
    state = read_state()
    total_new = 0

    # --- launch all polls concurrently ---
    with ThreadPoolExecutor(max_workers=3) as pool:
        fut_gcn = pool.submit(poll_gcn)
        fut_alerce = pool.submit(
            poll_alerce, state.get("last_alerce_poll_iso", "")
        )
        fut_noaa = pool.submit(
            poll_noaa,
            state["last_noaa_flare_ids"],
            state["last_noaa_kp_timestamp"],
        )

    # --- collect results ---
    try:
        gcn_alerts = fut_gcn.result()
        total_new += len(gcn_alerts)
        for alert in gcn_alerts:
            send_alert(alert)
    except Exception:
        logger.exception("GCN poll failed")

    try:
        alerce_alerts, new_alerce_ts = fut_alerce.result()
        state["last_alerce_poll_iso"] = new_alerce_ts
        total_new += len(alerce_alerts)
        for alert in alerce_alerts:
            send_alert(alert)
    except Exception:
        logger.exception("ALeRCE poll failed")

    try:
        noaa_alerts, new_flare_ids, new_kp_ts = fut_noaa.result()
        state["last_noaa_flare_ids"] = new_flare_ids
        state["last_noaa_kp_timestamp"] = new_kp_ts
        total_new += len(noaa_alerts)
        for alert in noaa_alerts:
            send_alert(alert)
    except Exception:
        logger.exception("NOAA poll failed")

    # Persist updated state.
    write_state(state)
    logger.info("Cycle complete — %d new alert(s) dispatched", total_new)


def main() -> None:
    parser = argparse.ArgumentParser(description="StarGAZER alert poller")
    parser.parse_args()  # keep argparse for future flags

    load_env()  # Load from .env if available
    init_firebase()

    logger.info("=== Poll cycle ===")
    run_cycle()


if __name__ == "__main__":
    main()
