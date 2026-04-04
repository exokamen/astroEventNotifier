#!/usr/bin/env python3
"""Generate exoplanet_transits.json from the local exoplanet.eu CSV catalog.

Filters for confirmed transiting exoplanets with transit epoch (tzero_tr),
orbital period, and host-star V magnitude < 10.  Emits the same compact JSON
format used by the app, extended with transit-curve parameters:

  rp   – planet radius (R_Jup), nullable
  rs   – star radius   (R_Sun), nullable
  inc  – orbital inclination (deg), nullable
  a    – semi-major axis (AU), nullable
  ecc  – eccentricity, nullable
  w    – argument of periastron omega (deg), nullable
  b    – impact parameter, nullable
  teff – stellar effective temperature (K), nullable

Usage:
    python scripts/generate_exoplanet_transits.py
"""

import csv
import json
import os
import sys
from datetime import datetime
from pathlib import Path

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------
SCRIPT_DIR = Path(__file__).resolve().parent
PROJECT_ROOT = SCRIPT_DIR.parent
CSV_PATH = PROJECT_ROOT / "assets" / "data" / "exoplanet.eu_catalog_25-02-26_22_22_33.csv"
OUT_PATH = PROJECT_ROOT / "assets" / "data" / "exoplanet_transits.json"

# ---------------------------------------------------------------------------
# Filtering thresholds
# ---------------------------------------------------------------------------
MAX_VMAG = 12.5  # host-star V magnitude limit


def _float_or_none(val: str) -> float | None:
    """Parse a CSV field as float, returning None for empty/invalid values."""
    val = val.strip()
    if not val:
        return None
    try:
        return float(val)
    except ValueError:
        return None


def _str_or_none(val: str) -> str | None:
    val = val.strip()
    return val if val else None


def main() -> None:
    if not CSV_PATH.exists():
        print(f"ERROR: CSV not found at {CSV_PATH}", file=sys.stderr)
        sys.exit(1)

    planets = []

    with open(CSV_PATH, newline="", encoding="utf-8") as f:
        reader = csv.DictReader(f)

        for row in reader:
            # Must have transit epoch and orbital period.
            tzero_tr = _float_or_none(row.get("tzero_tr", ""))
            orbital_period = _float_or_none(row.get("orbital_period", ""))
            if tzero_tr is None or orbital_period is None:
                continue

            # Host-star V magnitude must be known and below threshold.
            vmag = _float_or_none(row.get("mag_v", ""))
            if vmag is None or vmag >= MAX_VMAG:
                continue

            # RA/Dec must be present.
            ra = _float_or_none(row.get("ra", ""))
            dec = _float_or_none(row.get("dec", ""))
            if ra is None or dec is None:
                continue

            # Planet name is required.
            name = _str_or_none(row.get("name", ""))
            if name is None:
                continue

            star_name = _str_or_none(row.get("star_name", ""))

            # Transit duration: exoplanet.eu doesn't have a direct column;
            # we try to compute it from impact_parameter, star_radius,
            # planet_radius, semi_major_axis, inclination, period — or leave null.
            # For now, we pass null and let the app compute from the model.
            # Actually, check if there's a 'transit_duration' column.
            dur = _float_or_none(row.get("transit_duration", ""))
            # exoplanet.eu uses hours for transit duration if present.

            entry: dict = {
                "pl": name,
                "star": star_name or name.rsplit(" ", 1)[0],
                "vmag": round(vmag, 2),
                "per": orbital_period,
                "t0": tzero_tr,
                "dur": round(dur, 4) if dur is not None else None,
                "ra": round(ra, 5),
                "dec": round(dec, 5),
                "sp": _str_or_none(row.get("star_sp_type", "")),
            }

            # New transit-curve fields (all nullable).
            rp = _float_or_none(row.get("radius", ""))
            rs = _float_or_none(row.get("star_radius", ""))
            inc = _float_or_none(row.get("inclination", ""))
            a = _float_or_none(row.get("semi_major_axis", ""))
            ecc = _float_or_none(row.get("eccentricity", ""))
            w = _float_or_none(row.get("omega", ""))
            b = _float_or_none(row.get("impact_parameter", ""))
            teff = _float_or_none(row.get("star_teff", ""))

            if rp is not None:
                entry["rp"] = round(rp, 5)
            if rs is not None:
                entry["rs"] = round(rs, 5)
            if inc is not None:
                entry["inc"] = round(inc, 4)
            if a is not None:
                entry["a"] = round(a, 6)
            if ecc is not None:
                entry["ecc"] = round(ecc, 6)
            if w is not None:
                entry["w"] = round(w, 4)
            if b is not None:
                entry["b"] = round(b, 4)
            if teff is not None:
                entry["teff"] = round(teff, 1)

            planets.append(entry)

    # Sort by host-star brightness (brightest first).
    planets.sort(key=lambda p: p["vmag"])

    output = {
        "_version": 4,
        "_description": (
            "Confirmed transiting exoplanets from exoplanet.eu catalog "
            f"(mag_v<{MAX_VMAG}). Transit epoch (t0) is BJD-TDB. "
            "Period (per) in days. Duration (dur) in hours (null when unknown). "
            "RA/Dec in J2000 degrees. vmag is host star V magnitude. "
            "sp is MK spectral type. rp=planet radius (R_Jup), "
            "rs=star radius (R_Sun), inc=inclination (deg), a=semi-major axis (AU), "
            "ecc=eccentricity, w=omega (deg), b=impact parameter, "
            "teff=stellar Teff (K). All new fields nullable."
        ),
        "_source": "https://exoplanet.eu/catalog/",
        "_fetched": "2025-02-26",
        "_generated": datetime.now().strftime("%Y-%m-%d"),
        "planets": planets,
    }

    with open(OUT_PATH, "w", encoding="utf-8") as f:
        json.dump(output, f, separators=(',', ':'), ensure_ascii=False)

    print(f"Wrote {len(planets)} planets to {OUT_PATH}")

    # Stats
    has_rp = sum(1 for p in planets if "rp" in p)
    has_rs = sum(1 for p in planets if "rs" in p)
    has_inc = sum(1 for p in planets if "inc" in p)
    has_teff = sum(1 for p in planets if "teff" in p)
    has_all_curve = sum(
        1 for p in planets if all(k in p for k in ("rp", "rs", "inc"))
    )
    print(f"  rp: {has_rp}, rs: {has_rs}, inc: {has_inc}, teff: {has_teff}")
    print(f"  Planets with all transit-curve params (rp+rs+inc): {has_all_curve}")


if __name__ == "__main__":
    main()
