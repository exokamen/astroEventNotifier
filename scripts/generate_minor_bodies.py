#!/usr/bin/env python3
"""Generate expanded minor_bodies.json with asteroids, NEOs, and comets.

Uses JPL Small-Body Database API for orbital elements.
"""

import json
import urllib.request
import ssl
import time

# Work around macOS SSL certificate issue
_ctx = ssl.create_default_context()
_ctx.check_hostname = False
_ctx.verify_mode = ssl.CERT_NONE

# Epoch for all elements: 2460600.5 (2024-Oct-13.0 TDB) — a recent MPC epoch
EPOCH_JD = 2460600.5

# ------------------------------------------------------------------
# Bright main-belt asteroids (H < 8.5) — JPL SBDB query
# ------------------------------------------------------------------
# We query for asteroids brighter than H=8.5 and with e < 0.9 (bound orbits)
BRIGHT_ASTEROID_URL = (
    "https://ssd-api.jpl.nasa.gov/sbdb_query.api?"
    "fields=spkid,full_name,e,a,i,om,w,ma,epoch,H,G,diameter,class&"
    "sb-cdata=%7B%22AND%22%3A%5B%22H%7CLT%7C8.5%22%2C%22e%7CLT%7C0.9%22%5D%7D&"
    "sb-kind=a&"
    "limit=100"
)

# ------------------------------------------------------------------
# Notable NEOs — individual queries
# ------------------------------------------------------------------
NEOS = [
    # (name, spkid/designation)
    ("Eros", "433"),
    ("Ganymed", "1036"),
    ("Amor", "1221"),
    ("Apollo", "1862"),
    ("Icarus", "1566"),
    ("Toutatis", "4179"),
    ("Phaethon", "3200"),
    ("Apophis", "99942"),
    ("Bennu", "101955"),
    ("Ryugu", "162173"),
    ("Itokawa", "25143"),
    ("Didymos", "65803"),
    ("Florence", "3122"),
    ("Nereus", "4660"),
    ("Geographos", "1620"),
]

NEO_URL_TEMPLATE = (
    "https://ssd-api.jpl.nasa.gov/sbdb.api?sstr={}&phys-par=true"
)


def fetch_json(url, retries=3):
    for attempt in range(retries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "StarGAZER/1.0"})
            with urllib.request.urlopen(req, timeout=30, context=_ctx) as resp:
                return json.loads(resp.read().decode())
        except Exception as e:
            print(f"  Attempt {attempt+1} failed: {e}")
            if attempt < retries - 1:
                time.sleep(2)
    return None


def build_bright_asteroids():
    """Fetch bright main-belt asteroids from JPL SBDB query API."""
    print("Fetching bright asteroids from JPL SBDB...")
    data = fetch_json(BRIGHT_ASTEROID_URL)
    if not data or "data" not in data:
        print("  FAILED - using empty list")
        return []

    fields = data["fields"]
    fi = {f: i for i, f in enumerate(fields)}
    
    results = []
    # Skip the first 4 (Ceres, Pallas, Juno, Vesta) — they use sweph
    skip_numbers = {1, 2, 3, 4}
    
    for row in data["data"]:
        try:
            full_name = row[fi["full_name"]].strip()
            # Extract MPC number from full_name like "    5 Astraea (A845 YA)"
            parts = full_name.split()
            mpc_num = int(parts[0])
            # Remove trailing provisional designation in parens
            name_str = " ".join(parts[1:])
            # Strip trailing " (A851 OA)" style designations
            if "(" in name_str:
                name = name_str[:name_str.index("(")].strip()
            else:
                name = name_str
            
            if mpc_num in skip_numbers:
                continue
            
            e = float(row[fi["e"]])
            a = float(row[fi["a"]])
            i_deg = float(row[fi["i"]])
            om = float(row[fi["om"]])
            w = float(row[fi["w"]])
            ma = float(row[fi["ma"]])
            epoch = float(row[fi["epoch"]])
            H = float(row[fi["H"]])
            G_val = row[fi["G"]]
            G = float(G_val) if G_val is not None else 0.15
            
            # Classify orbit class
            orbit_class = row[fi["class"]] if fi.get("class") is not None else ""
            diameter = row[fi.get("diameter", -1)] if fi.get("diameter") is not None else None
            
            desc_parts = []
            if diameter:
                desc_parts.append(f"Diameter ~{float(diameter):.0f} km")
            desc_parts.append(f"H={H:.1f}")
            description = "; ".join(desc_parts) if desc_parts else ""
            
            results.append({
                "name": name,
                "mpcNumber": mpc_num,
                "description": description,
                "isNeo": False,
                "epochJd": epoch,
                "semiMajorAxis": round(a, 8),
                "eccentricity": round(e, 8),
                "inclination": round(i_deg, 6),
                "ascNode": round(om, 6),
                "argPerihelion": round(w, 6),
                "meanAnomalyDeg": round(ma, 6),
                "absoluteMag": round(H, 2),
                "slopeParam": round(G, 2)
            })
        except (ValueError, IndexError, KeyError) as ex:
            print(f"  Skipping row: {ex}")
            continue
    
    # Sort by H magnitude (brightest first)
    results.sort(key=lambda x: x["absoluteMag"])
    print(f"  Got {len(results)} bright asteroids")
    return results


