import math
import os
import random
import struct
import sys
import zlib

import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.dont_write_bytecode = True
from prepare_stage_cards import Sheet, blade, blend, capsule, finish, leaf, reset, shade, tone_material, twig

random.seed(911)
CUT = 0.40


def branch(sheet, a, direction, length, radius, depth, color, tips, spread=0.75):
    a, direction = Vector(a), Vector(direction).normalized()
    b = a + direction * length
    twig(sheet, a, b, radius, shade(color, 0.8, 1.2))
    if depth == 0:
        tips.append(b)
        return
    for _ in range(random.choice([2, 3, 3])):
        turn = Vector((random.gauss(0, spread), random.gauss(0, spread), random.gauss(0.12, spread * 0.55)))
        start = a + direction * length * random.uniform(0.55, 1.0)
        branch(sheet, start, direction + turn, length * random.uniform(0.6, 0.85), radius * 0.66, depth - 1, color, tips, spread)


def inside(ox, oz, p):
    return ox + 0.04 < p.x < ox + 0.96 and oz + 0.005 < p.z < oz + 0.95


def sage(sheet, ox, oz, tone, flower=None, tall=0.78):
    hubs = []
    for _ in range(46):
        angle, lift = random.uniform(0, math.tau), random.uniform(0.12, 1.5)
        reach = random.uniform(0.34, 0.45)
        tip = Vector((ox + 0.5 + math.cos(angle) * math.cos(lift) * reach, math.sin(angle) * math.cos(lift) * reach, oz + 0.03 + math.sin(lift) * tall * random.uniform(0.75, 1.05)))
        twig(sheet, (ox + 0.5 + random.gauss(0, 0.03), 0, oz), tip, 0.006, (0.17, 0.13, 0.10))
        hubs.append(tip)
    for _ in range(4300):
        tip = random.choice(hubs)
        t = random.uniform(0.35, 1.04)
        p = Vector((ox + 0.5, 0, oz)).lerp(tip, t) + Vector((random.gauss(0, 0.030), random.gauss(0, 0.030), random.gauss(0, 0.026)))
        if not inside(ox, oz, p):
            continue
        out = p - Vector((ox + 0.5, 0, oz + 0.18))
        depth = min(1, out.length * 2.1)
        color = shade(blend(tuple(c * 0.42 for c in tone), tone, depth), 0.8, 1.2)
        if flower and t > 0.9 and random.random() < 0.55:
            color = shade(flower, 0.85, 1.15)
        leaf(sheet, p, out.normalized() + Vector((random.gauss(0, 0.4), random.gauss(0, 0.4), random.gauss(0.35, 0.3))), (random.gauss(0, 0.6), -0.7, 0.8), random.uniform(0.022, 0.042), random.uniform(0.007, 0.012), color)


def bunch(sheet, ox, oz):
    for _ in range(760):
        angle, lift = random.uniform(0, math.tau), abs(random.gauss(0, 0.42))
        tall = random.uniform(0.42, 0.92)
        x = math.cos(angle) * math.sin(min(1.2, lift)) * tall * 0.85
        tip = Vector((ox + 0.5 + x, math.sin(angle) * 0.3, oz + tall * math.cos(min(1.2, lift))))
        tip.x = min(ox + 0.96, max(ox + 0.04, tip.x))
        color = shade(blend((0.47, 0.34, 0.15), (0.30, 0.22, 0.10), random.random()), 0.75, 1.2)
        blade(sheet, (ox + 0.5 + random.gauss(0, 0.05), random.gauss(0, 0.04), oz), tip, random.uniform(0.007, 0.014), color, bow=random.uniform(0.1, 0.45))
        if random.random() < 0.13:
            for k in range(7):
                leaf(sheet, tip - Vector((x * 0.02 * k, 0, 0.018 * k)), (random.gauss(0, 0.6), 0, 1), (0, -1, 0), 0.024, 0.006, shade((0.42, 0.30, 0.15)))


def bramble(sheet, ox, oz):
    tips = []
    for _ in range(9):
        angle = random.uniform(0, math.tau)
        branch(sheet, (ox + 0.5 + random.gauss(0, 0.02), 0, oz), (math.cos(angle) * 0.8, math.sin(angle) * 0.5, random.uniform(0.45, 1.3)), random.uniform(0.20, 0.27), 0.0085, 4, (0.33, 0.24, 0.17), tips)


