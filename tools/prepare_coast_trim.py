import math
import os
import random
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from prepare_stage_cards import blade, blend, leaf, reset, tone_material, twig

random.seed(5521)

GREEN, BLUE, TEAL = (0.055, 0.150, 0.105), (0.075, 0.190, 0.300), (0.100, 0.290, 0.290)
WHITE, STONE, IRON = (0.80, 0.79, 0.76), (0.52, 0.45, 0.35), (0.028, 0.030, 0.034)
WOOD, TEAK, GLASS = (0.26, 0.150, 0.075), (0.46, 0.300, 0.165), (0.030, 0.045, 0.060)
PLASTER = (0.86, 0.85, 0.83)


def shade(color, low=0.7, high=1.25):
    k, warm = random.uniform(low, high), random.uniform(-0.022, 0.022)
    return tuple(min(1, max(0, c * k * (1 + warm * lean))) for c, lean in zip(color, (1, 0, -1)))


class Trim:
    def __init__(self):
        self.points, self.faces, self.tones, self.data = [], [], [], []
        self.rough, self.coat = 0.85, 0.0

    def face(self, corners, color):
        start = len(self.points)
        self.points += [tuple(c) for c in corners]
        self.faces.append(tuple(range(start, start + len(corners))))
        self.tones += [color] * len(corners)
        self.data += [(self.rough, self.coat, 0)] * len(corners)

    def use(self, rough, coat=0.0):
        self.rough, self.coat = rough, coat

    def build(self):
        mesh = bpy.data.meshes.new("Trim")
        mesh.from_pydata(self.points, [], self.faces)
        for name, values in (("Tone", self.tones), ("Data", self.data)):
            layer = mesh.color_attributes.new(name, "FLOAT_COLOR", "POINT")
            layer.data.foreach_set("color", np.concatenate([np.array(values, np.float32), np.ones((len(values), 1), np.float32)], 1).ravel())
        item = bpy.data.objects.new("Trim", mesh)
        bpy.context.scene.collection.objects.link(item)
        return item


def box(t, x0, x1, z0, z1, front, back, color, bevel=0.0):
    b = min(bevel, (x1 - x0) * 0.45, (z1 - z0) * 0.45)
    a = [(x0 + b, front, z0 + b), (x1 - b, front, z0 + b), (x1 - b, front, z1 - b), (x0 + b, front, z1 - b)]
    r = [(x0, front + b, z0), (x1, front + b, z0), (x1, front + b, z1), (x0, front + b, z1)]
    e = [(x0, back, z0), (x1, back, z0), (x1, back, z1), (x0, back, z1)]
    t.face(a, color)
    for k in range(4):
        n = (k + 1) % 4
        if b > 0:
            t.face([r[k], r[n], a[n], a[k]], color)
        t.face([e[k], e[n], r[n], r[k]], color)


def wall(t, ox, oz, holes, color=PLASTER, rough=0.95, coat=1.0):
    t.use(rough, coat)
    xs = sorted({0.0, 3.0, *[h[0] for h in holes], *[h[1] for h in holes]})
    zs = sorted({0.0, 3.0, *[h[2] for h in holes], *[h[3] for h in holes]})
    for x0, x1 in zip(xs, xs[1:]):
        for z0, z1 in zip(zs, zs[1:]):
            mx, mz = (x0 + x1) / 2, (z0 + z1) / 2
            if any(h[0] < mx < h[1] and h[2] < mz < h[3] for h in holes):
                continue
            t.face([(ox + x0, 0, oz + z0), (ox + x1, 0, oz + z0), (ox + x1, 0, oz + z1), (ox + x0, 0, oz + z1)], color)
    for h in holes:
        x0, x1, z0, z1 = ox + h[0], ox + h[1], oz + h[2], oz + h[3]
        for a, b in (((x0, z0), (x0, z1)), ((x0, z1), (x1, z1)), ((x1, z1), (x1, z0)), ((x1, z0), (x0, z0))):
            t.face([(a[0], 0, a[1]), (b[0], 0, b[1]), (b[0], 0.30, b[1]), (a[0], 0.30, a[1])], color)


def pane(t, x0, x1, z0, z1, depth, curtain=True, warm=False):
    t.use(0.06)
    t.face([(x0, depth, z0), (x1, depth, z0), (x1, depth, z1), (x0, depth, z1)], (0.40, 0.26, 0.12) if warm else GLASS)
    if curtain:
        wide = (x1 - x0) * random.uniform(0.20, 0.34)
        for s, x in ((1, x0), (-1, x1)):
            for k in range(5):
                a, b = x + s * wide * k / 5, x + s * wide * (k + 1) / 5
                tone = tuple(c * (0.17 + 0.05 * (k % 2)) for c in (1, 0.95, 0.86))
                t.face([(a, depth - 0.004, z0), (b, depth - 0.004, z0), (b, depth - 0.004, z1), (a, depth - 0.004, z1)], tone)


def sash(t, x0, x1, z0, z1, color, depth=0.16, bars=(1, 2), curtain=True, warm=False):
    pane(t, x0, x1, z0, z1, depth + 0.05, curtain, warm)
    t.use(0.55)
    w = 0.055
    for a, b, c, d in ((x0, x1, z0, z0 + w), (x0, x1, z1 - w, z1), (x0, x0 + w, z0 + w, z1 - w), (x1 - w, x1, z0 + w, z1 - w)):
        box(t, a, b, c, d, depth - 0.02, depth + 0.05, color)
    for k in range(1, bars[0] + 1):
        x = x0 + (x1 - x0) * k / (bars[0] + 1)
        box(t, x - 0.032, x + 0.032, z0, z1, depth - 0.02, depth + 0.05, color)
    for k in range(1, bars[1] + 1):
        z = z0 + (z1 - z0) * k / (bars[1] + 1)
        box(t, x0, x1, z - 0.018, z + 0.018, depth, depth + 0.05, color)


