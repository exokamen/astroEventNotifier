#!/usr/bin/env python3
"""Convert d3-celestial constellation bounds GeoJSON to app format.

Input:  /tmp/constellation_bounds.geojson  (fetched via curl)
Output: assets/data/constellation_bounds.json
"""
import json

with open('/tmp/constellation_bounds.geojson') as f:
    data = json.load(f)

result = []
for feat in data['features']:
    con_id = feat['properties']['id']
    coords = feat['geometry']['coordinates']
    # MultiPolygon → list of polygons → each polygon has rings → take outer ring
    rings = []
    for polygon in coords:
        outer_ring = polygon[0]  # first ring is outer boundary
        converted = []
        for pt in outer_ring:
            lon, lat = pt[0], pt[1]
            ra = lon if lon >= 0 else 360.0 + lon
            dec = lat
            converted.append([round(ra, 4), round(dec, 4)])
        rings.append(converted)
    result.append({'con': con_id, 'rings': rings})

with open('assets/data/constellation_bounds.json', 'w') as f:
    json.dump(result, f, separators=(',', ':'))

print(f'Total constellations: {len(result)}')
total_pts = sum(len(pt) for c in result for ring in c['rings'] for pt in ring)
print(f'Total ring points: {sum(len(ring) for c in result for ring in c["rings"])}')
sample = [c for c in result if c['con'] == 'Ori'][0]
print(f'Ori rings: {len(sample["rings"])}, pts in ring 0: {len(sample["rings"][0])}')