def marram(sheet, ox, oz):
    for _ in range(300):
        side = random.gauss(0, 0.42)
        tall = random.uniform(0.45, 0.93) * (1 - min(0.5, abs(side) * 0.45))
        tip = Vector((min(ox + 0.96, max(ox + 0.04, ox + 0.5 + side * 0.62)), random.gauss(0, 0.2), oz + tall))
        color = shade(blend((0.40, 0.31, 0.13), (0.22, 0.24, 0.10), random.random() ** 1.4), 0.75, 1.2)
        blade(sheet, (ox + 0.5 + random.gauss(0, 0.06), random.gauss(0, 0.04), oz), tip, random.uniform(0.010, 0.019), color, bow=random.uniform(0.25, 0.75))


def yucca(sheet, ox, oz, bloom=False):
    size = 0.76 if bloom else 1.0
    for _ in range(430):
        angle, lift = random.uniform(0, math.tau), random.uniform(-0.10, 1.5)
        reach = random.uniform(0.37, 0.46) * size
        tip = Vector((ox + 0.5 + math.cos(angle) * math.cos(lift) * reach, math.sin(angle) * math.cos(lift) * reach, max(oz + 0.015, oz + 0.09 + math.sin(lift) * reach * (1.0 if bloom else 1.55))))
        color = shade((0.24, 0.18, 0.10) if lift < 0.12 else blend((0.060, 0.090, 0.045), (0.165, 0.205, 0.095), random.random()), 0.8, 1.2)
        blade(sheet, (ox + 0.5 + math.cos(angle) * 0.02, math.sin(angle) * 0.02, oz + 0.08), tip, random.uniform(0.024, 0.036), color, bow=0.05, steps=3, twist=angle + math.pi / 2)
    if not bloom:
        return
    foot, top = Vector((ox + 0.5, 0, oz)), Vector((ox + 0.525, 0, oz + 0.93))
    twig(sheet, foot, top, 0.0075, (0.26, 0.19, 0.10))
    for k in range(34):
        t = 0.56 + 0.43 * k / 33
        root = foot.lerp(top, t)
        turn = random.uniform(-1, 1)
        end = root + Vector((turn * 0.075 * (1.25 - t), random.uniform(-0.05, 0.02), 0.022))
        twig(sheet, root, end, 0.003, (0.26, 0.20, 0.11))
        for _ in range(4):
            leaf(sheet, root.lerp(end, random.uniform(0.35, 1.05)), (random.gauss(0, 0.5), 0, -1), (0, -1, 0), 0.026, 0.014, shade(blend((0.50, 0.39, 0.22), (0.36, 0.25, 0.13), random.random())))


def tumbleweed(sheet, ox, oz):
    middle = Vector((ox + 0.5, 0, oz + 0.5))
    def around():
        v = Vector((random.gauss(0, 1), random.gauss(0, 1), random.gauss(0, 1)))
        return v.normalized()
    for _ in range(420):
        a, turn = around(), around()
        reach = random.uniform(0.30, 0.445)
        last = middle + a * reach * random.uniform(0.2, 0.75)
        axis = a.cross(turn).normalized()
        color = shade(blend((0.33, 0.22, 0.11), (0.50, 0.37, 0.19), random.random()), 0.75, 1.2)
        for step in range(1, 7):
            a = (a + axis.cross(a) * 0.26 + around() * 0.07).normalized()
            p = middle + a * reach * min(1, 0.55 + step * 0.085)
            twig(sheet, last, p, 0.0052 * (1.15 - step * 0.12), color)
            if random.random() < 0.5:
                twig(sheet, p, p + (a + around() * 0.9).normalized() * 0.045, 0.003, color)
            last = p


def ocotillo(sheet, ox, oz):
    for index in range(21):
        side = (index / 20 - 0.5) * 2 + random.gauss(0, 0.06)
        top = Vector((ox + 0.5 + side * 0.40, random.uniform(-0.3, 0.1), oz + random.uniform(0.76, 0.90) * (1 - abs(side) * 0.22)))
        last = Vector((ox + 0.5 + side * 0.012, 0, oz))
        for step in range(1, 16):
            t = step / 15
            p = Vector((ox + 0.5, 0, oz)).lerp(top, t) + Vector((side * 0.05 * math.sin(t * math.pi) * -1 + random.gauss(0, 0.0025), 0, 0))
            twig(sheet, last, p, 0.0078 * (1.1 - t * 0.6), shade((0.21, 0.19, 0.13), 0.8, 1.2))
            for _ in range(9):
                leaf(sheet, last.lerp(p, random.random()), (random.gauss(0, 1), random.gauss(0, 0.5), 0.6), (0, -1, 0.3), 0.017, 0.010, shade((0.15, 0.21, 0.07)))
            last = p
        for _ in range(26):
            t = random.random()
            leaf(sheet, last + Vector((random.gauss(0, 0.006), -0.02, t * 0.055)), (random.gauss(0, 0.6), 0, 1), (0, -1, 0), 0.028, 0.008, shade((0.72, 0.10, 0.035)))