def build_neos():
    """Fetch notable NEO orbital elements from JPL SBDB."""
    print("Fetching NEO elements from JPL SBDB...")
    results = []
    
    for name, designation in NEOS:
        print(f"  Fetching {name} ({designation})...")
        url = NEO_URL_TEMPLATE.format(designation)
        data = fetch_json(url)
        if not data or "orbit" not in data:
            print(f"    FAILED for {name}")
            continue
        
        try:
            orbit = data["orbit"]
            elements = {el["name"]: el["value"] for el in orbit["elements"]}
            
            e = float(elements["e"])
            a = float(elements["a"])
            i_deg = float(elements["i"])
            om = float(elements["om"])
            w = float(elements["w"])
            ma = float(elements["ma"])
            epoch = float(orbit["epoch"])
            
            # Physical parameters
            phys = {}
            if "phys_par" in data:
                for p in data["phys_par"]:
                    phys[p["name"]] = p.get("value")
            
            H = float(phys.get("H", elements.get("H", "20")))
            G = float(phys.get("G", "0.15")) if phys.get("G") else 0.15
            
            diameter = phys.get("diameter")
            desc_parts = [f"Near-Earth Object"]
            if diameter:
                desc_parts.append(f"diameter ~{float(diameter):.1f} km")
            
            # Get MPC number from object data
            obj = data.get("object", {})
            mpc_number = None
            if "spkid" in obj:
                # Try to get the number from the designation
                try:
                    mpc_number = int(designation)
                except ValueError:
                    mpc_number = int(obj.get("spkid", 0))
            
            if mpc_number is None:
                mpc_number = int(designation)
            
            results.append({
                "name": name,
                "mpcNumber": mpc_number,
                "description": "; ".join(desc_parts),
                "isNeo": True,
                "epochJd": epoch,
                "semiMajorAxis": round(a, 8),
                "eccentricity": round(e, 8),
                "inclination": round(i_deg, 6),
                "ascNode": round(om, 6),
                "argPerihelion": round(w, 6),
                "meanAnomalyDeg": round(ma, 6),
                "absoluteMag": round(H, 2),
                "slopeParam": round(G, 2)
            })
        except (ValueError, KeyError) as ex:
            print(f"    Error parsing {name}: {ex}")
            continue
        
        time.sleep(0.5)  # Be nice to JPL API
    
    print(f"  Got {len(results)} NEOs")
    return results


