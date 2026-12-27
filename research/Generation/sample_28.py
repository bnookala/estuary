#!/usr/bin/env python3
"""Measure 4 km × 4 km downtown samples. Python 3.9+, curl for live queries.

    python3 sample_28.py --city Seattle > seattle.csv
    python3 sample_28.py --snapshot-csv city_samples.csv > historical.csv

Data © OpenStreetMap contributors, ODbL https://www.openstreetmap.org/copyright
Source https://overpass-api.de/api/interpreter
Method inspired by Boeing (2019) https://doi.org/10.1007/s41109-019-0189-1

Each central sample uses a simple undirected centerline graph and a 350 m
halo. Windows can include adjacent districts and water across city boundaries.
Collapse degree-two shape nodes.
Keep junctions and termini inside the window, counting all their incident streets.
Only measure streets with both endpoints inside. Include every length in each
bearing histogram except loops and coincident endpoints. A local equirectangular
projection gives approximate distances. No raw data are written to the project.
"""
import argparse
from collections import defaultdict
import csv
import json
import math
from pathlib import Path
import statistics
import subprocess
import sys
import time

CENTERS = {
    'Fukuoka': (33.5903, 130.4017),
    'Sapporo': (43.0618, 141.3545),
    'Porto': (41.1496, -8.6109),
    'Kuala_Lumpur': (3.1517, 101.694),
    'Auckland': (-36.8515, 174.7615),
    'Seattle': (47.6062, -122.3321),
    'San_Francisco': (37.7793, -122.4192),
    'Chicago': (41.8819, -87.6318),
    'Los_Angeles': (34.0522, -118.2437),
    'Denver': (39.7440, -104.9903),
    'Boston': (42.3601, -71.0589),
    'New_York_Lower_Manhattan': (40.7075, -74.0113),
    'Phoenix': (33.4484, -112.0740),
    'Dallas': (32.7787, -96.7970),
    'Houston': (29.7604, -95.3698),
    'Melbourne': (-37.8136, 144.9631),
    'Sydney': (-33.8688, 151.2093),
    'London': (51.5074, -0.1278),
    'Amsterdam': (52.3731, 4.8922),
    'Stockholm': (59.3293, 18.0686),
    'Paris': (48.8566, 2.3522),
    'Hong_Kong': (22.2819, 114.1589),
    'Tokyo': (35.6812, 139.7671),
    'Singapore': (1.2868, 103.8545),
    'Osaka': (34.6937, 135.5023),
    'Barcelona': (41.3874, 2.1686),
    'Madrid': (40.4168, -3.7038),
    'Lisbon': (38.7139, -9.1395),
}
RADIUS = 2000
HALO = 350
METERS_PER_DEGREE = 111195
HIGHWAYS = ('primary|secondary|tertiary|residential|unclassified|living_street|'
            'motorway|trunk|motorway_link|trunk_link|primary_link|secondary_link|tertiary_link')


def query(lat, lon, at=None):
    dy = (RADIUS + HALO) / METERS_PER_DEGREE
    dx = dy / math.cos(math.radians(lat))
    bbox = f'{lat-dy:.6f},{lon-dx:.6f},{lat+dy:.6f},{lon+dx:.6f}'
    date = f'[date:"{at}"]' if at else ''
    return (f'[out:json][timeout:60]{date};way[highway~"^({HIGHWAYS})$"]'
            f'[access!~"^(private|no)$"][motor_vehicle!~"^(private|no)$"]({bbox});out geom;')


def fetch(ql):
    response = subprocess.check_output([
        'curl', '--fail', '--silent', '--show-error', '--compressed', '--max-time', '90',
        '-H', 'User-Agent: EstuaryCityResearch/1.0 (small public measures study)',
        '-G', 'https://overpass-api.de/api/interpreter', '--data-urlencode', 'data=' + ql])
    return json.loads(response)


def entropy(weights):
    total = sum(weights)
    if not total:
        raise ValueError('Empty street sample')
    return -sum(w / total * math.log(w / total) for w in weights if w)