def shutter(t, x0, x1, z0, z1, color, front=-0.045):
    t.use(0.62)
    w = 0.055
    for a, b, c, d in ((x0, x1, z0, z0 + w), (x0, x1, z1 - w, z1), (x0, x0 + w, z0 + w, z1 - w), (x1 - w, x1, z0 + w, z1 - w), (x0 + w, x1 - w, (z0 + z1) / 2 - 0.03, (z0 + z1) / 2 + 0.03)):
        box(t, a, b, c, d, front, 0.0, shade(color, 0.92, 1.08), 0.006)
    z = z0 + w
    while z < z1 - w - 0.02:
        tone = shade(color, 0.85, 1.1)
        t.face([(x0 + w, front + 0.006, z), (x1 - w, front + 0.006, z), (x1 - w, front + 0.040, z + 0.05), (x0 + w, front + 0.040, z + 0.05)], tone)
        z += 0.052


def surround(t, x0, x1, z0, z1, color=STONE, wide=0.12, sill=True):
    t.use(0.88)
    n = max(3, int((z1 - z0) / 0.32))
    for k in range(n):
        a, b = z0 + (z1 - z0) * k / n, z0 + (z1 - z0) * (k + 1) / n
        grow = 0.04 if k % 2 else 0
        for s, x in ((-1, x0), (1, x1)):
            lo, hi = sorted((x, x + s * (wide + grow)))
            box(t, lo, hi, a + 0.004, b - 0.004, -0.035, 0.02, shade(color, 0.85, 1.12), 0.008)
    box(t, x0 - wide - 0.05, x1 + wide + 0.05, z1, z1 + 0.17, -0.045, 0.02, shade(color, 0.95, 1.1), 0.01)
    if sill:
        box(t, x0 - wide - 0.08, x1 + wide + 0.08, z0 - 0.08, z0, -0.13, 0.02, shade(color, 1.0, 1.15), 0.012)


def flowers(t, x0, x1, z, colors, amount=150, depth=-0.18):
    t.use(0.8)
    box(t, x0, x1, z - 0.20, z, depth - 0.10, depth + 0.12, (0.42, 0.19, 0.10), 0.01)
    for _ in range(amount):
        p = (random.uniform(x0, x1), depth + random.gauss(-0.04, 0.05), z + random.gauss(0.07, 0.09))
        leaf(t, p, (random.gauss(0, 1), -0.4, random.gauss(0.2, 0.8)), (0, -1, 0.4), random.uniform(0.05, 0.09), 0.045, shade((0.08, 0.16, 0.05)))
    for _ in range(int(amount * 0.8)):
        p = (random.uniform(x0, x1), depth - 0.12, z + random.gauss(0.10, 0.10))
        color = shade(random.choice(colors), 0.8, 1.15)
        for k in range(4):
            a = k * math.tau / 4
            leaf(t, p, (math.cos(a), -0.3, math.sin(a)), (0, -1, 0.2), 0.038, 0.034, color)


def rail(t, x0, x1, z0, z1, front, color=IRON, pitch=0.11):
    t.use(0.45)
    for z in (z0 + 0.05, z1):
        box(t, x0, x1, z - 0.018, z + 0.018, front - 0.02, front + 0.02, color)
    n = int((x1 - x0) / pitch)
    for k in range(n + 1):
        x = x0 + (x1 - x0) * k / n
        box(t, x - 0.009, x + 0.009, z0, z1, front - 0.009, front + 0.009, color)


def arch(t, x0, x1, base, spring, color, front, back):
    radius, middle = (x1 - x0) / 2, (x0 + x1) / 2
    last = None
    for k in range(17):
        a = math.pi * k / 16
        p = (middle - math.cos(a) * radius, spring + math.sin(a) * radius)
        if last:
            t.face([(last[0], front, base), (p[0], front, base), (p[0], front, p[1]), (last[0], front, last[1])], color)
        last = p


def voussoirs(t, x0, x1, spring, color=STONE, wide=0.20):
    radius, middle = (x1 - x0) / 2, (x0 + x1) / 2
    for k in range(11):
        a, b = math.pi * (k + 0.03) / 11, math.pi * (k + 0.97) / 11
        p = lambda ang, r: (middle - math.cos(ang) * r, -0.05, spring + math.sin(ang) * r)
        tone = shade(color, 0.85, 1.15)
        t.face([p(a, radius), p(a, radius + wide), p(b, radius + wide), p(b, radius)], tone)
        for ang in (a, b):
            q, r = p(ang, radius), p(ang, radius + wide)
            t.face([q, r, (r[0], 0.03, r[2]), (q[0], 0.03, q[2])], tone)


def leafdoor(t, x0, x1, z0, z1, color, depth=0.14):
    t.use(0.6)
    mid = (x0 + x1) / 2
    for a, b in ((x0, mid - 0.006), (mid + 0.006, x1)):
        box(t, a, b, z0, z1, depth, depth + 0.06, color, 0.006)
        for k in range(3):
            c, d = z0 + 0.10 + (z1 - z0 - 0.1) * k / 3, z0 + (z1 - z0) * (k + 1) / 3 - 0.06
            box(t, a + 0.08, b - 0.08, c, d, depth - 0.022, depth, shade(color, 0.85, 1.1), 0.03)
    t.use(0.3)
    box(t, mid - 0.07, mid - 0.03, z0 + 1.0, z0 + 1.12, depth - 0.06, depth, (0.5, 0.36, 0.14), 0.01)