def juniper(sheet, ox, oz):
    hubs = []
    while len(hubs) < 26:
        x, y = random.uniform(0.16, 0.84), random.uniform(0.16, 0.84)
        if (x - 0.5) ** 2 + (y - 0.5) ** 2 < 0.125:
            hubs.append((x, y))
    for hx, hy in hubs:
        twig(sheet, (ox + 0.5, 0, oz + 0.45), (ox + hx, random.uniform(-0.1, 0.1), oz + hy), 0.006, (0.15, 0.11, 0.08))
    for _ in range(5200):
        hx, hy = random.choice(hubs)
        gap = Vector((random.gauss(0, 0.045), 0, random.gauss(0.01, 0.042)))
        if gap.length > 0.12:
            continue
        deep = random.uniform(-0.2, 0.2)
        light = 0.35 + 0.65 * (0.5 - deep * 1.6) + gap.z * 2.5
        color = shade(tuple(c * light for c in (0.155, 0.195, 0.085)), 0.8, 1.2)
        p = Vector((ox + hx, deep, oz + hy)) + gap
        if inside(ox, oz, p):
            leaf(sheet, p, gap * 8 + Vector((random.gauss(0, 0.4), random.gauss(0, 0.3), random.gauss(0.5, 0.3))), (0, -1, 0.4), random.uniform(0.018, 0.034), random.uniform(0.008, 0.013), color)


def pear(sheet, ox, oz):
    pads = []

    def pad(root, angle, size, depth):
        axis = Vector((math.sin(angle), 0, math.cos(angle)))
        deep = root.y + random.uniform(-0.07, 0.03)
        centre = Vector((root.x, deep, root.z)) + axis * size * 0.92
        if not (ox + 0.12 < centre.x < ox + 0.88 and centre.z < oz + 0.84):
            return
        pads.append((centre, axis, size, depth))
        if depth > 0:
            for turn in random.sample([-0.95, -0.35, 0.3, 0.9], random.choice([2, 2, 3])):
                a = angle + turn + random.gauss(0, 0.12)
                pad(centre + Vector((math.sin(a), 0, math.cos(a))) * size * 0.85, a, size * random.uniform(0.74, 0.9), depth - 1)

    for x, angle in [(0.34, -0.45), (0.45, -0.1), (0.56, 0.12), (0.67, 0.5)]:
        pad(Vector((ox + x, random.uniform(-0.06, 0.06), oz - 0.02)), angle, random.uniform(0.105, 0.125), 3)
    for centre, axis, size, depth in pads:
        side = Vector((axis.z, 0, -axis.x))
        color = shade(blend((0.10, 0.16, 0.07), (0.22, 0.27, 0.12), 1 - depth / 3), 0.88, 1.12)
        ring = []
        for k in range(20):
            a = k * math.tau / 20
            ring.append(centre + axis * math.cos(a) * size + side * math.sin(a) * size * (0.70 + 0.10 * math.cos(a)))
        for shrink, lift in [(1.0, 0.0), (0.72, 0.012)]:
            inner = [centre + (p - centre) * (shrink - 0.28) - Vector((0, lift + 0.014, 0)) for p in ring]
            outer = [centre + (p - centre) * shrink - Vector((0, lift, 0)) for p in ring]
            for k in range(20):
                n = (k + 1) % 20
                sheet.face([outer[k], outer[n], inner[n], inner[k]], tuple(c * (0.84 if shrink == 1 else 1.0) for c in color))
        sheet.face([centre + (p - centre) * 0.44 - Vector((0, 0.026, 0)) for p in ring], tuple(c * 1.06 for c in color))
        for i in range(-2, 3):
            for j in range(-2, 3):
                spot = centre + axis * (i + (j % 2) * 0.5) * size * 0.34 + side * j * size * 0.27 - Vector((0, 0.034, 0))
                if ((i + (j % 2) * 0.5) * 0.34) ** 2 + (j * 0.27 / 0.72) ** 2 < 0.8:
                    for _ in range(3):
                        blade(sheet, spot, spot + Vector((random.gauss(0, 0.010), -0.02, random.gauss(0.003, 0.010))), 0.0022, (0.78, 0.70, 0.50), bow=0, steps=1)
        if depth == 0:
            for turn in (-0.5, 0.0, 0.5):
                if random.random() < 0.7:
                    a = turn + random.gauss(0, 0.1)
                    top = centre + (axis * math.cos(a) + side * math.sin(a) * 0.8) * size
                    capsule(sheet, top, top + (axis + side * a * 0.6) * 0.026, 0.011, 0.014, shade((0.50, 0.075, 0.10)), sides=8)


