#!/usr/bin/env python3
"""Convert d3-celestial constellation lines GeoJSON to app format."""
import json

with open('/tmp/constellation_lines.geojson') as f:
    data = json.load(f)

result = []
for feat in data['features']:
    con_id = feat['properties']['id']
    coords = feat['geometry']['coordinates']
    lines = []
    for polyline in coords:
        converted = []
        for pt in polyline:
            lon, lat = pt[0], pt[1]
            ra = lon if lon >= 0 else 360.0 + lon
            dec = lat
            converted.append([round(ra, 4), round(dec, 4)])
        lines.append(converted)
    result.append({'con': con_id, 'lines': lines})

with open('assets/data/constellation_lines.json', 'w') as f:
    json.dump(result, f, separators=(',', ':'))

sers = [c for c in result if c['con'] == 'Ser']
print(f'Total constellations: {len(result)}')
print(f'Ser entries: {len(sers)}')
ori = [c for c in result if c['con'] == 'Ori'][0]
print(f'Sample (Ori): {json.dumps(ori, indent=2)[:500]}')