def windows(t):
    for c, color in ((0, GREEN), (1, BLUE)):
        ox, oz = c * 3, 21
        wall(t, ox, oz, [(1.05, 1.95, 0.82, 2.30)])
        sash(t, ox + 1.05, ox + 1.95, oz + 0.82, oz + 2.30, WHITE)
        shutter(t, ox + 0.56, ox + 1.03, oz + 0.80, oz + 2.32, color)
        shutter(t, ox + 1.97, ox + 2.44, oz + 0.80, oz + 2.32, color)
        t.use(0.88)
        box(t, ox + 0.98, ox + 2.02, oz + 0.74, oz + 0.82, -0.11, 0.02, shade(STONE, 1.05, 1.15), 0.01)
    ox, oz = 6, 21
    wall(t, ox, oz, [(1.05, 1.95, 0.82, 2.30)])
    shutter(t, ox + 1.05, ox + 1.495, oz + 0.82, oz + 2.30, TEAL, 0.05)
    shutter(t, ox + 1.505, ox + 1.95, oz + 0.82, oz + 2.30, TEAL, 0.05)
    t.use(0.88)
    box(t, ox + 0.98, ox + 2.02, oz + 0.74, oz + 0.82, -0.11, 0.02, shade(STONE, 1.05, 1.15), 0.01)
    ox = 9
    wall(t, ox, oz, [(0.98, 2.02, 0.80, 2.24)])
    sash(t, ox + 0.98, ox + 2.02, oz + 0.80, oz + 2.24, WOOD)
    surround(t, ox + 0.98, ox + 2.02, oz + 0.80, oz + 2.24)
    ox = 12
    wall(t, ox, oz, [(0.90, 2.10, 0.12, 2.36)])
    sash(t, ox + 0.90, ox + 2.10, oz + 0.12, oz + 2.36, WHITE, bars=(1, 3), warm=False)
    shutter(t, ox + 0.32, ox + 0.88, oz + 0.12, oz + 2.38, GREEN)
    shutter(t, ox + 2.12, ox + 2.68, oz + 0.12, oz + 2.38, GREEN)
    t.use(0.88)
    box(t, ox + 0.20, ox + 2.80, oz + 0.0, oz + 0.11, -0.42, 0.02, shade(STONE, 1.0, 1.1), 0.015)
    rail(t, ox + 0.24, ox + 2.76, oz + 0.11, oz + 1.06, -0.38)
    flowers(t, ox + 0.45, ox + 1.25, oz + 1.04, [(0.80, 0.05, 0.08), (0.84, 0.25, 0.32)], 70, -0.46)
    ox = 15
    wall(t, ox, oz, [(0.55, 1.10, 1.15, 2.05), (1.90, 2.45, 1.15, 2.05)])
    for x in (0.55, 1.90):
        sash(t, ox + x, ox + x + 0.55, oz + 1.15, oz + 2.05, WHITE, bars=(0, 1))
        surround(t, ox + x, ox + x + 0.55, oz + 1.15, oz + 2.05, PLASTER, 0.08)
    for ox in (18, 21):
        wall(t, ox, oz, [])
    t.use(0.6)
    box(t, 18 + 1.05, 18 + 1.85, oz + 1.25, oz + 1.80, -0.28, 0, (0.62, 0.62, 0.60), 0.02)
    t.use(0.5)
    for k in range(9):
        box(t, 18 + 1.12, 18 + 1.50, oz + 1.31 + k * 0.05, oz + 1.33 + k * 0.05, -0.29, -0.27, (0.12, 0.12, 0.12))
    box(t, 18 + 2.40, 18 + 2.46, oz, oz + 3, -0.06, 0, (0.40, 0.30, 0.22), 0.01)


def ground(t):
    ox, oz = 0, 18
    wall(t, ox, oz, [(0.90, 2.10, 0.0, 2.32)])
    leafdoor(t, ox + 0.90, ox + 2.10, oz + 0.0, oz + 2.32, (0.060, 0.175, 0.205))
    surround(t, ox + 0.90, ox + 2.10, oz + 0.0, oz + 2.32, sill=False, wide=0.15)
    ox = 3
    wall(t, ox, oz, [(0.80, 2.20, 0.0, 2.45)])
    t.use(0.95, 1.0)
    t.face([(ox + 0.8, 0.012, oz + 1.75), (ox + 2.2, 0.012, oz + 1.75), (ox + 2.2, 0.012, oz + 2.45), (ox + 0.8, 0.012, oz + 2.45)], PLASTER)
    t.use(0.6)
    arch(t, ox + 0.80, ox + 2.20, oz + 0.0, oz + 1.75, (0.150, 0.080, 0.042), 0.006, 0.2)
    for k in range(8):
        x = ox + 0.82 + k * 0.1725
        box(t, x, x + 0.160, oz + 0.02, oz + 1.72, -0.012, 0.01, shade((0.170, 0.090, 0.048), 0.8, 1.2), 0.012)
    voussoirs(t, ox + 0.80, ox + 2.20, oz + 1.75)
    surround(t, ox + 0.80, ox + 2.20, oz + 0.0, oz + 1.72, sill=False, wide=0.20)
    ox = 6
    wall(t, ox, oz, [(0.35, 3.0, 0.42, 2.45)])
    wall(t, ox + 3, oz, [(0.0, 1.35, 0.42, 2.45), (1.75, 2.65, 0.0, 2.45)])
    sash(t, ox + 0.35, ox + 4.35, oz + 0.42, oz + 2.45, (0.09, 0.20, 0.24), 0.10, (3, 0), False, True)
    for k in range(26):
        x = ox + random.uniform(0.5, 4.2)
        t.use(0.7)
        tall = random.uniform(0.12, 0.55)
        box(t, x, x + random.uniform(0.08, 0.28), oz + 0.46, oz + 0.46 + tall, 0.128, 0.149, shade(random.choice([(0.50, 0.12, 0.08), (0.55, 0.45, 0.20), (0.16, 0.30, 0.34), (0.60, 0.56, 0.48)]), 0.5, 1.0))
    leafdoor(t, ox + 4.75, ox + 5.65, oz, oz + 2.45, (0.09, 0.20, 0.24), 0.10)
    t.use(0.7)
    box(t, ox + 0.2, ox + 5.8, oz + 2.52, oz + 2.86, -0.07, 0.0, (0.09, 0.20, 0.24), 0.02)
    ox = 12
    wall(t, ox, oz, [(0.35, 2.65, 0.0, 2.45)])
    t.use(0.95, 1.0)
    t.face([(ox + 0.35, 0.012, oz + 1.3), (ox + 2.65, 0.012, oz + 1.3), (ox + 2.65, 0.012, oz + 2.45), (ox + 0.35, 0.012, oz + 2.45)], PLASTER)
    t.use(0.75)
    arch(t, ox + 0.35, ox + 2.65, oz + 0.0, oz + 1.28, (0.032, 0.026, 0.022), 0.006, 0.2)
    t.use(0.2)
    arch(t, ox + 0.62, ox + 2.38, oz + 0.05, oz + 1.20, (0.23, 0.135, 0.055), 0.002, 0.2)
    voussoirs(t, ox + 0.35, ox + 2.65, oz + 1.28, wide=0.24)
    ox = 15
    wall(t, ox, oz, [(0.30, 2.70, 0.0, 2.30)])
    t.use(0.55)
    for k in range(20):
        z = oz + k * 0.115
        box(t, ox + 0.30, ox + 2.70, z, z + 0.108, 0.10, 0.2, shade((0.26, 0.33, 0.35), 0.92, 1.08), 0.02)
    ox = 18
    wall(t, ox, oz, [(1.0, 2.0, 1.05, 2.20)])
    sash(t, ox + 1.0, ox + 2.0, oz + 1.05, oz + 2.20, WOOD, bars=(1, 1))
    rail(t, ox + 0.96, ox + 2.04, oz + 0.98, oz + 2.24, -0.05, pitch=0.12)
    flowers(t, ox + 0.85, ox + 2.15, oz + 1.02, [(0.80, 0.05, 0.08), (0.86, 0.78, 0.70)])
    ox = 21
    wall(t, ox, oz, [])
    masonry(t, ox, ox + 3, oz, oz + 0.62, STONE, (0.18, 0.30), (0.22, 0.55), 0.05, wrap=True)


