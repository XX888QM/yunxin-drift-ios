import math

from mathutils import Vector
from mathutils.bvhtree import BVHTree

import wheels
from mesh import outward, strip
from trim import REAR, Flat, inset, smooth


def holds(poly, q):
    x, y = q
    return sum((b[1] > y) != (a[1] > y) and x < (a[0] - b[0]) * (y - b[1]) / (a[1] - b[1]) + b[0] for a, b in zip(poly, poly[1:] + poly[:1])) % 2 == 1


def honeycomb(car, frame, poly, pitch, sink, wall=.0050, deep=.007, look="gloss", origin=None, holes=()):
    side = pitch / math.sqrt(3)
    xs, zs = [p[0] for p in poly], [p[1] for p in poly]
    centred = frame.u == 0 if isinstance(frame, Flat) else False
    x0 = 0 if centred else min(xs)
    base = origin if origin is not None else (min(zs) + max(zs)) / 2
    spots, verts, faces = {}, [], []

    edge = inset(poly, -.004)

    def spot(q, depth):
        if not holds(edge, q):
            near = []
            for a, b in zip(edge, edge[1:] + edge[:1]):
                d = (b[0] - a[0], b[1] - a[1])
                k = min(1, max(0, ((q[0] - a[0]) * d[0] + (q[1] - a[1]) * d[1]) / max(1e-12, d[0] ** 2 + d[1] ** 2)))
                near.append((a[0] + d[0] * k, a[1] + d[1] * k))
            q = min(near, key=lambda c: math.dist(c, q))
            q = (max(0, q[0]), q[1]) if centred else q
        key = (round(q[0], 4), round(q[1], 4), depth)
        if key not in spots:
            try:
                p, n = car.on(frame, q, -depth)
            except ValueError:
                spots[key] = None
                return None
            spots[key] = len(verts)
            verts.append(p)
        return spots[key]

    first, last = math.floor((min(zs) - base) / (side * 1.5)) - 1, math.ceil((max(zs) - base) / (side * 1.5)) + 1
    for j in range(first, last + 1):
        for i in range(-1, math.ceil((max(xs) - x0) / pitch) + 2):
            c = (x0 + i * pitch + (pitch / 2 if j % 2 else 0), base + j * side * 1.5)
            if centred and c[0] < -1e-6 or any(math.dist(c, h[:2]) < h[2] for h in holes):
                continue
            ring = [(c[0] + side * math.sin(math.tau * k / 6), c[1] + side * math.cos(math.tau * k / 6)) for k in range(6)]
            if not any(holds(poly, q) for q in ring + [c]):
                continue
            k1 = 1 - wall / pitch * 2
            for a, b in zip(ring, ring[1:] + ring[:1]):
                if centred and min(a[0], b[0]) < -1e-6:
                    continue
                inner = [(c[0] + (q[0] - c[0]) * k1, c[1] + (q[1] - c[1]) * k1) for q in (a, b)]
                ids = [spot(a, sink), spot(b, sink), spot(inner[1], sink + deep), spot(inner[0], sink + deep)]
                ids = [k for i, k in enumerate(ids) if k != ids[i - 1]]
                if None not in ids and len(set(ids)) > 2:
                    faces.append(ids)
    n = car.on(frame, poly[0])[1]
    turn = lambda f: f if (verts[f[1]] - verts[f[0]]).cross(verts[f[2]] - verts[f[0]]).dot(car.skin.nearest(verts[f[0]])[1]) > 0 else f[::-1]
    car.put(look, verts, [turn(f) for f in faces], angle=180, mirror=True)


def stroke(car, frame, points, width, sink=.004, depth=.012, look="lamp", crown=.0015, steps=6, mirror=True):
    car.put(look, *strip(car.path(frame, smooth(points, steps), -sink), width, depth, crown), angle=45, mirror=mirror)


def undertray(car, half, line):
    v = [Vector((x * (wide[0] if wide else half), y, z)) for y, z, *wide in line for x in (-1, 1)]
    f = [[2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2] for i in range(len(line) - 1)]
    car.put("dark", v, f, 60)
    car.put("dark", [p + Vector((0, 0, .004)) for p in v], [k[::-1] for k in f], 60)


def venturi(car, xs, top):
    for x, top in zip(xs, top if isinstance(top, tuple) else (top,) * len(xs)):
        y = car.skin.on(REAR, (x, top - .03))[0].y
        line = [(y + .012, top), (y + .016, .320), (y + .040, .200), (y + .075, .132), (y + .120, .098), (y + .300, .078), (y + .420, .080), (y + .420, .110), (y + .20, .30), (y + .10, top)]
        line = [line[0], *smooth(line[1:7], 2), *line[7:]]
        m = len(line)
        cy, cz = y + .16, .22
        v = []
        for q, k in ((-.0042, .003), (-.0020, 0), (.0020, 0), (.0042, .003)):
            for a, b in line:
                d = Vector((cy - a, cz - b)).normalized() * k
                v.append(Vector((x + q, a + d.x, b + d.y)))
        f = [[r * m + i, r * m + (i + 1) % m, (r + 1) * m + (i + 1) % m, (r + 1) * m + i] for r in range(3) for i in range(m)]
        car.put("gloss", *outward(v, f + [list(range(m))[::-1], [3 * m + i for i in range(m)]]), angle=30, mirror=x > 0)


