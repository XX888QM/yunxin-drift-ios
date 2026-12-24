import math
import os
import random
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from prepare_stage_cards import Sheet, blade, blend, finish, leaf, reset, shade, tone_material, twig

random.seed(907)


def leaflet(sheet, root, tip, width, color, droop):
    root, tip = Vector(root), Vector(tip)
    axis = tip - root
    side = Vector((-axis.z, 0, axis.x)).normalized()
    last = None
    for step in range(6):
        t = step / 5
        point = root + axis * t + Vector((0, 0, -1)) * droop * t * t
        wide = width * (0.35 + 0.65 * math.sin(min(1, t * 2.4 + 0.25) * math.pi / 2)) * (1 - t ** 3) + 0.0012
        pair = (point - side * wide / 2, point + side * wide / 2)
        if last:
            tone = tuple(c * (0.72 + 0.42 * t) for c in color)
            middle, before = (pair[0] + pair[1]) / 2 + Vector((0, -wide * 0.35, 0)), (last[0] + last[1]) / 2 + Vector((0, -wide * 0.35, 0))
            sheet.face([last[0], before, middle, pair[0]], tone)
            sheet.face([before, last[1], pair[1], middle], tuple(c * 0.80 for c in tone))
        last = pair


def frond(sheet, ox, oz, fresh, edge, count, ragged):
    height = 1.94
    last = None
    for step in range(25):
        t = step / 24
        point = (ox + 0.5 + math.sin(t * 2.2) * 0.012, 0, oz + 0.03 + height * t)
        if last:
            twig(sheet, last, point, 0.013 * (1 - t) + 0.003, blend((0.34, 0.30, 0.13), (0.17, 0.22, 0.06), t))
        last = point
    for index in range(count):
        t = 0.10 + 0.90 * index / (count - 1)
        reach = 0.46 * math.sin(min(1.0, (t - 0.04) * 1.9 + 0.22) * math.pi / 2) * (1 - max(0, t - 0.52) ** 1.5 * 2.35)
        for side in (-1, 1):
            if random.random() < ragged:
                continue
            length = max(0.05, reach * random.uniform(0.90, 1.05))
            angle = math.radians(58 - 34 * t + random.uniform(-5, 5))
            base = (ox + 0.5, random.uniform(-0.02, 0.02), oz + 0.03 + height * t * 0.985)
            tip = (ox + 0.5 + side * length * math.sin(angle), random.uniform(-0.14, 0.10), base[2] + length * math.cos(angle) * 0.9)
            tip = (min(ox + 0.985, max(ox + 0.015, tip[0])), tip[1], min(oz + 1.985, tip[2]))
            color = shade(blend(fresh, edge, random.random() ** 2 * 0.8), 0.72, 1.24)
            leaflet(sheet, base, tip, random.uniform(0.017, 0.024), color, length * random.uniform(0.04, 0.24))


def tufts(sheet, ox, oz, hubs, count, size, low, high, spread, width, up):
    for hx, hz, hy in hubs:
        light = 0.45 + 0.75 * min(1, max(0, hz * 0.7 + (0.25 - hy) * 0.8))
        for _ in range(count):
            angle, lift = random.uniform(0, math.tau), random.uniform(-0.7, 1.0)
            way = Vector((math.cos(angle) * math.cos(lift), -abs(math.sin(angle)) * 0.4, math.sin(lift) + up)).normalized()
            root = Vector((ox + hx, hy, oz + hz)) + Vector((random.gauss(0, spread), 0, random.gauss(0, spread)))
            tip = root + way * size * random.uniform(0.65, 1.15)
            wide = Vector((-way.z, 0, way.x)).normalized() * width
            tone = shade(tuple(c * light for c in blend(low, high, random.random())), 0.75, 1.25)
            sheet.face([root - wide, root + wide, tip + wide * 0.3, tip - wide * 0.3], tone)


def ball(count, radius, rows=1.0):
    hubs = []
    while len(hubs) < count:
        x, z = random.uniform(-1, 1), random.uniform(-1, 1)
        if x * x + z * z < 1:
            hubs.append((0.5 + x * radius, 0.5 + z * radius * rows, random.uniform(-0.25, 0.25)))
    return sorted(hubs, key=lambda hub: -hub[2])


def pine(sheet, ox, oz):
    for _ in range(12):
        angle = random.uniform(0, math.tau)
        twig(sheet, (ox + 0.5, 0.1, oz + 0.40), (ox + 0.5 + math.cos(angle) * 0.38, 0.1, oz + 0.48 + math.sin(angle) * 0.34), 0.007, (0.16, 0.10, 0.065))
    tufts(sheet, ox, oz, ball(150, 0.385), 90, 0.092, (0.028, 0.060, 0.022), (0.115, 0.175, 0.050), 0.013, 0.0022, 0.35)