def masonry(t, x0, x1, z0, z1, color, courses, widths, depth, wrap=True, gap=0.012, bevel=0.018, spread=(0.72, 1.18)):
    t.use(0.93)
    t.face([(x0, 0.0, z0), (x1, 0.0, z0), (x1, 0.0, z1), (x0, 0.0, z1)], tuple(c * 0.40 for c in color))
    z = z0
    while z < z1 - 0.02:
        tall = random.uniform(*courses)
        top = z1 if z1 - z - tall < courses[0] * 0.8 else z + tall
        cuts = [0.0]
        while cuts[-1] < x1 - x0:
            cuts.append(cuts[-1] + random.uniform(*widths))
        scale = (x1 - x0) / cuts[-1]
        offset = random.uniform(0, widths[0])
        for a, b in zip(cuts, cuts[1:]):
            tone = shade(blend(color, random.choice([(0.60, 0.48, 0.33), (0.44, 0.42, 0.38), (0.55, 0.47, 0.37)]), 0.45), *spread)
            front = -depth * random.uniform(0.55, 1.0)
            for shift in ((-1, 0, 1) if wrap else (0,)):
                p, q = x0 + a * scale + offset + shift * (x1 - x0) + gap, x0 + b * scale + offset + shift * (x1 - x0) - gap
                p, q = max(p, x0), min(q, x1)
                if q - p > 0.01:
                    box(t, p, q, z + gap, top - gap, front, 0.0, tone, bevel)
        z = top


def covering(t):
    ox, oz = 0, 15
    t.use(0.88)
    t.face([(ox, 0.02, oz), (ox + 6, 0.02, oz), (ox + 6, 0.02, oz + 3), (ox, 0.02, oz + 3)], (0.12, 0.05, 0.03))
    for row in range(9):
        z = oz + row * 3 / 9
        for column in range(30):
            x = ox + (column + 0.5) * 0.2
            tone = shade(blend((0.50, 0.215, 0.115), random.choice([(0.62, 0.34, 0.20), (0.40, 0.17, 0.10), (0.50, 0.38, 0.26)]), random.random() * 0.7), 0.78, 1.15)
            for k in range(6):
                a, b = math.pi * k / 6, math.pi * (k + 1) / 6
                p, q = (x - math.cos(a) * 0.088, -math.sin(a) * 0.075), (x - math.cos(b) * 0.088, -math.sin(b) * 0.075)
                t.face([(p[0], p[1] - 0.045, z), (q[0], q[1] - 0.045, z), (q[0], q[1], z + 0.36), (p[0], p[1], z + 0.36)], tone)
            t.face([(x - 0.088, -0.045, z), (x + 0.088, -0.045, z), (x + 0.07, -0.09, z), (x - 0.07, -0.09, z)], tuple(c * 0.3 for c in tone))
    masonry(t, 6, 12, 15, 18, STONE, (0.14, 0.34), (0.20, 0.62), 0.07, bevel=0.035)
    masonry(t, 12, 18, 15, 18, (0.60, 0.53, 0.42), (0.49, 0.51), (0.75, 1.25), 0.03, gap=0.007, bevel=0.014, spread=(0.86, 1.10))
    for ox in (18, 21):
        wall(t, ox, oz, [(0.18, 2.82, 0.28, 2.72)], (0.86, 0.85, 0.83), 0.95, 1.0)
        pane(t, ox + 0.18, ox + 2.82, oz + 0.28, oz + 2.72, 0.28, True, ox == 21)
        t.use(0.4)
        for x in (0.18, 1.04, 1.90, 2.76):
            box(t, ox + x, ox + x + 0.06, oz + 0.28, oz + 2.72, 0.20, 0.28, (0.30, 0.31, 0.33))
        t.use(0.08)
        t.face([(ox, -0.34, oz + 0.30), (ox + 3, -0.34, oz + 0.30), (ox + 3, -0.34, oz + 1.28), (ox, -0.34, oz + 1.28)], (0.115, 0.180, 0.190))
        t.use(0.35)
        box(t, ox, ox + 3, oz + 1.28, oz + 1.33, -0.37, -0.31, (0.62, 0.62, 0.62))
        box(t, ox + 1.47, ox + 1.53, oz + 0.2, oz + 1.30, -0.36, -0.30, (0.55, 0.55, 0.55))
        t.use(0.95, 1.0)
        box(t, ox, ox + 3, oz, oz + 0.28, -0.42, 0, PLASTER)


