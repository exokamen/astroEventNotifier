#!/usr/bin/env python3
"""Diagnostic: test GCN Kafka topics and report message counts.

Usage:
    python diag_gcn.py                  # scan all topics for 30s
    python diag_gcn.py swift.bat        # only topics containing "swift.bat"
    python diag_gcn.py fermi.gbm        # only Fermi GBM topics
    python diag_gcn.py --duration 60    # scan for 60 seconds

Requires GCN_CLIENT_ID and GCN_CLIENT_SECRET env vars (or in .env file).
Uses a unique ephemeral consumer group and reads from the earliest
retained offset so you can see everything Kafka still has.
"""

import argparse
import json
import os
import sys
import time
from pathlib import Path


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


def main() -> None:
    parser = argparse.ArgumentParser(description="GCN Kafka topic diagnostic")
    parser.add_argument(
        "filter", nargs="?", default=None,
        help="Substring filter for topic names (e.g. swift.bat, fermi.gbm)",
    )
    parser.add_argument(
        "--duration", type=int, default=30,
        help="How many seconds to consume (default: 30)",
    )
    args = parser.parse_args()

    load_env()  # Load from .env if it exists

    client_id = os.environ.get("GCN_CLIENT_ID", "")
    client_secret = os.environ.get("GCN_CLIENT_SECRET", "")
    if not client_id or not client_secret:
        print("ERROR: GCN_CLIENT_ID and GCN_CLIENT_SECRET must be set")
        sys.exit(1)

    try:
        from gcn_kafka import Consumer
    except ImportError:
        print("ERROR: gcn-kafka not installed — pip install gcn-kafka")
        sys.exit(1)

    # Unique ephemeral group so we always read from earliest retained offset
    group_id = f"stargazer-diag-{os.getpid()}"
    consumer = Consumer(
        client_id=client_id,
        client_secret=client_secret,
        config={
            "group.id": group_id,
            "auto.offset.reset": "earliest",
            "enable.auto.commit": "false",
            "broker.address.family": "v4",
        },
    )

    # Discover topics
    meta = consumer.list_topics(timeout=15)
    all_topics = sorted(t for t in meta.topics if t.startswith("gcn.notices."))
    print(f"Found {len(all_topics)} GCN notice topics on Kafka")

    if args.filter:
        test_topics = [t for t in all_topics if args.filter in t]
        print(f"Filtered to {len(test_topics)} topic(s) matching '{args.filter}'")
    else:
        test_topics = all_topics

    if not test_topics:
        print("No matching topics found.")
        consumer.close()
        sys.exit(0)

    for t in test_topics:
        print(f"  {t}")

    consumer.subscribe(test_topics)
    print(f"\nConsuming for {args.duration}s...")

    counts: dict[str, int] = {}
    first_seen: dict[str, dict] = {}
    latest_time: dict[str, str] = {}
    null_counts = 0

    end = time.time() + args.duration
    while time.time() < end:
        msgs = consumer.consume(num_messages=100, timeout=5.0)
        for msg in msgs:
            if msg.error():
                continue

            topic = msg.topic()
            raw = msg.value()

            # Handle null/tombstone messages
            if raw is None:
                null_counts += 1
                continue

            try:
                data = json.loads(raw)
            except (json.JSONDecodeError, UnicodeDecodeError):
                null_counts += 1
                continue

            if not isinstance(data, dict):
                null_counts += 1
                continue

            counts[topic] = counts.get(topic, 0) + 1

            # Track trigger time for recency
            trigger = (
                data.get("trigger_time", "")
                or data.get("event_tstart", "")
                or ""
            )
            if trigger and (topic not in latest_time or trigger > latest_time[topic]):
                latest_time[topic] = str(trigger)

            # Store first message details per topic
            if topic not in first_seen:
                first_seen[topic] = {
                    "trigger_time": data.get("trigger_time", "N/A"),
                    "id": data.get("id", "N/A"),
                }

    consumer.close()

    # Report
    print("\n" + "=" * 60)
    print("MESSAGE COUNTS BY TOPIC")
    print("=" * 60)

    total = 0
    for topic in sorted(counts, key=lambda t: -counts[t]):
        c = counts[topic]
        total += c
        latest = latest_time.get(topic, "unknown")
        print(f"  {c:>5}  {topic}")
        print(f"         latest trigger: {latest}")

    if null_counts:
        print(f"\n  {null_counts:>5}  (null/non-dict messages skipped)")

    if not counts:
        print("  (no valid messages received)")
        print("\n  Possible causes:")
        print("  - Kafka rebalance took longer than the scan duration")
        print("  - Topics genuinely have no retained messages")
        print("  - Try --duration 60 for a longer scan")

    print(f"\nTotal valid messages: {total}")
    print(f"Null/bad messages:   {null_counts}")


if __name__ == "__main__":
    main()
