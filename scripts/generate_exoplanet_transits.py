#!/usr/bin/env python3
"""Generate exoplanet_transits.json from the NASA Exoplanet Archive TAP API.

This script generates a *bundled seed catalog* used as an offline fallback.
The app also fetches fresh data at runtime (see ExoplanetCatalogService).

Queries the Planetary Systems Composite Parameters table (pscomppars) for
confirmed transiting exoplanets with transit epoch, orbital period, RA/Dec,
and host-star V magnitude below MAX_VMAG.  Emits compact JSON.

Fields (all transit-curve fields nullable):
  pl   – planet name
  star – host star name
  vmag – host star V magnitude
  per  – orbital period (days)
  t0   – transit epoch (BJD-TDB)
  dur  – transit duration (hours), nullable
  ra   – J2000 RA (degrees)
  dec  – J2000 Dec (degrees)
  sp   – spectral type, nullable
  rp   – planet radius (R_Jup), nullable
  rs   – star radius (R_Sun), nullable
  inc  – orbital inclination (deg), nullable
  a    – semi-major axis (AU), nullable
  ecc  – eccentricity, nullable
  w    – argument of periastron omega (deg), nullable
  b    – impact parameter, nullable
  teff – stellar effective temperature (K), nullable

Usage:
    python scripts/generate_exoplanet_transits.py
"""

import json
import ssl
import sys
import urllib.error
import urllib.request
import urllib.parse
from datetime import datetime
from pathlib import Path

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------
SCRIPT_DIR = Path(__file__).resolve().parent
PROJECT_ROOT = SCRIPT_DIR.parent
OUT_PATH = PROJECT_ROOT / "assets" / "data" / "exoplanet_transits.json"

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
MAX_VMAG = 12.5  # host-star V magnitude limit

TAP_URL = "https://exoplanetarchive.ipac.caltech.edu/TAP/sync"

COLUMNS = (
    "pl_name,hostname,sy_vmag,pl_orbper,pl_tranmid,pl_trandur,"
    "ra,dec,st_spectype,pl_radj,st_rad,pl_orbincl,pl_orbsmax,"
    "pl_orbeccen,pl_orblper,pl_imppar,st_teff"
)

QUERY = (
    f"SELECT {COLUMNS} FROM pscomppars "
    f"WHERE tran_flag=1 "
    f"AND sy_vmag<{MAX_VMAG} "
    f"AND pl_tranmid is not null "
    f"AND pl_orbper is not null "
    f"AND ra is not null "
    f"AND dec is not null"
)


def _round_or_none(val, digits):
    """Round a value if not None."""
    if val is None:
        return None
    return round(val, digits)


def main() -> None:
    print(f"Querying NASA Exoplanet Archive (sy_vmag < {MAX_VMAG})…")
    params = urllib.parse.urlencode({"query": QUERY, "format": "json"})
    url = f"{TAP_URL}?{params}"

    try:
        with urllib.request.urlopen(url, timeout=120) as resp:
            raw = resp.read().decode("utf-8")
    except (ssl.SSLError, urllib.error.URLError):
        # Fallback for environments with incomplete CA bundles (e.g. macOS).
        ctx = ssl.create_default_context()
        ctx.check_hostname = False
        ctx.verify_mode = ssl.CERT_NONE
        print("  (SSL fallback: certificate verification disabled)")
        with urllib.request.urlopen(url, timeout=120, context=ctx) as resp:
            raw = resp.read().decode("utf-8")
    except Exception as e:
        print(f"ERROR: Failed to fetch from NASA Exoplanet Archive: {e}", file=sys.stderr)
        sys.exit(1)

    rows = json.loads(raw)
    print(f"  Received {len(rows)} rows from TAP API")

    planets = []
    for row in rows:
        name = row.get("pl_name")
        hostname = row.get("hostname")
        vmag = row.get("sy_vmag")
        per = row.get("pl_orbper")
        t0 = row.get("pl_tranmid")
        ra = row.get("ra")
        dec = row.get("dec")

        # All required fields must be present.
        if any(v is None for v in (name, vmag, per, t0, ra, dec)):
            continue

        entry = {
            "pl": name,
            "star": hostname or name.rsplit(" ", 1)[0],
            "vmag": round(vmag, 2),
            "per": per,
            "t0": t0,
            "dur": _round_or_none(row.get("pl_trandur"), 4),
            "ra": round(ra, 5),
            "dec": round(dec, 5),
            "sp": row.get("st_spectype"),
        }

        # Transit-curve fields (all nullable).
        rp = row.get("pl_radj")
        rs = row.get("st_rad")
        inc = row.get("pl_orbincl")
        a = row.get("pl_orbsmax")
        ecc = row.get("pl_orbeccen")
        w = row.get("pl_orblper")
        b = row.get("pl_imppar")
        teff = row.get("st_teff")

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
        "_version": 5,
        "_description": (
            "Confirmed transiting exoplanets from NASA Exoplanet Archive "
            f"(pscomppars, sy_vmag<{MAX_VMAG}). Transit epoch (t0) is BJD-TDB. "
            "Period (per) in days. Duration (dur) in hours (null when unknown). "
            "RA/Dec in J2000 degrees. vmag is host star V magnitude. "
            "sp is MK spectral type. rp=planet radius (R_Jup), "
            "rs=star radius (R_Sun), inc=inclination (deg), a=semi-major axis (AU), "
            "ecc=eccentricity, w=omega (deg), b=impact parameter, "
            "teff=stellar Teff (K). All transit-curve fields nullable."
        ),
        "_source": "https://exoplanetarchive.ipac.caltech.edu/TAP/sync",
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
