"""Main entry point for the StarGAZER transient-alert polling backend.

Called by a GitHub Actions scheduled workflow every 5 minutes.
Runs two poll cycles per invocation (~2.5 min effective interval).

Usage:
    python poll_all.py          # normal run (2 cycles)
    python poll_all.py --once   # single cycle (for testing)
    
Environment variables can be set directly or loaded from scripts/backend/.env
"""

import argparse
import logging
import os
import sys
import time
from pathlib import Path

from poll_alerce import poll_alerce
from poll_gcn import poll_gcn
from poll_gcn_circulars import poll_gcn_circulars
from poll_noaa import poll_noaa
from send_fcm import init_firebase, send_alert
from state import read_state, write_state

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
)
logger = logging.getLogger(__name__)

INTER_CYCLE_SLEEP = 150  # seconds between the two poll cycles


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
    """Execute one poll-and-notify cycle for all sources."""
    state = read_state()

    total_new = 0

    # --- GCN Notices (via Kafka — offsets managed by consumer group) ---
    try:
        gcn_alerts = poll_gcn()
        total_new += len(gcn_alerts)
        for alert in gcn_alerts:
            send_alert(alert)
    except Exception:
        logger.exception("GCN poll failed")

    # --- GCN Circulars (Swift/Fermi GRBs not yet on Kafka stream) ---
    try:
        circ_alerts, new_circ_id = poll_gcn_circulars(
            state.get("last_gcn_circular_id", 0)
        )
        state["last_gcn_circular_id"] = new_circ_id
        total_new += len(circ_alerts)
        for alert in circ_alerts:
            send_alert(alert)
    except Exception:
        logger.exception("GCN Circulars poll failed")

    # --- ALeRCE (ML-classified ZTF transients — no auth needed) ---
    try:
        alerce_alerts, new_alerce_ts = poll_alerce(
            state.get("last_alerce_poll_iso", "")
        )
        state["last_alerce_poll_iso"] = new_alerce_ts
        total_new += len(alerce_alerts)
        for alert in alerce_alerts:
            send_alert(alert)
    except Exception:
        logger.exception("ALeRCE poll failed")
        alerce_alerts = []

    # --- NOAA SWPC ---
    try:
        noaa_alerts, new_flare_ids, new_kp_ts = poll_noaa(
            state["last_noaa_flare_ids"],
            state["last_noaa_kp_timestamp"],
        )
        state["last_noaa_flare_ids"] = new_flare_ids
        state["last_noaa_kp_timestamp"] = new_kp_ts
        total_new += len(noaa_alerts)
        for alert in noaa_alerts:
            send_alert(alert)
    except Exception:
        logger.exception("NOAA poll failed")
        noaa_alerts = []

    # Persist updated state.
    write_state(state)
    logger.info("Cycle complete — %d new alert(s) dispatched", total_new)


def main() -> None:
    parser = argparse.ArgumentParser(description="StarGAZER alert poller")
    parser.add_argument(
        "--once",
        action="store_true",
        help="Run a single poll cycle instead of two",
    )
    args = parser.parse_args()

    load_env()  # Load from .env if available
    init_firebase()

    # Cycle 1
    logger.info("=== Poll cycle 1 ===")
    run_cycle()

    if args.once:
        return

    # Sleep, then cycle 2
    logger.info("Sleeping %d s before cycle 2 …", INTER_CYCLE_SLEEP)
    time.sleep(INTER_CYCLE_SLEEP)
    logger.info("=== Poll cycle 2 ===")
    run_cycle()


if __name__ == "__main__":
    main()