def boards(t, x0, x1, z0, z1, count, color, rough, spread, gap=0.008, along=True):
    t.use(rough)
    t.face([(x0, 0.02, z0), (x1, 0.02, z0), (x1, 0.02, z1), (x0, 0.02, z1)], tuple(c * 0.12 for c in color))
    for k in range(count):
        tone = shade(color, *spread)
        if along:
            a, b = z0 + (z1 - z0) * k / count, z0 + (z1 - z0) * (k + 1) / count
            cut = x0 + (x1 - x0) * random.uniform(0.15, 0.85)
            for p, q in ((x0, cut), (cut, x1)):
                box(t, p + (0.004 if p > x0 else 0), q - (0.004 if q < x1 else 0), a + gap, b - gap, -0.02, 0.02, shade(tone, 0.94, 1.06), 0.006)
        else:
            a, b = x0 + (x1 - x0) * k / count, x0 + (x1 - x0) * (k + 1) / count
            box(t, a + gap, b - gap, z0, z1, -0.02, 0.02, tone, 0.006)


def stripes(t, ox, oz, one, two, count=8):
    t.use(0.82)
    for k in range(count):
        a, b = ox + 3 * k / count, ox + 3 * (k + 1) / count
        for j in range(12):
            c, d = oz + 3 * j / 12, oz + 3 * (j + 1) / 12
            tone = tuple(v * (0.94 + 0.06 * math.sin(j * 1.7)) for v in (one if k % 2 else two))
            t.face([(a, 0, c), (b, 0, c), (b, 0, d), (a, 0, d)], tone)


def fabrics(t):
    boards(t, 0, 6, 12, 15, 20, (0.34, 0.275, 0.205), 0.85, (0.62, 1.25))
    boards(t, 6, 9, 12, 15, 17, (0.80, 0.79, 0.76), 0.55, (0.93, 1.05), 0.004)
    ox, oz = 9, 12
    t.use(0.95)
    t.face([(ox, 0.3, oz), (ox + 3, 0.3, oz), (ox + 3, 0.3, oz + 3), (ox, 0.3, oz + 3)], (0.05, 0.035, 0.02))
    for row in range(7):
        for _ in range(330):
            x = ox + random.uniform(0.02, 2.98)
            top = oz + 3.05 - row * 0.44
            tip = (min(ox + 2.99, max(ox + 0.01, x + random.gauss(0, 0.05))), -0.05 - (6 - row) * 0.0, max(oz + 0.005, top - random.uniform(0.62, 0.86)))
            blade(t, (x, 0.02 - row * 0.02, min(oz + 2.995, top)), tip, random.uniform(0.016, 0.034), shade(blend((0.36, 0.27, 0.155), (0.56, 0.45, 0.28), random.random()), 0.65, 1.15), bow=0.0, steps=2)
    cream = (0.80, 0.77, 0.69)
    stripes(t, 12, 12, (0.62, 0.075, 0.055), cream)
    stripes(t, 15, 12, (0.055, 0.185, 0.340), cream)
    stripes(t, 18, 12, (0.80, 0.47, 0.080), cream)
    t.use(0.80)
    for j in range(14):
        c, d = 12 + 3 * j / 14, 12 + 3 * (j + 1) / 14
        t.face([(21, 0, c), (24, 0, c), (24, 0, d), (21, 0, d)], tuple(v * (0.95 + 0.05 * math.sin(j * 2.1)) for v in (0.82, 0.80, 0.74)))


def barks(t):
    t.use(0.95)
    t.face([(0, 0.05, 6), (3, 0.05, 6), (3, 0.05, 12), (0, 0.05, 12)], (0.075, 0.055, 0.040))
    rows = 30
    for row in range(rows):
        z = 6 + 6 * row / rows
        for column in range(-1, 9):
            x = (column + (0.5 if row % 2 else 0)) * 3 / 8
            wide, tall = 3 / 8 * 0.98, 6 / rows * 1.75
            tone = shade(blend((0.30, 0.230, 0.165), (0.40, 0.330, 0.260), random.random()), 0.68, 1.2)
            a, b, c = (x, 0.02, z), (x + wide, 0.02, z), (x + wide * 0.72, -0.11, z + tall)
            d = (x + wide * 0.28, -0.11, z + tall)
            clip = lambda p: (min(3, max(0, p[0])), p[1], min(12, max(6, p[2])))
            t.face([clip(a), clip(b), clip(c), clip(d)], tone)
            t.face([clip(d), clip(c), clip((x + wide * 0.72, 0.02, z + tall + 0.02)), clip((x + wide * 0.28, 0.02, z + tall + 0.02))], tuple(v * 0.7 for v in tone))
    t.face([(3, 0.05, 6), (6, 0.05, 6), (6, 0.05, 12), (3, 0.05, 12)], (0.060, 0.040, 0.031))
    for column in range(6):
        for row in range(-1, 11):
            x, z = 3 + (column + 0.5) * 0.5 + random.gauss(0, 0.03), 6 + (row + (0.5 if column % 2 else 0) + 0.5) * 0.6 + random.gauss(0, 0.05)
            wide, tall, start = random.uniform(0.265, 0.310), random.uniform(0.34, 0.42), random.uniform(0, 1)
            corners = [(math.copysign(abs(math.cos(math.tau * (k + start) / 11)) ** 0.62, math.cos(math.tau * (k + start) / 11)), math.copysign(abs(math.sin(math.tau * (k + start) / 11)) ** 0.62, math.sin(math.tau * (k + start) / 11)), random.uniform(0.74, 1.06)) for k in range(11)]
            tone = shade(blend((0.150, 0.098, 0.074), (0.265, 0.200, 0.160), random.random()), 0.8, 1.2)
            for layer in range(3):
                scale, front = 1 - layer * random.uniform(0.09, 0.24), -0.018 - layer * 0.014
                dx, dz = random.gauss(0, 0.030) * layer, random.gauss(0, 0.045) * layer
                ring = [(min(6, max(3, x + dx + c * wide * r * scale)), min(12, max(6, z + dz + s_ * tall * r * scale))) for c, s_, r in corners]
                color = shade(tuple(v * (0.88 + layer * 0.07) for v in tone), 0.86, 1.14)
                t.face([(p[0], front, p[1]) for p in ring], color)
                for k in range(11):
                    p, q = ring[k], ring[(k + 1) % 11]
                    t.face([(p[0], front, p[1]), (p[0], front + 0.03, p[1]), (q[0], front + 0.03, q[1]), (q[0], front, q[1])], tuple(v * 0.45 for v in color))