def cypress(sheet, ox, oz):
    hubs = [(min(0.93, max(0.07, random.gauss(0.5, 0.20))), random.uniform(0.04, 0.80), random.uniform(-0.25, 0.25)) for _ in range(270)]
    tufts(sheet, ox, oz, sorted(hubs, key=lambda hub: -hub[2]), 70, 0.115, (0.020, 0.042, 0.020), (0.070, 0.115, 0.042), 0.018, 0.0036, 1.35)


def bloom(sheet, ox, oz, base, petal, leaves, blooms):
    hubs = ball(46, 0.36)
    for _ in range(leaves):
        hx, hz, hy = random.choice(hubs)
        point = (ox + min(0.95, max(0.05, hx + random.gauss(0, 0.05))), hy, oz + min(0.95, max(0.05, hz + random.gauss(0, 0.05))))
        leaf(sheet, point, (random.gauss(0, 1), random.gauss(0, 0.3), random.gauss(0.2, 0.9)), (random.gauss(0, 0.5), -1, 0.5), random.uniform(0.04, 0.065), 0.030, shade(tuple(c * (0.75 - hy) for c in base)))
    for _ in range(blooms):
        hx, hz, hy = random.choice(hubs)
        x, z = min(0.95, max(0.05, hx + random.gauss(0, 0.055))), min(0.95, max(0.05, hz + random.gauss(0, 0.055)))
        color = shade(random.choice(petal), 0.75, 1.2)
        for part in range(3):
            angle = part * math.tau / 3 + random.uniform(-0.4, 0.4)
            leaf(sheet, (ox + x, hy - 0.16, oz + z), (math.cos(angle), -0.3, math.sin(angle)), (0, -1, 0.3), random.uniform(0.026, 0.040), 0.030, color)


def agave(sheet, ox, oz):
    for index in range(40):
        share = index / 39
        angle = index * 2.39996
        lift = 0.18 + 1.25 * share
        reach = 0.47 * (1 - share * 0.30)
        root = Vector((ox + 0.5, 0, oz + 0.04))
        way = Vector((math.cos(angle) * math.cos(lift), math.sin(angle) * math.cos(lift), math.sin(lift)))
        tip = root + way * reach * (1 + 0.65 * share)
        tip.z = max(oz + 0.10, min(oz + 0.95, tip.z))
        side = way.cross(Vector((0, 0, 1))).normalized()
        front = 0.62 + 0.38 * (0.5 - 0.5 * math.sin(angle))
        last = None
        for step in range(7):
            t = step / 6
            point = root + (tip - root) * t + Vector((0, 0, 0.05 * math.sin(t * math.pi)))
            wide = 0.050 * (0.55 + 1.15 * t) * (1 - t ** 3.2) + 0.001
            trio = (point - side * wide, point + Vector((0, 0.0, -wide * 0.7)), point + side * wide)
            if last:
                tone = tuple(c * front * (0.62 + 0.5 * t) for c in blend((0.15, 0.225, 0.165), (0.30, 0.38, 0.27), share))
                sheet.face([last[0], last[1], trio[1], trio[0]], tone)
                sheet.face([last[1], last[2], trio[2], trio[1]], tuple(c * 0.82 for c in tone))
                for s, k in ((0, 0), (2, 2)):
                    rim = (trio[k] - trio[1]).normalized() * 0.006
                    sheet.face([last[s], last[s] + rim, trio[k] + rim, trio[k]], (0.46, 0.46, 0.24))
            last = trio


def marram(sheet, ox, oz):
    for _ in range(430):
        x = random.gauss(0, 0.115)
        lean = x * 2.4 + random.gauss(0.05, 0.16)
        tall = random.uniform(0.30, 0.90) * (1 - abs(x) * 0.6)
        color = shade(blend((0.150, 0.190, 0.085), (0.42, 0.36, 0.19), random.random() ** 1.4), 0.75, 1.2)
        tip = (min(ox + 0.97, max(ox + 0.03, ox + 0.5 + x + lean)), random.uniform(-0.25, 0.25), oz + tall)
        blade(sheet, (ox + 0.5 + x, random.uniform(-0.12, 0.12), oz), tip, random.uniform(0.012, 0.021), color, bow=random.uniform(0.15, 0.5), steps=7)
    for _ in range(12):
        x = random.gauss(0, 0.10)
        top = (ox + 0.5 + x * 2.0, -0.15, oz + random.uniform(0.72, 0.95))
        twig(sheet, (ox + 0.5 + x, 0, oz), top, 0.0065, (0.38, 0.33, 0.18))
        for _ in range(70):
            t = random.random()
            leaf(sheet, (top[0] + random.gauss(0, 0.006), top[1], top[2] - t * 0.17), (random.gauss(0, 0.35), 0, 1), (0, -1, 0), 0.030, 0.007, shade((0.40, 0.335, 0.19)))


