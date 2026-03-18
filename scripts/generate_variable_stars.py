#!/usr/bin/env python3
"""Generate variable_stars.json from the GCVS catalog via VizieR TAP/ADQL.

Queries all periodic variable stars with V_peak < 10 and a defined epoch,
then enriches the brightest ones with common names from the VSX API.
"""

import csv
import io
import json
import os
import re
import ssl
import time
import urllib.parse
import urllib.request

# Work around macOS SSL certificate issue
_ctx = ssl.create_default_context()
_ctx.check_hostname = False
_ctx.verify_mode = ssl.CERT_NONE

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------

# ADQL query against GCVS on VizieR.
# Selects all entries with maxMag < 10 AND Period > 0 AND Epoch defined.
# Also includes SRB (semiregular B) with period > 0 since user wants them.
ADQL_QUERY = """
SELECT GCVS, VarType, magMax, Min1, flt,
       Epoch, Period, SpType, RAJ2000, DEJ2000
FROM "B/gcvs/gcvs_cat"
WHERE magMax < 10 AND Period > 0 AND Epoch IS NOT NULL
ORDER BY magMax ASC
"""

TAP_URL = "http://tapvizier.cds.unistra.fr/TAPVizieR/tap/sync"

VSX_URL = "https://vsx.aavso.org/index.php?view=api.object&ident={}&format=json"

# Variable types whose epoch represents MAXIMUM brightness
MAX_EPOCH_TYPES = {
    "M", "M:", "SR", "SRA", "SRB", "SRC", "SRD", "SR:",
    "DCEP", "DCEPS", "DCEP(B)", "DCEP:", "CEP", "CEP:",
    "CW", "CWA", "CWB", "CW:",
    "RR", "RRAB", "RRC", "RRD", "RR:",
    "DSCT", "DSCTC", "DSCT:",
    "BCEP", "BCEP:",
    "RVA", "RVB", "RV", "RV:",
    "GDOR", "GDOR:", "SPB", "SPB:",
    "LPB", "PVTEL", "PVTEL:",
    "ACYG", "SDOR", "ZZA", "ZZB", "ZZO",
    "SXPHE", "SXPHE:",
}

# Variable types whose epoch represents MINIMUM brightness (eclipsing)
MIN_EPOCH_TYPES = {
    "EA", "EA/DM", "EA/DS", "EA/D", "EA/SD", "EA/RS", "EA/GS", "EA/KE",
    "EA:", "EA/D:", "EA/SD:",
    "EB", "EB/KE", "EB/GS", "EB/DM", "EB/DS", "EB:", "EB/SD",
    "EW", "EW/KE", "EW/KW", "EW:", "EW/DW",
    "E", "E:", "EP", "ELL",
}

# Human-readable type labels
TYPE_LABELS = {
    "M": "Mira",
    "SRA": "Semiregular",
    "SRB": "Semiregular",
    "SRC": "Semiregular",
    "SRD": "Semiregular",
    "SR": "Semiregular",
    "DCEP": "Cepheid",
    "DCEPS": "Cepheid (s-type)",
    "DCEP(B)": "Cepheid",
    "CEP": "Cepheid",
    "CW": "Type II Cepheid",
    "CWA": "Type II Cepheid",
    "CWB": "Type II Cepheid",
    "RRAB": "RR Lyrae",
    "RRC": "RR Lyrae",
    "RRD": "RR Lyrae",
    "RR": "RR Lyrae",
    "DSCT": "δ Scuti",
    "DSCTC": "δ Scuti",
    "BCEP": "β Cephei",
    "SXPHE": "SX Phoenicis",
    "RVA": "RV Tauri",
    "RVB": "RV Tauri",
    "RV": "RV Tauri",
    "GDOR": "γ Doradus",
    "SPB": "Slowly pulsating B",
    "LPB": "Long-period B",
    "PVTEL": "PV Telescopii",
    "ACYG": "α Cygni",
    "SDOR": "S Doradus",
    "ACV": "α² CVn",
    "EA": "Eclipsing (Algol)",
    "EA/DM": "Eclipsing (Algol)",
    "EA/DS": "Eclipsing (Algol)",
    "EA/D": "Eclipsing (Algol)",
    "EA/SD": "Eclipsing (Algol)",
    "EA/RS": "Eclipsing (Algol)",
    "EA/GS": "Eclipsing (Algol)",
    "EA/KE": "Eclipsing (Algol)",
    "EB": "Eclipsing (β Lyr)",
    "EB/KE": "Eclipsing (β Lyr)",
    "EB/GS": "Eclipsing (β Lyr)",
    "EB/DM": "Eclipsing (β Lyr)",
    "EB/DS": "Eclipsing (β Lyr)",
    "EB/SD": "Eclipsing (β Lyr)",
    "EW": "Eclipsing (W UMa)",
    "EW/KE": "Eclipsing (W UMa)",
    "EW/KW": "Eclipsing (W UMa)",
    "EW/DW": "Eclipsing (W UMa)",
    "E": "Eclipsing",
    "EP": "Eclipsing",
    "ELL": "Ellipsoidal",
    "BY": "BY Dra (rotational)",
    "RS": "RS CVn",
    "ROT": "Rotational",
}