def weld(shell, angle):
    limit = math.cos(math.radians(angle))
    groups, slot, verts, normals = {}, [], [], []
    for p, n in zip(shell.v, shell.n):
        n = Vector(n)
        group = groups.setdefault(tuple(round(k, 5) for k in p), [])
        hit = next((i for i in group if normals[i].normalized().dot(n) > limit), None)
        if hit is None:
            hit = len(verts)
            group.append(hit)
            verts.append(p)
            normals.append(Vector())
        normals[hit] += n
        slot.append(hit)
    faces = [[slot[i] for k, i in enumerate(f) if slot[i] != slot[f[k - 1]]] for f in shell.f]
    shell.v, shell.n, shell.f = verts, [tuple(n.normalized()) for n in normals], [f for f in faces if len(f) > 2]


def prune(car, keep=("glass", "cover", "lexan", "lamp", "tail", "stop", "bore_l", "bore_r")):
    eyes = []
    for high, count, far in ((.03, 16, 5), (.40, 24, 5), (1.0, 24, 5), (1.9, 24, 5), (3.2, 20, 4.5), (5.0, 12, 3), (7.0, 4, .5), (3.6, 24, 5), (2.5, 20, 4.5), (4.2, 16, 4), (.9, 12, 2.6), (1.7, 12, 2.4)):
        eyes += [Vector((far * math.sin(math.tau * (k + .37) / count), far * 1.15 * math.cos(math.tau * (k + .37) / count), high)) for k in range(count)]
    eyes = [eyes[(i * 61) % len(eyes)] for i in range(len(eyes))]
    verts, faces = [], []
    for look, shell in car.shells.items():
        if look not in ("glass", "cover", "lexan"):
            base = len(verts)
            verts += [Vector(p) for p in shell.v]
            faces += [[base + i for i in f] for f in shell.f]
    tree = BVHTree.FromPolygons(verts, faces)
    for look, shell in car.shells.items():
        if look in keep:
            continue
        points, left = [Vector(p) for p in shell.v], []
        recent = 0
        for f in shell.f:
            ring = [points[i] for i in f]
            middle = sum(ring, Vector()) / len(ring)
            n = sum(((ring[a] - ring[0]).cross(ring[a + 1] - ring[0]) for a in range(1, len(ring) - 1)), Vector())
            size = n.length
            n.normalize()
            spots = [middle] + [middle.lerp(q, .86) for q in ring]
            if size > .004:
                spots += [middle.lerp((q + r) / 2, .9) for q, r in zip(ring, ring[1:] + ring[:1])] + [middle.lerp(q, .45) for q in ring]
            if size > .02:
                spots += [middle.lerp(q.lerp(r, k), h) for q, r in zip(ring, ring[1:] + ring[:1]) for k in (.25, .75) for h in (.35, .65, .95)]
            seen = False
            for p in spots:
                for k in range(len(eyes)):
                    eye = eyes[(recent + k) % len(eyes)]
                    d = eye - p
                    if d.dot(n) <= 0:
                        continue
                    d.normalize()
                    if tree.ray_cast(p + n * 2e-4 + d * 2e-4, d)[0] is None:
                        seen, recent = True, (recent + k) % len(eyes)
                        break
                if seen:
                    break
            if seen:
                left.append(f)
        used = sorted({i for f in left for i in f})
        slot = {i: k for k, i in enumerate(used)}
        shell.v, shell.n = [shell.v[i] for i in used], [shell.n[i] for i in used]
        shell.f = [[slot[i] for i in f] for f in left]


def finish(car, angles):
    prune(car)
    for look, shell in car.shells.items():
        weld(shell, angles.get(look, 4))


def tyre(w):
    h, r, rim = w.half, w.radius, w.rim
    s = r - rim
    tread = [q for u in (-.45, 0, .45) for q in ((h * u - .0065, r), (h * u, r - .0065), (h * u + .0065, r))]
    w.ring("tyre", [(-h * .84, rim - .004), (-h, rim + s * .46), (-h * .80, r - .0015)] + tread + [
        (h * .82, r - .0014), (h * .92, r - s * .13), (h * .985, r - s * .42), (h, r - s * .52), (h * 1.002, rim + s * .40), (h * .994, rim + s * .37),
        (h * .985, rim + s * .19), (h * .95, rim + .007), (h * .84, rim - .006)], 54, 50)
    v, f = [], []
    for i in range(36):
        a = math.tau * i / 36
        b = len(v)
        for da, u, lift in ((0, .60, 0), (.030, .60, 0), (.044, .80, -.0010), (.050, .895, -.0080), (.037, .895, -.0080), (.022, .80, -.0010)):
            v.append((h * u, (r + lift) * math.cos(a + da), (r + lift) * math.sin(a + da)))
        f += [[b, b + 1, b + 2, b + 5], [b + 5, b + 2, b + 3, b + 4]]
    w.put("detail", v, f, 20)


wheels.TYRES["cup"] = tyre
