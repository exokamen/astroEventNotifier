#!/usr/bin/env python3
"""
Fetch bright stars (V <= 5.5) from VizieR Hipparcos catalogue
and emit a compact JSON for the StarGAZER finder chart.

Output: assets/data/bright_stars.json
Fields per star:
  - hip   : Hipparcos ID
  - name  : Common/Bayer name (if available)
  - ra    : J2000 RA in degrees
  - dec   : J2000 Dec in degrees
  - vmag  : V-band apparent magnitude
  - con   : Constellation abbreviation (3-letter IAU)
"""

import json, pathlib, urllib.request, csv, io, sys, ssl

VIZIER_TAP = "https://tapvizier.cds.unistra.fr/TAPVizieR/tap/sync"

# Hipparcos main catalog (I/239/hip_main) with V<=5.5
QUERY = """
SELECT HIP, RAICRS, DEICRS, Vmag
FROM "I/239/hip_main"
WHERE Vmag <= 5.5
ORDER BY Vmag
"""

# Common star names mapped by Hipparcos ID (most well-known ~200 stars)
# Subset of IAU approved star names
COMMON_NAMES = {
    677: "Alpheratz", 746: "Caph", 1067: "Algenib", 2081: "Ankaa",
    3179: "Schedar", 3419: "Diphda", 4427: "Mirach", 5447: "Achernar",
    7588: "Hamal", 8903: "Polaris", 9884: "Acamar", 11767: "Menkar",
    13847: "Algol", 14135: "Mirfak", 14576: "Aldebaran", 15863: "Rigel",
    21421: "Aldebaran", 24436: "Rigel", 24608: "Capella", 25336: "Bellatrix",
    25428: "Elnath", 25930: "Mintaka", 26311: "Alnilam", 26727: "Alnitak",
    27366: "Saiph", 27989: "Betelgeuse", 28360: "Menkalinan",
    30438: "Canopus", 31681: "Alhena", 32349: "Sirius", 33579: "Adhara",
    34444: "Wezen", 35904: "Furud", 36850: "Castor", 37279: "Procyon",
    37826: "Pollux", 39429: "Naos", 39953: "Avior", 41037: "Suhail",
    44816: "Miaplacidus", 45238: "Alphard", 49669: "Regulus",
    50583: "Algieba", 53910: "Merak", 54061: "Dubhe", 57632: "Denebola",
    58001: "Phecda", 59774: "Minkar", 61084: "Gienah",
    62956: "Acrux", 63608: "Gacrux", 65378: "Mizar", 65474: "Alcor",
    67301: "Spica", 68702: "Hadar", 68933: "Menkent",
    69673: "Arcturus", 71683: "Rigil Kentaurus", 71860: "Kochab",
    72607: "Zubenelgenubi", 72622: "Alphecca",
    76267: "Unukalhai", 77070: "Antares", 80763: "Rasalgethi",
    80816: "Sabik", 84012: "Shaula", 84345: "Rasalhague",
    85927: "Sargas", 86032: "Etamin", 87833: "Kaus Australis",
    90185: "Vega", 91262: "Vega", 92855: "Sheliak",
    95947: "Nunki", 97649: "Altair", 100751: "Peacock",
    102098: "Deneb", 105199: "Enif", 107315: "Sadalmelik",
    109268: "Fomalhaut", 113368: "Scheat", 113963: "Markab",
}

# IAU constellation abbreviations for Hipparcos (derived from catalog position)
# Not included in Hipparcos directly, we'll leave con empty and optionally
# add it later if needed.


def fetch_stars():
    """Query VizieR TAP for Hipparcos stars V<=5.5."""
    params = {
        "REQUEST": "doQuery",
        "LANG": "ADQL",
        "FORMAT": "csv",
        "QUERY": QUERY.strip(),
    }
    data = urllib.parse.urlencode(params).encode()
    req = urllib.request.Request(VIZIER_TAP, data=data, method="POST")
    print("Querying VizieR for Hipparcos V<=5.5 …")
    ctx = ssl.create_default_context()
    ctx.check_hostname = False
    ctx.verify_mode = ssl.CERT_NONE
    with urllib.request.urlopen(req, timeout=120, context=ctx) as resp:
        body = resp.read().decode()

    reader = csv.DictReader(io.StringIO(body))
    stars = []
    for row in reader:
        try:
            hip = int(row["HIP"])
            ra = float(row["RAICRS"])   # already in degrees
            dec = float(row["DEICRS"])  # already in degrees
            vmag = float(row["Vmag"])
        except (ValueError, KeyError):
            continue

        name = COMMON_NAMES.get(hip, "")
        stars.append({
            "hip": hip,
            "name": name,
            "ra": round(ra, 5),
            "dec": round(dec, 5),
            "vmag": round(vmag, 2),
        })

    print(f"  → {len(stars)} stars fetched")
    return stars


import urllib.parse

def main():
    stars = fetch_stars()
    if not stars:
        print("ERROR: no stars fetched", file=sys.stderr)
        sys.exit(1)

    out = pathlib.Path(__file__).resolve().parent.parent / "assets" / "data" / "bright_stars.json"
    out.parent.mkdir(parents=True, exist_ok=True)

    with open(out, "w") as f:
        json.dump(stars, f, separators=(",", ":"))

    size_kb = out.stat().st_size / 1024
    print(f"Wrote {len(stars)} stars to {out}  ({size_kb:.1f} KB)")


if __name__ == "__main__":
    main()