# Well-known common names for the brightest variable stars
COMMON_NAMES = {
    "omi Cet": "Mira",
    "bet Per": "Algol",
    "del Cep": "Delta Cephei",
    "alf Ori": "Betelgeuse",
    "khi Cyg": "Chi Cygni",
    "bet Lyr": "Sheliak",
    "alf UMi": "Polaris",
    "eta Aql": "Eta Aquilae",
    "alf CrB": "Alphecca",
    "zet Gem": "Zeta Geminorum",
    "bet Dor": "Beta Doradus",
    "mu. Cep": "Garnet Star",
    "alf Her": "Rasalgethi",
    "alf Vir": "Spica",
    "bet Aur": "Menkalinan",
    "del Ori": "Mintaka",
    "del Cap": "Delta Capricorni",
    "rho Pup": "Rho Puppis",
    "alf Sco": "Antares",
    "eps Aur": "Epsilon Aurigae",
    "lam Sco": "Shaula",
    "eps UMa": "Alioth",
    "W Vir": "W Virginis",
    "R Leo": "R Leonis",
    "R Hya": "R Hydrae",
    "R Car": "R Carinae",
    "R Cas": "R Cassiopeiae",
    "T Cep": "T Cephei",
    "l Car": "l Carinae",
    "R Hor": "R Horologium",
    "U Ori": "U Orionis",
    "R Ser": "R Serpentis",
    "R Aql": "R Aquilae",
    "S CrB": "S Coronae Borealis",
    "U Cyg": "U Cygni",
    "R Cyg": "R Cygni",
    "V Boo": "V Bootis",
    "R Boo": "R Bootis",
    "RR Lyr": "RR Lyrae",
}


def fetch_url(url, retries=3):
    """Fetch URL content as string."""
    for attempt in range(retries):
        try:
            req = urllib.request.Request(
                url, headers={"User-Agent": "StarGAZER/1.0"}
            )
            with urllib.request.urlopen(req, timeout=60, context=_ctx) as resp:
                return resp.read().decode("utf-8")
        except Exception as e:
            print(f"  Attempt {attempt + 1} failed: {e}")
            if attempt < retries - 1:
                time.sleep(2)
    return None


def query_vizier_tap():
    """Query GCVS via VizieR TAP and return parsed rows."""
    print("Querying VizieR TAP for GCVS periodic variables with magMax < 10...")
    params = urllib.parse.urlencode(
        {
            "REQUEST": "doQuery",
            "LANG": "ADQL",
            "FORMAT": "csv",
            "QUERY": ADQL_QUERY.strip(),
        }
    )
    url = f"{TAP_URL}?{params}"
    text = fetch_url(url)
    if not text:
        print("  FAILED to query VizieR TAP")
        return []

    reader = csv.DictReader(io.StringIO(text))
    rows = list(reader)
    print(f"  Got {len(rows)} rows from GCVS")
    return rows


def classify_epoch_type(var_type):
    """Return 'max' or 'min' based on the variable type."""
    vt = var_type.strip().rstrip(":")
    if vt in MIN_EPOCH_TYPES:
        return "min"
    # Check compound types like "ELL+BCEP"
    parts = re.split(r"[+/|]", vt)
    for p in parts:
        if p.strip() in MIN_EPOCH_TYPES:
            return "min"
    return "max"


def get_type_label(var_type):
    """Return human-readable label for a GCVS variable type."""
    vt = var_type.strip().rstrip(":")
    if vt in TYPE_LABELS:
        return TYPE_LABELS[vt]
    # Try base type for compound types like "M+SR"
    parts = re.split(r"[+/|]", vt)
    for p in parts:
        p = p.strip()
        if p in TYPE_LABELS:
            return TYPE_LABELS[p]
    # For types with ":" suffix
    if vt + ":" in TYPE_LABELS:
        return TYPE_LABELS[vt + ":"]
    return vt  # fallback to raw type code


def is_srb(var_type):
    """Check if this is a semiregular B star."""
    vt = var_type.strip().rstrip(":")
    return vt == "SRB" or vt.startswith("SRB")


def parse_magnitude(mag_str, flag_str=""):
    """Parse a GCVS magnitude string, handling amplitude flags."""
    if not mag_str or mag_str.strip() == "":
        return None
    try:
        return float(mag_str.strip())
    except ValueError:
        return None