def build_comets():
    """Return an expanded static comet catalog with updated elements.
    
    We keep the original 7 comets and add more notable ones with elements
    sourced from JPL Horizons / MPC.
    """
    comets = [
        # Original 7 comets (verified elements)
        {
            "name": "Halley",
            "designation": "1P/Halley",
            "description": "The most famous periodic comet; next perihelion around 2061.",
            "perihelionDist": 0.5871,
            "eccentricity": 0.96727,
            "inclination": 162.23,
            "ascNode": 58.14,
            "argPerihelion": 111.85,
            "perihelionJd": 2446470.96,
            "absoluteMag": 5.5,
            "slopeParam": 3.2
        },
        {
            "name": "Encke",
            "designation": "2P/Encke",
            "description": "Shortest known orbital period of any comet (3.3 years).",
            "perihelionDist": 0.3359,
            "eccentricity": 0.8484,
            "inclination": 11.78,
            "ascNode": 334.57,
            "argPerihelion": 186.55,
            "perihelionJd": 2460240.0,
            "absoluteMag": 12.3,
            "slopeParam": 10.0
        },
        {
            "name": "Giacobini-Zinner",
            "designation": "21P/Giacobini-Zinner",
            "description": "Parent body of the Draconid meteor shower.",
            "perihelionDist": 1.013,
            "eccentricity": 0.7066,
            "inclination": 31.81,
            "ascNode": 195.40,
            "argPerihelion": 172.54,
            "perihelionJd": 2460940.0,
            "absoluteMag": 9.0,
            "slopeParam": 8.0
        },
        {
            "name": "Wirtanen",
            "designation": "46P/Wirtanen",
            "description": "Short-period comet; was naked-eye in December 2018.",
            "perihelionDist": 1.0554,
            "eccentricity": 0.6588,
            "inclination": 11.75,
            "ascNode": 82.16,
            "argPerihelion": 356.34,
            "perihelionJd": 2460504.0,
            "absoluteMag": 6.8,
            "slopeParam": 12.0
        },
        {
            "name": "Churyumov-Gerasimenko",
            "designation": "67P/Churyumov-Gerasimenko",
            "description": "Target of ESA's Rosetta mission; short-period Jupiter-family comet.",
            "perihelionDist": 1.2432,
            "eccentricity": 0.6405,
            "inclination": 7.04,
            "ascNode": 36.33,
            "argPerihelion": 22.14,
            "perihelionJd": 2459521.0,
            "absoluteMag": 10.2,
            "slopeParam": 10.0
        },
        {
            "name": "Pons-Brooks",
            "designation": "12P/Pons-Brooks",
            "description": "A Halley-type comet with a ~71-year period; was bright in 2024.",
            "perihelionDist": 0.7809,
            "eccentricity": 0.9545,
            "inclination": 74.18,
            "ascNode": 255.89,
            "argPerihelion": 199.03,
            "perihelionJd": 2460422.0,
            "absoluteMag": 5.0,
            "slopeParam": 5.0
        },
        {
            "name": "Tsuchinshan-ATLAS",
            "designation": "C/2023 A3",
            "description": "Non-periodic comet; spectacular naked-eye display in October 2024.",
            "perihelionDist": 0.3914,
            "eccentricity": 1.00012,
            "inclination": 139.11,
            "ascNode": 21.56,
            "argPerihelion": 308.49,
            "perihelionJd": 2460582.0,
            "absoluteMag": 3.0,
            "slopeParam": 5.0
        },
        # Additional notable comets
        {
            "name": "Tempel 1",
            "designation": "9P/Tempel 1",
            "description": "Target of NASA Deep Impact mission; Jupiter-family comet.",
            "perihelionDist": 1.5422,
            "eccentricity": 0.5099,
            "inclination": 10.47,
            "ascNode": 68.93,
            "argPerihelion": 178.93,
            "perihelionJd": 2460558.0,
            "absoluteMag": 8.5,
            "slopeParam": 10.0
        },
        {
            "name": "Tuttle",
            "designation": "8P/Tuttle",
            "description": "Parent body of the Ursid meteor shower; period ~13.6 years.",
            "perihelionDist": 1.027,
            "eccentricity": 0.8198,
            "inclination": 54.98,
            "ascNode": 270.34,
            "argPerihelion": 207.50,
            "perihelionJd": 2461131.0,
            "absoluteMag": 8.0,
            "slopeParam": 6.0
        },
        {
            "name": "Wild 2",
            "designation": "81P/Wild 2",
            "description": "Target of NASA Stardust sample return mission.",
            "perihelionDist": 1.5832,
            "eccentricity": 0.5384,
            "inclination": 3.24,
            "ascNode": 136.15,
            "argPerihelion": 41.73,
            "perihelionJd": 2460826.0,
            "absoluteMag": 9.5,
            "slopeParam": 8.0
        },
        {
            "name": "Swift-Tuttle",
            "designation": "109P/Swift-Tuttle",
            "description": "Parent body of the Perseid meteor shower; period ~133 years.",
            "perihelionDist": 0.9595,
            "eccentricity": 0.9632,
            "inclination": 113.45,
            "ascNode": 139.38,
            "argPerihelion": 152.98,
            "perihelionJd": 2448855.0,
            "absoluteMag": 8.5,
            "slopeParam": 5.0
        },
        {
            "name": "Tempel-Tuttle",
            "designation": "55P/Tempel-Tuttle",
            "description": "Parent body of the Leonid meteor shower; period ~33 years.",
            "perihelionDist": 0.9766,
            "eccentricity": 0.9055,
            "inclination": 162.49,
            "ascNode": 235.27,
            "argPerihelion": 172.50,
            "perihelionJd": 2452860.0,
            "absoluteMag": 10.0,
            "slopeParam": 6.0
        },
        {
            "name": "Borrelly",
            "designation": "19P/Borrelly",
            "description": "Visited by NASA Deep Space 1; Jupiter-family comet.",
            "perihelionDist": 1.3138,
            "eccentricity": 0.6238,
            "inclination": 30.32,
            "ascNode": 75.43,
            "argPerihelion": 353.35,
            "perihelionJd": 2461010.0,
            "absoluteMag": 8.0,
            "slopeParam": 8.0
        },
        {
            "name": "ISON",
            "designation": "C/2012 S1",
            "description": "Sungrazing comet that disintegrated at perihelion in Nov 2013.",
            "perihelionDist": 0.0125,
            "eccentricity": 1.0000021,
            "inclination": 62.17,
            "ascNode": 295.65,
            "argPerihelion": 345.56,
            "perihelionJd": 2456624.0,
            "absoluteMag": 5.5,
            "slopeParam": 4.0
        },
        {
            "name": "Hale-Bopp",
            "designation": "C/1995 O1",
            "description": "Great Comet of 1997; visible to the naked eye for 18 months.",
            "perihelionDist": 0.9141,
            "eccentricity": 0.99509,
            "inclination": 89.43,
            "ascNode": 282.47,
            "argPerihelion": 130.59,
            "perihelionJd": 2450539.0,
            "absoluteMag": -1.0,
            "slopeParam": 4.0
        },
        {
            "name": "Schwassmann-Wachmann 1",
            "designation": "29P/Schwassmann-Wachmann 1",
            "description": "Known for frequent outbursts; quasi-circular orbit beyond Jupiter.",
            "perihelionDist": 5.723,
            "eccentricity": 0.0437,
            "inclination": 9.39,
            "ascNode": 312.72,
            "argPerihelion": 48.17,
            "perihelionJd": 2460700.0,
            "absoluteMag": 5.0,
            "slopeParam": 6.0
        },
        {
            "name": "d'Arrest",
            "designation": "6P/d'Arrest",
            "description": "Short-period Jupiter-family comet; period ~6.5 years.",
            "perihelionDist": 1.346,
            "eccentricity": 0.614,
            "inclination": 19.48,
            "ascNode": 138.94,
            "argPerihelion": 178.05,
            "perihelionJd": 2460878.0,
            "absoluteMag": 9.0,
            "slopeParam": 8.0
        },
        {
            "name": "Kopff",
            "designation": "22P/Kopff",
            "description": "Jupiter-family comet; period ~6.4 years.",
            "perihelionDist": 1.578,
            "eccentricity": 0.543,
            "inclination": 4.73,
            "ascNode": 120.93,
            "argPerihelion": 162.80,
            "perihelionJd": 2460750.0,
            "absoluteMag": 8.0,
            "slopeParam": 8.0
        },
    ]
    return comets


