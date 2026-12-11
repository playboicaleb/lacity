"""python3 viewer.py geo.csv Puentes.csv > LaCity3D.html"""
import csv
import json
import math
import sys
from collections import Counter
from pathlib import Path


def number(value):
    n = float(value)
    if not math.isfinite(n):
        raise ValueError(value)
    return n


def build(geo, audit):
    faces = []
    counts = Counter()
    with open(geo) as f:
        for kind, *coords in csv.reader(f):
            if kind not in ('R', 'S', 'B') or len(coords) not in (9, 12):
                raise ValueError('Cara incompleta')
            faces.append([kind, *map(number, coords)])
            counts[kind] += 1
    with open(audit) as f:
        rows = csv.reader(f)
        if next(rows) != ['x', 'y', 'z', 'roadY', 'clearance']:
            raise ValueError('Formato de auditoría incorrecto')
        samples = []
        for x, y, z, road, gap in rows:
            if bool(road) != bool(gap):
                raise ValueError('Medición incompleta')
            samples.append([number(v) if v else None for v in (x, y, z, road, gap)])
    if not faces or counts['B'] < len(samples):
        raise ValueError('Revisar exportación')
    data = json.dumps([faces, samples, counts], separators=(',', ':'))
    return Path(__file__).with_name('viewer.html').read_text().replace('/*DATA*/', data)


if __name__ == '__main__':
    print(build(*sys.argv[1:]))