def campanile(t):
    ox, oz = 6, 6
    t.use(0.95, 1.0)
    holes = [(1.0, 2.35, 3.3, 5.0), (3.65, 5.0, 3.3, 5.0)]
    xs, zs = [0, 1.0, 2.35, 3.65, 5.0, 6], [0, 3.3, 5.0, 6]
    for x0, x1 in zip(xs, xs[1:]):
        for z0, z1 in zip(zs, zs[1:]):
            mx, mz = (x0 + x1) / 2, (z0 + z1) / 2
            if not any(h[0] < mx < h[1] and h[2] < mz < h[3] for h in holes):
                t.face([(ox + x0, 0, oz + z0), (ox + x1, 0, oz + z0), (ox + x1, 0, oz + z1), (ox + x0, 0, oz + z1)], PLASTER)
    for h in holes:
        x0, x1 = ox + h[0], ox + h[1]
        t.use(0.95, 1.0)
        t.face([(x0, 0.004, oz + 4.2), (x1, 0.004, oz + 4.2), (x1, 0.004, oz + 5.0), (x0, 0.004, oz + 5.0)], PLASTER)
        t.use(0.9)
        arch(t, x0, x1, oz + 3.3, oz + 4.30, (0.035, 0.030, 0.030), 0.0, 0.2)
        voussoirs(t, x0, x1, oz + 4.30, wide=0.22)
        t.use(0.35)
        middle = (x0 + x1) / 2
        box(t, middle - 0.27, middle + 0.27, oz + 3.75, oz + 4.35, -0.02, 0.0, (0.30, 0.20, 0.075), 0.08)
        t.use(0.88)
        box(t, x0 - 0.15, x1 + 0.15, oz + 3.16, oz + 3.30, -0.14, 0, STONE, 0.02)
    t.use(0.88)
    for z in (0.0, 2.72, 5.62):
        box(t, ox, ox + 6, oz + z, oz + z + 0.30, -0.16, 0, shade(STONE, 1.0, 1.1), 0.03)
    middle, high = ox + 3, oz + 1.55
    t.use(0.6)
    for r0, r1, front, tone in ((0, 0.78, -0.05, (0.80, 0.78, 0.71)), (0.78, 0.95, -0.09, STONE)):
        for k in range(32):
            a, b = math.tau * k / 32, math.tau * (k + 1) / 32
            t.face([(middle + math.cos(a) * r0, front, high + math.sin(a) * r0), (middle + math.cos(b) * r0, front, high + math.sin(b) * r0),
                    (middle + math.cos(b) * r1, front, high + math.sin(b) * r1), (middle + math.cos(a) * r1, front, high + math.sin(a) * r1)], tone)
    for k in range(12):
        a = math.tau * k / 12
        c, s = math.cos(a), math.sin(a)
        t.face([(middle + c * r - s * w, -0.07, high + s * r + c * w) for r, w in ((0.58, -0.022), (0.72, -0.022), (0.72, 0.022), (0.58, 0.022))], (0.03, 0.03, 0.04))
    for a, reach, w in ((2.2, 0.42, 0.035), (0.35, 0.60, 0.024)):
        c, s = math.cos(a), math.sin(a)
        t.face([(middle + c * r - s * k, -0.08, high + s * r + c * k) for r, k in ((-0.08, -w), (reach, -w * 0.4), (reach, w * 0.4), (-0.08, w))], (0.03, 0.03, 0.04))


def pieces(t):
    t.use(0.7)
    boards(t, 12, 18, 9, 12, 7, (0.050, 0.155, 0.200), 0.6, (0.88, 1.12))
    boards(t, 12, 18, 6, 9, 9, (0.60, 0.42, 0.24), 0.62, (0.75, 1.2))
    ox, oz = 18, 9
    t.use(0.9)
    t.face([(ox, 0.2, oz), (ox + 3, 0.2, oz), (ox + 3, 0.2, oz + 3), (ox, 0.2, oz + 3)], (0.05, 0.06, 0.06))
    for k in range(46):
        for way in (1, -1):
            x = ox - 3 + k * 0.14
            for j in range(20):
                a, b = j / 20, (j + 1) / 20
                p = (x + way * a * 3 + (3 if way < 0 else 0), oz + a * 3)
                q = (x + way * b * 3 + (3 if way < 0 else 0), oz + b * 3)
                if ox <= p[0] <= ox + 3 and ox <= q[0] <= ox + 3:
                    twig(t, (p[0], random.uniform(-0.03, 0.03), p[1]), (q[0], random.uniform(-0.03, 0.03), q[1]), 0.016, shade((0.10, 0.34, 0.36), 0.7, 1.2))
    for k in range(9):
        t.use(0.5)
        x, z = ox + random.uniform(0.3, 2.7), oz + random.uniform(0.3, 2.7)
        for i in range(12):
            a, b = math.tau * i / 12, math.tau * (i + 1) / 12
            t.face([(x, -0.20, z), (x + math.cos(a) * 0.15, -0.10, z + math.sin(a) * 0.15), (x + math.cos(b) * 0.15, -0.10, z + math.sin(b) * 0.15)], (0.80, 0.25, 0.04))
    wall(t, 21, 9, [(0.0, 3.0, 0.0, 3.0)], PLASTER)
    pane(t, 21, 24, 9, 12, 0.1, False)
    t.use(0.3)
    for k in range(4):
        x = 21 + k * 1.0 - (0.03 if k == 3 else 0)
        box(t, max(21, x - 0.03), min(24, x + 0.03), 9, 12, -0.02, 0.1, (0.72, 0.72, 0.72), 0.01)
    for z in (9, 10.5, 11.94):
        box(t, 21, 24, z, z + 0.06, -0.02, 0.1, (0.72, 0.72, 0.72), 0.01)
    boards(t, 18, 21, 6, 9, 12, (0.58, 0.57, 0.54), 0.80, (0.80, 1.1), along=False)
    masonry(t, 21, 24, 6, 9, (0.56, 0.50, 0.40), (0.30, 0.42), (0.35, 0.60), 0.025, gap=0.010, bevel=0.02, spread=(0.80, 1.12))