def carpet(sheet, ox, oz):
    for _ in range(1500):
        x = min(0.96, max(0.04, random.gauss(0.5, 0.22)))
        top = 0.44 * math.exp(-((x - 0.5) / 0.32) ** 4)
        z = random.uniform(0.0, max(0.03, top))
        leaf(sheet, (ox + x, random.uniform(-0.2, 0.2), oz + z), (random.gauss(0, 0.7), -0.2, 1), (0, -1, 0.2), 0.062, 0.014, shade(blend((0.07, 0.12, 0.05), (0.20, 0.28, 0.10), z * 2.2)))
    for _ in range(100):
        x = min(0.93, max(0.07, random.gauss(0.5, 0.21)))
        top = 0.44 * math.exp(-((x - 0.5) / 0.32) ** 4)
        z = top * random.uniform(0.25, 1.05)
        color = shade(random.choice([(0.72, 0.06, 0.34), (0.80, 0.12, 0.42), (0.78, 0.60, 0.12)]), 0.85, 1.15)
        for k in range(9):
            angle = k * math.tau / 9
            leaf(sheet, (ox + x, -0.26, oz + z + 0.02), (math.cos(angle), -0.2, math.sin(angle)), (0, -1, 0.1), 0.027, 0.008, color)


def skirt(sheet, ox, oz):
    for _ in range(360):
        x = random.uniform(-0.30, 0.30)
        tip = (ox + 0.5 + x * 1.55 + random.gauss(0, 0.05), random.uniform(-0.2, 0.2), oz + random.uniform(0.02, 0.45) + abs(x) * 0.5)
        tone = shade(blend((0.24, 0.155, 0.075), (0.46, 0.33, 0.17), random.random()), 0.6, 1.2)
        blade(sheet, (ox + 0.5 + x * 0.55, random.uniform(-0.1, 0.1), oz + random.uniform(0.75, 0.97)), tip, random.uniform(0.010, 0.022), tone, bow=random.uniform(-0.1, 0.1))


def olive(sheet, ox, oz):
    hubs = ball(60, 0.37)
    for hx, hz, _ in hubs[::4]:
        twig(sheet, (ox + 0.5, 0.05, oz + 0.45), (ox + hx, 0.05, oz + hz), 0.005, (0.17, 0.14, 0.11))
    for _ in range(3000):
        hx, hz, hy = random.choice(hubs)
        point = (ox + min(0.95, max(0.05, hx + random.gauss(0, 0.045))), hy, oz + min(0.95, max(0.05, hz + random.gauss(0, 0.045))))
        base = random.choice([(0.105, 0.150, 0.065), (0.150, 0.185, 0.100), (0.235, 0.265, 0.185)])
        leaf(sheet, point, (random.gauss(0, 1), random.gauss(0, 0.3), random.gauss(0.1, 1)), (random.gauss(0, 0.6), -1, 0.5), random.uniform(0.045, 0.070), 0.013, shade(tuple(c * (0.80 - hy) for c in base)))


def main(target):
    scene = reset(2048, 2048, 4, 4, 0.95, 1.7)
    scene.cycles.samples = int(os.environ.get("COAST_SAMPLES", "72"))
    sheet = Sheet()
    frond(sheet, 0, 2, (0.115, 0.175, 0.045), (0.235, 0.255, 0.075), 92, 0.0)
    frond(sheet, 1, 2, (0.095, 0.155, 0.045), (0.270, 0.270, 0.085), 78, 0.05)
    frond(sheet, 2, 2, (0.215, 0.205, 0.080), (0.440, 0.330, 0.160), 66, 0.13)
    pine(sheet, 3, 3)
    cypress(sheet, 3, 2)
    bloom(sheet, 0, 1, (0.085, 0.150, 0.045), [(0.50, 0.035, 0.20), (0.57, 0.060, 0.25), (0.42, 0.030, 0.21)], 1100, 520)
    olive(sheet, 1, 1)
    agave(sheet, 2, 1)
    marram(sheet, 3, 1)
    carpet(sheet, 0, 0)
    skirt(sheet, 1, 0)
    bloom(sheet, 2, 0, (0.080, 0.140, 0.050), [(0.82, 0.76, 0.70), (0.80, 0.36, 0.42), (0.84, 0.62, 0.58)], 1500, 210)
    bloom(sheet, 3, 0, (0.100, 0.150, 0.055), [(0.47, 0.36, 0.105), (0.40, 0.31, 0.095), (0.52, 0.42, 0.16)], 1500, 330)
    sheet.build("Flora", tone_material("Leaf", 0.34))
    finish(scene, target)


if __name__ == "__main__":
    main(sys.argv[sys.argv.index("--") + 1])