def main():
    import os
    
    # Build all sections
    sweph_asteroids = [
        {
            "name": "Ceres",
            "mpcNumber": 1,
            "swephId": 17,
            "description": "Largest object in the asteroid belt; classified as a dwarf planet."
        },
        {
            "name": "Pallas",
            "mpcNumber": 2,
            "swephId": 18,
            "description": "Second-largest asteroid; highly inclined orbit."
        },
        {
            "name": "Juno",
            "mpcNumber": 3,
            "swephId": 19,
            "description": "One of the original Big Four asteroids; S-type composition."
        },
        {
            "name": "Vesta",
            "mpcNumber": 4,
            "swephId": 20,
            "description": "Brightest asteroid; occasionally visible to the naked eye at opposition."
        },
    ]
    
    element_asteroids = build_bright_asteroids()
    neo_asteroids = build_neos()
    comets = build_comets()
    
    catalog = {
        "_version": 2,
        "_description": (
            "Catalog of bright asteroids, NEOs, and notable comets. "
            "Sweph-based asteroids (1-4) use Swiss Ephemeris data files. "
            "Element-based asteroids and NEOs use Keplerian orbital elements "
            "for analytical position computation."
        ),
        "asteroids": sweph_asteroids,
        "elementAsteroids": element_asteroids + neo_asteroids,
        "comets": comets,
    }
    
    out_path = os.path.join(os.path.dirname(__file__), "..", "assets", "data", "minor_bodies.json")
    out_path = os.path.normpath(out_path)
    
    with open(out_path, "w") as f:
        json.dump(catalog, f, indent=2)
    
    print(f"\nWritten to {out_path}")
    print(f"  {len(sweph_asteroids)} sweph asteroids")
    print(f"  {len(element_asteroids)} element-based asteroids")
    print(f"  {len(neo_asteroids)} NEOs")
    print(f"  {len(comets)} comets")


if __name__ == "__main__":
    main()