def halve(field):
    return (field[::2, ::2] + field[1::2, ::2] + field[::2, 1::2] + field[1::2, 1::2]) / 4


def pack(picture, target, columns, rows):
    image = bpy.data.images.load(picture)
    image.alpha_mode = "CHANNEL_PACKED"
    width, height = image.size
    data = np.empty(width * height * 4, np.float32)
    image.pixels.foreach_get(data)
    data = data.reshape(height, width, 4)
    alpha = data[..., 3].copy()
    color = np.where(data[..., :3] <= 0.04045, data[..., :3] / 12.92, ((data[..., :3] + 0.055) / 1.055) ** 2.4)
    share = {}
    for r in range(rows):
        for c in range(columns):
            tile = alpha[r * height // rows:(r + 1) * height // rows, c * width // columns:(c + 1) * width // columns]
            share[r, c] = (tile > CUT).mean()
    levels, level = [], 0
    while True:
        kept = alpha.copy()
        tall, wide = alpha.shape
        if level and wide >= columns * 2 and tall >= rows * 2:
            for (r, c), wanted in share.items():
                part = (slice(r * tall // rows, (r + 1) * tall // rows), slice(c * wide // columns, (c + 1) * wide // columns))
                values = np.sort(alpha[part].ravel())[::-1]
                limit = values[min(len(values) - 1, int(round(wanted * min(1.22, 1 + 0.05 * level) * len(values))))]
                kept[part] = np.clip(alpha[part] * CUT / max(limit, 0.02), 0, 1)
        stored = np.where(color <= 0.0031308, color * 12.92, 1.055 * np.maximum(color, 1e-7) ** (1 / 2.4) - 0.055)
        levels.append((np.clip(np.concatenate([stored, kept[..., None]], -1), 0, 1) * 255 + 0.5).astype(np.uint8)[::-1].tobytes())
        if min(tall, wide) <= rows:
            break
        weight = np.maximum(alpha, 0.004)[..., None]
        color, alpha, level = halve(color * weight) / halve(weight), halve(alpha), level + 1
    raw = struct.pack("<3I", width, height, len(levels)) + b"".join(levels)
    packer = zlib.compressobj(9, zlib.DEFLATED, -15)
    with open(target, "wb") as out:
        out.write(struct.pack("<4sI", b"DZRT", len(raw)) + packer.compress(raw) + packer.flush())
    print("levels", len(levels), os.path.getsize(target))


def cards(folder):
    scene = reset(2048, 1536, 4, 3, 0.95, 1.7)
    sheet = Sheet()
    sage(sheet, 0, 2, (0.25, 0.285, 0.195))
    bunch(sheet, 1, 2)
    bramble(sheet, 2, 2)
    yucca(sheet, 3, 2)
    ocotillo(sheet, 0, 1)
    sage(sheet, 1, 1, (0.21, 0.235, 0.11), (0.66, 0.40, 0.045), 0.72)
    juniper(sheet, 2, 1)
    marram(sheet, 3, 1)
    yucca(sheet, 0, 0, True)
    tumbleweed(sheet, 1, 0)
    sage(sheet, 2, 0, (0.145, 0.175, 0.062), None, 0.90)
    pear(sheet, 3, 0)
    sheet.build("Cards", tone_material("Leaf", 0.25))
    picture = os.path.join(bpy.app.tempdir, "foliage.png")
    finish(scene, picture)
    pack(picture, os.path.join(folder, "desert_foliage.bin"), 4, 3)
    if "keep" in sys.argv:
        os.replace(picture, sys.argv[sys.argv.index("keep") + 1])


cards(sys.argv[sys.argv.index("--") + 1])