SWATCHES = [
    ((0.90, 0.90, 0.90), 0.92, 1), ((0.90, 0.90, 0.90), 0.55, 1), ((0.90, 0.90, 0.90), 0.22, 1), ((0.82, 0.82, 0.80), 0.35, 0),
    ((0.55, 0.55, 0.55), 0.45, 0), ((0.26, 0.27, 0.28), 0.50, 0), ((0.060, 0.062, 0.068), 0.55, 0), ((0.022, 0.022, 0.024), 0.80, 0),
    ((0.62, 0.62, 0.63), 0.18, 0), ((0.020, 0.028, 0.036), 0.05, 0), ((0.075, 0.105, 0.120), 0.07, 0), ((0.86, 0.58, 0.26), 0.30, 0),
    ((0.44, 0.27, 0.13), 0.45, 0), ((0.20, 0.110, 0.055), 0.60, 0), ((0.62, 0.075, 0.050), 0.50, 0), ((0.055, 0.110, 0.260), 0.50, 0),
    ((0.82, 0.50, 0.060), 0.50, 0), ((0.060, 0.220, 0.150), 0.50, 0), ((0.50, 0.21, 0.115), 0.85, 0), ((0.60, 0.51, 0.39), 0.90, 0),
    ((0.68, 0.55, 0.39), 0.95, 0), ((0.60, 0.40, 0.29), 0.70, 0), ((0.060, 0.330, 0.400), 0.45, 0), ((0.80, 0.72, 0.56), 0.80, 0),
    ((0.72, 0.030, 0.020), 0.25, 0), ((0.80, 0.36, 0.03), 0.30, 0), ((0.045, 0.30, 0.42), 0.12, 0), ((0.42, 0.40, 0.36), 0.88, 0),
    ((0.90, 0.90, 0.90), 0.75, 1), ((0.12, 0.12, 0.13), 0.30, 0), ((0.34, 0.34, 0.35), 0.75, 0), ((0.70, 0.66, 0.58), 0.80, 0)]