def parse_gcvs_row(row):
    """Parse a single GCVS CSV row into a variable star dict."""
    try:
        name = row.get("GCVS", "").strip()
        if not name:
            return None

        var_type = row.get("VarType", "").strip()
        if not var_type:
            return None

        mag_max = parse_magnitude(row.get("magMax", ""))
        if mag_max is None or mag_max >= 10.0:
            return None

        ra = row.get("RAJ2000", "").strip()
        dec = row.get("DEJ2000", "").strip()
        if not ra or not dec:
            return None

        try:
            ra_deg = float(ra)
            dec_deg = float(dec)
        except ValueError:
            return None

        period_str = row.get("Period", "").strip()
        epoch_str = row.get("Epoch", "").strip()
        if not period_str or not epoch_str:
            return None

        try:
            period = float(period_str)
            # GCVS epoch omits the leading "24" — it's JD - 2400000
            epoch_raw = float(epoch_str)
            epoch_jd = epoch_raw + 2400000.0
        except ValueError:
            return None

        if period <= 0:
            return None

        min_mag = parse_magnitude(row.get("Min1", ""))
        band = row.get("flt", "V").strip() or "V"
        sp_type = row.get("SpType", "").strip() or None

        # Skip non-visual bands for magnitude filtering
        # (K-band stars like WX Psc would be misleadingly bright)
        if band in ("K", "J", "H", "L"):
            return None

        epoch_type = classify_epoch_type(var_type)
        type_label = get_type_label(var_type)
        common = COMMON_NAMES.get(name)

        # Note for SRB stars
        note = None
        if is_srb(var_type):
            note = "Semiregular variable; period and predicted times are approximate."

        result = {
            "name": name,
            "type": var_type,
            "typeLabel": type_label,
            "per": round(period, 6),
            "epoch": round(epoch_jd, 4),
            "epochType": epoch_type,
            "maxMag": round(mag_max, 2),
            "ra": round(ra_deg, 5),
            "dec": round(dec_deg, 5),
            "band": band,
        }

        if common:
            result["common"] = common
        if min_mag is not None:
            result["minMag"] = round(min_mag, 2)
        if sp_type:
            result["sp"] = sp_type
        if note:
            result["note"] = note

        return result

    except Exception as e:
        print(f"  Error parsing row: {e}")
        return None


def enrich_with_vsx(stars, max_enrichments=100):
    """Enrich the brightest stars with constellation from VSX API."""
    print(f"Enriching top {max_enrichments} stars with VSX data...")
    enriched = 0
    for star in stars[:max_enrichments]:
        name = star["name"]
        encoded = urllib.parse.quote(name)
        url = VSX_URL.format(encoded)
        try:
            text = fetch_url(url, retries=1)
            if text:
                data = json.loads(text)
                obj = data.get("VSXObject", {})
                con = obj.get("Constellation", "")
                if con:
                    star["con"] = con
                # Update period/epoch if VSX has more recent values
                vsx_period = obj.get("Period")
                vsx_epoch = obj.get("Epoch")
                if vsx_period:
                    try:
                        star["per"] = round(float(vsx_period), 6)
                    except ValueError:
                        pass
                if vsx_epoch:
                    try:
                        star["epoch"] = round(float(vsx_epoch), 4)
                    except ValueError:
                        pass
                enriched += 1
        except Exception:
            pass
        time.sleep(0.3)  # be nice to AAVSO
    print(f"  Enriched {enriched} stars")


def main():
    rows = query_vizier_tap()
    if not rows:
        print("No data retrieved. Exiting.")
        return

    stars = []
    for row in rows:
        parsed = parse_gcvs_row(row)
        if parsed:
            stars.append(parsed)

    print(f"Parsed {len(stars)} valid variable stars")

    # Deduplicate by name (keep first = brightest since sorted by magMax)
    seen = set()
    unique = []
    for s in stars:
        if s["name"] not in seen:
            seen.add(s["name"])
            unique.append(s)
    stars = unique
    print(f"After deduplication: {len(stars)} stars")

    # Print type breakdown
    from collections import Counter
    types = Counter()
    for s in stars:
        types[s["typeLabel"]] += 1
    print("\nType breakdown:")
    for t, c in types.most_common(20):
        print(f"  {t}: {c}")

    # Enrich brightest with VSX data
    enrich_with_vsx(stars, max_enrichments=150)

    # Build output
    catalog = {
        "_version": 1,
        "_description": (
            "Periodic variable stars from the GCVS (General Catalogue of "
            "Variable Stars) with V_peak < 10 and defined period and epoch. "
            "Includes Mira, Cepheid, RR Lyrae, Delta Scuti, eclipsing binary, "
            "and other periodic types. Epoch type indicates whether the epoch "
            "represents maximum brightness ('max') or minimum/eclipse ('min')."
        ),
        "_source": "GCVS via VizieR TAP (B/gcvs/gcvs_cat), enriched with AAVSO VSX",
        "_generated": time.strftime("%Y-%m-%d"),
        "stars": stars,
    }

    out_path = os.path.join(
        os.path.dirname(__file__), "..", "assets", "data", "variable_stars.json"
    )
    out_path = os.path.normpath(out_path)

    with open(out_path, "w") as f:
        json.dump(catalog, f, indent=2, ensure_ascii=False)

    print(f"\nWritten {len(stars)} stars to {out_path}")
    file_size = os.path.getsize(out_path)
    print(f"File size: {file_size / 1024:.1f} KB")


if __name__ == "__main__":
    main()
