"""Main entry point for the AstroApp transient-alert polling backend.

Called by a GitHub Actions scheduled workflow every 5 minutes.
Runs two poll cycles per invocation (~2.5 min effective interval).

Usage:
    python poll_all.py          # normal run (2 cycles)
    python poll_all.py --once   # single cycle (for testing)
"""

import argparse
import logging
import sys
import time

from poll_gcn import poll_gcn
from poll_noaa import poll_noaa
from poll_tns import poll_tns
from send_fcm import init_firebase, send_alert
from state import read_state, write_state

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
)
logger = logging.getLogger(__name__)

INTER_CYCLE_SLEEP = 150  # seconds between the two poll cycles


def run_cycle() -> None:
    """Execute one poll-and-notify cycle for all sources."""
    state = read_state()

    total_new = 0

    # --- GCN Circulars ---
    try:
        gcn_alerts, new_gcn_id = poll_gcn(state["last_gcn_circular_id"])
        state["last_gcn_circular_id"] = new_gcn_id
        total_new += len(gcn_alerts)
        for alert in gcn_alerts:
            send_alert(alert)
    except Exception:
        logger.exception("GCN poll failed")
        gcn_alerts = []

    # --- TNS (optional — skipped if credentials not configured) ---
    try:
        tns_alerts, new_tns_id = poll_tns(state["last_tns_report_id"])
        state["last_tns_report_id"] = new_tns_id
        total_new += len(tns_alerts)
        for alert in tns_alerts:
            send_alert(alert)
    except Exception:
        logger.exception("TNS poll failed")
        tns_alerts = []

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
    parser = argparse.ArgumentParser(description="AstroApp alert poller")
    parser.add_argument(
        "--once",
        action="store_true",
        help="Run a single poll cycle instead of two",
    )
    args = parser.parse_args()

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