def measure(city, lat, lon, data, at=None):
    if 'remark' in data:
        raise ValueError(data['remark'])
    scale = math.cos(math.radians(lat)) * METERS_PER_DEGREE
    coords = {}
    adj = defaultdict(set)
    for way in data['elements']:
        if way['tags'].get('area') == 'yes':
            continue
        for node, p in zip(way['nodes'], way['geometry']):
            coords[node] = (scale * (p['lon'] - lon), METERS_PER_DEGREE * (p['lat'] - lat))
        for a, b in zip(way['nodes'], way['nodes'][1:]):
            if a != b:
                adj[a].add(b)
                adj[b].add(a)

    def inside(node):
        return max(map(abs, coords[node])) <= RADIUS

    def delta(a, b):
        return coords[b][0] - coords[a][0], coords[b][1] - coords[a][1]

    def key(a, b):
        return min(a, b), max(a, b)

    seen = set()
    lengths, chords, degrees = [], [], []
    bearings, weighted = [0] * 36, [0.0] * 36
    for a in adj:
        if len(adj[a]) == 2 or not inside(a):
            continue
        degrees.append(len(adj[a]))
        for b in adj[a]:
            if key(a, b) in seen:
                continue
            seen.add(key(a, b))
            length = math.hypot(*delta(a, b))
            prev = a
            while len(adj[b]) == 2:
                nxt = next(i for i in adj[b] if i != prev)
                seen.add(key(b, nxt))
                length += math.hypot(*delta(b, nxt))
                prev, b = b, nxt
            if not inside(b):
                continue
            chord = math.hypot(*delta(a, b))
            lengths.append(length)
            chords.append(chord)
            if a != b and chord > 1e-6:
                # Clockwise from north. Each street contributes both bearings.
                angle = math.degrees(math.atan2(*delta(a, b)))
                k = int(((angle + 5) % 360) // 10) % 36
                for i in (k, (k + 18) % 36):
                    bearings[i] += 1
                    weighted[i] += length

    h = entropy(bearings)
    phi = 1 - ((h - math.log(4)) / (math.log(36) - math.log(4))) ** 2
    return [city, lat, lon, len(degrees), len(lengths), statistics.median(lengths),
            h, entropy(weighted), phi, sum(lengths) / sum(chords), statistics.mean(degrees),
            degrees.count(1) / len(degrees), degrees.count(4) / len(degrees),
            sum(lengths) / 1000 / (2 * RADIUS / 1000) ** 2, sum(bearings) // 2,
            at or data['osm3s']['timestamp_osm_base']]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group()
    group.add_argument('--input-dir', type=Path, help='read existing <city>.json responses offline')
    group.add_argument('--at', help='optional Overpass snapshot in ISO UTC format')
    group.add_argument('--snapshot-csv', type=Path, help='requery at the recorded OSM time for each city')
    parser.add_argument('--city', choices=CENTERS, action='append', help='limit to one or more named cities')
    args = parser.parse_args()
    times = {}
    if args.snapshot_csv:
        with args.snapshot_csv.open(newline='') as f:
            times = {row['city']: row['osm_utc'] for row in csv.DictReader(f)}
    out = csv.writer(sys.stdout, lineterminator='\n')
    out.writerow(['city', 'center_lat', 'center_lon', 'num_nodes', 'num_segments',
                  'median_m', 'entropy_nats', 'entropy_weighted_nats', 'orientation_order',
                  'circuity', 'mean_degree', 'dead_frac', 'four_frac', 'internal_km_per_km2',
                  'orientation_segments', 'osm_utc'])
    for i, city in enumerate(args.city or times or CENTERS):
        lat, lon = CENTERS[city]
        at = times[city] if args.snapshot_csv else args.at
        if args.input_dir:
            data = json.loads((args.input_dir / (city + '.json')).read_text())
        else:
            if i:
                time.sleep(8)
            data = fetch(query(lat, lon, at))
        out.writerow(measure(city, lat, lon, data, at))


if __name__ == '__main__':
    main()
