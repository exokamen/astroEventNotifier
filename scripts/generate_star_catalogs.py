#!/usr/bin/env python3
"""Generate tiered star catalogs from the Hipparcos catalogue via VizieR TAP.

Outputs three files under assets/data/:
  bright_stars.json   — named stars mag ≤ 5.5  (full {hip,name,ra,dec,vmag})
  stars_medium.json   — compact [ra, dec, mag]  for 5.5 < mag ≤ 7.0
  stars_deep.json     — compact [ra, dec, mag]  for 7.0 < mag ≤ 10.0
"""

import csv
import io
import json
import os
import ssl
import sys
import urllib.parse
import urllib.request

VIZIER_TAP = "https://tapvizier.cds.unistra.fr/TAPVizieR/tap/sync"
OUT_DIR = os.path.join(os.path.dirname(__file__), "..", "assets", "data")


def query_vizier_csv(adql: str, maxrec: int = 200_000) -> list[dict]:
    """Execute an ADQL query against VizieR TAP and return rows as dicts."""
    params = urllib.parse.urlencode({
        "REQUEST": "doQuery",
        "LANG": "ADQL",
        "FORMAT": "csv",
        "MAXREC": str(maxrec),
        "QUERY": adql,
    })
    url = f"{VIZIER_TAP}?{params}"
    print(f"  → {adql[:100]}…")

    req = urllib.request.Request(url)
    req.add_header("User-Agent", "StarGAZER-catalog-gen/1.0")
    # macOS Python often lacks the system CA bundle; fall back to certifi or
    # unverified context for this one-off scientific data fetch.
    try:
        import certifi
        ctx = ssl.create_default_context(cafile=certifi.where())
    except ImportError:
        ctx = ssl.create_default_context()
        ctx.load_default_certs()
    try:
        with urllib.request.urlopen(req, timeout=300, context=ctx) as resp:
            text = resp.read().decode("utf-8")
    except urllib.error.URLError:
        # Last resort: skip verification (acceptable for public catalog data)
        ctx = ssl.create_default_context()
        ctx.check_hostname = False
        ctx.verify_mode = ssl.CERT_NONE
        with urllib.request.urlopen(req, timeout=300, context=ctx) as resp:
            text = resp.read().decode("utf-8")

    # VizieR CSV may start with comment lines beginning with '#'
    lines = [ln for ln in text.splitlines() if not ln.startswith("#")]
    reader = csv.DictReader(io.StringIO("\n".join(lines)))
    return list(reader)


def main():
    # ------------------------------------------------------------------
    # 1. Load existing bright_stars.json for proper names
    # ------------------------------------------------------------------
    bright_path = os.path.join(OUT_DIR, "bright_stars.json")
    if os.path.exists(bright_path):
        with open(bright_path) as f:
            existing = json.load(f)
        name_map: dict[int, str] = {
            s["hip"]: s["name"] for s in existing if s.get("name")
        }
        print(f"Loaded {len(name_map)} star names from existing catalog.")
    else:
        name_map = {}
        print("No existing bright_stars.json found; names will be empty.")

    # ------------------------------------------------------------------
    # 2. Query Hipparcos via VizieR TAP
    # ------------------------------------------------------------------
    print("Querying Hipparcos (I/239/hip_main) for Vmag ≤ 10.0 …")
    rows = query_vizier_csv(
        'SELECT HIP, RAICRS, DEICRS, Vmag '
        'FROM "I/239/hip_main" '
        'WHERE Vmag IS NOT NULL AND Vmag <= 10.0',
        maxrec=200_000,
    )
    print(f"  received {len(rows)} rows")

    # Parse into tuples
    stars: list[tuple[int, float, float, float]] = []
    for r in rows:
        try:
            hip = int(r["HIP"].strip())
            ra = float(r["RAICRS"].strip())
            dec = float(r["DEICRS"].strip())
            vmag = float(r["Vmag"].strip())
            stars.append((hip, ra, dec, vmag))
        except (ValueError, KeyError):
            continue

    print(f"  parsed {len(stars)} stars")

    # ------------------------------------------------------------------
    # 3. Split into three tiers
    # ------------------------------------------------------------------
    bright: list[dict] = []
    medium: list[list[float]] = []
    deep: list[list[float]] = []

    for hip, ra, dec, vmag in sorted(stars, key=lambda s: s[3]):
        if vmag <= 5.5:
            bright.append({
                "hip": hip,
                "name": name_map.get(hip, ""),
                "ra": round(ra, 6),
                "dec": round(dec, 6),
                "vmag": round(vmag, 2),
            })
        elif vmag <= 7.0:
            medium.append([round(ra, 5), round(dec, 5), round(vmag, 2)])
        else:
            deep.append([round(ra, 5), round(dec, 5), round(vmag, 2)])

    print(f"\n  Bright (≤5.5):  {len(bright):>6,} stars")
    print(f"  Medium (5.5–7): {len(medium):>6,} stars")
    print(f"  Deep   (7–10):  {len(deep):>6,} stars")

    # ------------------------------------------------------------------
    # 4. Write JSON files
    # ------------------------------------------------------------------
    os.makedirs(OUT_DIR, exist_ok=True)

    with open(bright_path, "w") as f:
        json.dump(bright, f, separators=(",", ":"))
    print(f"\n  {bright_path}  ({os.path.getsize(bright_path):,} bytes)")

    med_path = os.path.join(OUT_DIR, "stars_medium.json")
    with open(med_path, "w") as f:
        json.dump(medium, f, separators=(",", ":"))
    print(f"  {med_path}  ({os.path.getsize(med_path):,} bytes)")

    deep_path = os.path.join(OUT_DIR, "stars_deep.json")
    with open(deep_path, "w") as f:
        json.dump(deep, f, separators=(",", ":"))
    print(f"  {deep_path}  ({os.path.getsize(deep_path):,} bytes)")

    print("\nDone ✓")


if __name__ == "__main__":
    main()