def swatches(t):
    for index, (color, rough, coat) in enumerate(SWATCHES):
        t.use(rough, coat)
        x, z = (index % 16) * 1.5, 4.5 - (index // 16) * 1.5
        t.face([(x, 0, z), (x + 1.5, 0, z), (x + 1.5, 0, z + 1.5), (x, 0, z + 1.5)], color)
    t.use(0.85)
    for column in range(8):
        ox = column * 3
        t.use(0.88)
        kind = column % 8
        if kind == 0:
            box(t, ox, ox + 3, 0.0, 3.0, 0, 0.1, STONE)
            for k in range(3):
                box(t, ox, ox + 3, 2.2 - k * 0.55, 2.7 - k * 0.45, -0.20 + k * 0.06, 0, shade(STONE, 1.0, 1.1), 0.05)
            for k in range(12):
                box(t, ox + k * 0.25 + 0.05, ox + k * 0.25 + 0.20, 0.55, 0.85, -0.10, 0, shade(STONE, 0.95, 1.1), 0.02)
        elif kind == 1:
            t.use(0.45)
            t.face([(ox, 0.3, 0), (ox + 3, 0.3, 0), (ox + 3, 0.3, 3), (ox, 0.3, 3)], (0.55, 0.60, 0.62))
            for k in range(6):
                box(t, ox + k * 0.5, ox + k * 0.5 + 0.44, 0.0, 3.0, 0.0, 0.3, (0.86, 0.86, 0.84), 0.03)
        elif kind == 2:
            boards(t, ox, ox + 3, 0, 3, 5, (0.74, 0.70, 0.60), 0.7, (0.92, 1.06))
        elif kind == 3:
            t.use(0.75)
            t.face([(ox, 0, 0), (ox + 3, 0, 0), (ox + 3, 0, 3), (ox, 0, 3)], (0.80, 0.77, 0.69))
            for k in range(7):
                z = 0.2 + k * 0.40
                t.face([(ox, -0.01, z), (ox + 3, -0.01, z), (ox + 3, -0.01, z + 0.10), (ox, -0.01, z + 0.10)], (0.06, 0.13, 0.30))
        elif kind == 4:
            t.use(0.9)
            t.face([(ox, 0.1, 0), (ox + 3, 0.1, 0), (ox + 3, 0.1, 3), (ox, 0.1, 3)], (0.10, 0.07, 0.04))
            for _ in range(900):
                x, z = ox + random.uniform(0, 3), random.uniform(0, 3)
                twig(t, (max(ox, x - 0.2), random.uniform(-0.05, 0.05), min(3, max(0, z + random.gauss(0, 0.03)))), (min(ox + 3, x + 0.2), random.uniform(-0.05, 0.05), min(3, max(0, z + random.gauss(0, 0.03)))), 0.018, shade((0.46, 0.36, 0.21), 0.6, 1.2))
        elif kind == 5:
            masonry(t, ox, ox + 3, 0, 3, (0.56, 0.44, 0.33), (0.29, 0.31), (0.29, 0.31), 0.015, gap=0.012, bevel=0.008, spread=(0.78, 1.15))
        elif kind == 6:
            t.use(0.10)
            t.face([(ox, 0, 0), (ox + 3, 0, 0), (ox + 3, 0, 3), (ox, 0, 3)], (0.045, 0.30, 0.36))
        else:
            t.use(0.6)
            t.face([(ox, 0.25, 0), (ox + 3, 0.25, 0), (ox + 3, 0.25, 3), (ox, 0.25, 3)], (0.42, 0.41, 0.39))
            box(t, ox + 0.12, ox + 1.72, 1.25, 2.45, 0.12, 0.25, (0.16, 0.17, 0.18), 0.02)
            for _ in range(34):
                x, z, long = ox + random.uniform(0.22, 1.60), random.uniform(1.42, 2.28), random.uniform(0.10, 0.26)
                box(t, x, x + 0.030, z - long / 2, z + long / 2, 0.07, 0.12, shade(random.choice([(0.60, 0.60, 0.62), (0.62, 0.16, 0.03), (0.70, 0.52, 0.08)])), 0.006)
            for k, color in enumerate(((0.62, 0.13, 0.02), (0.62, 0.13, 0.02), (0.05, 0.05, 0.055))):
                x = ox + 0.14 + k * 0.54
                box(t, x, x + 0.50, 0.0, 1.02, -0.12, 0.25, color, 0.02)
                for j in range(5):
                    box(t, x + 0.05, x + 0.45, 0.10 + j * 0.18, 0.24 + j * 0.18, -0.14, -0.12, shade(color, 0.7, 1.2), 0.01)
            for j in range(3):
                z = 0.10 + j * 0.92
                box(t, ox + 1.86, ox + 2.94, z - 0.05, z, -0.10, 0.25, (0.55, 0.55, 0.56), 0.01)
                for k in range(3):
                    x, high = ox + 2.05 + k * 0.35, z + 0.36
                    for r0, r1, front, tone in ((0.0, 0.16, 0.0, (0.34, 0.34, 0.35)), (0.16, 0.34, -0.08, (0.026, 0.026, 0.028))):
                        for i in range(20):
                            a, b = math.tau * i / 20, math.tau * (i + 1) / 20
                            t.face([(x + math.cos(a) * r0 * 0.52, front, high + math.sin(a) * r0), (x + math.cos(b) * r0 * 0.52, front, high + math.sin(b) * r0),
                                    (x + math.cos(b) * r1 * 0.52, front, high + math.sin(b) * r1), (x + math.cos(a) * r1 * 0.52, front, high + math.sin(a) * r1)], tone)
            box(t, ox + 0.2, ox + 1.5, 2.66, 2.78, -0.10, 0.25, (0.90, 0.88, 0.82), 0.02)


def weather(tone, data):
    height, width, _ = tone.shape
    rng = np.random.default_rng(12)
    freq = np.hypot(*np.meshgrid(np.fft.fftfreq(width) * width, np.fft.fftfreq(height) * height))
    freq[0, 0] = 1
    def field(low, high, stretch=1.0):
        fx, fy = np.meshgrid(np.fft.fftfreq(width) * width, np.fft.fftfreq(height) * height * stretch)
        k = np.maximum(np.hypot(fx, fy), 0.5)
        out = np.fft.ifft2(np.exp(-(low / k) ** 2 - (k / high) ** 2) / k ** 1.3 * np.exp(2j * np.pi * rng.random((height, width)))).real
        return out / out.std()
    blotch, streak, grain = field(6, 220), field(40, 420, 7.0), field(200, 900)
    coat = data[..., 1:2]
    wear = 1 + coat[..., 0] * (0.040 * blotch - 0.055 * np.maximum(0, streak - 0.55) + 0.022 * grain) + (1 - coat[..., 0]) * (0.030 * blotch + 0.035 * grain)
    level = (np.arange(height) % (height // 8)) / (height // 8)
    facade = np.zeros(height)
    facade[height * 6 // 8:] = np.clip((0.30 - level[height * 6 // 8:]) / 0.30, 0, 1)
    foot = np.zeros(height)
    foot[height * 6 // 8:height * 7 // 8] = facade[height * 6 // 8:height * 7 // 8]
    wear -= coat[..., 0] * foot[:, None] * (0.16 + 0.05 * blotch)
    return np.clip(tone * wear[..., None], 0, 1)


def main(folder):
    size = 2048
    scene = reset(size, size, 24, 24, 0.74, 0.88)
    scene.cycles.samples = int(os.environ.get("COAST_SAMPLES", "96"))
    t = Trim()
    for part in (windows, ground, covering, fabrics, barks, campanile, pieces, swatches):
        part(t)
    item = t.build()
    item.data.materials.append(tone_material("Tone", 0.0))
    raws = []
    for name in ("tone", "data"):
        if name == "data":
            material = bpy.data.materials.new("Data")
            material.use_nodes = True
            tree = material.node_tree
            tree.nodes.clear()
            source, glow, output = tree.nodes.new("ShaderNodeAttribute"), tree.nodes.new("ShaderNodeEmission"), tree.nodes.new("ShaderNodeOutputMaterial")
            source.attribute_name = "Data"
            tree.links.new(source.outputs["Color"], glow.inputs["Color"])
            tree.links.new(glow.outputs[0], output.inputs["Surface"])
            item.data.materials[0] = material
            scene.cycles.samples = 8
            scene.view_settings.view_transform = "Raw"
        path = os.path.join(folder, f"trim.{name}.exr")
        scene.render.image_settings.file_format = "OPEN_EXR"
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        image = bpy.data.images.load(path)
        data = np.empty(size * size * 4, np.float32)
        image.pixels.foreach_get(data)
        raws.append(data.reshape(size, size, 4)[..., :3])
        os.remove(path)
    tone, data = raws
    tone = weather(tone, data)
    small = data.reshape(size // 2, 2, size // 2, 2, 3).mean((1, 3))
    for name, values, raw in (("coast_trim_diff.jpg", tone, False), ("coast_trim_mask.jpg", small, True)):
        height = values.shape[0]
        stored = values if raw else np.where(values <= 0.0031308, values * 12.92, 1.055 * np.maximum(values, 1e-6) ** (1 / 2.4) - 0.055)
        out = bpy.data.images.new(name, height, height, alpha=False)
        out.colorspace_settings.name = "Non-Color"
        out.pixels.foreach_set(np.concatenate([np.clip(stored, 0, 1), np.ones((height, height, 1), np.float32)], -1).astype(np.float32).ravel())
        out.filepath_raw = os.path.join(folder, name)
        out.file_format = "JPEG"
        out.save(quality=88)


if __name__ == "__main__":
    main(sys.argv[sys.argv.index("--") + 1])
