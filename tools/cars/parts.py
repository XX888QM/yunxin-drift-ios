import math

from mathutils import Euler, Matrix, Vector

import trim
import wheels
from mesh import blade, block, facing, letters, outward, outward_lathe, strip, sweep, tube
from trim import REAR, SIDE, TOP

UP = Vector((0, 0, 1))


def ring_points(shape, w, h, count=36, tilt=0.0):
    power = {"round": 2.0, "oval": 2.4, "rect": 7.0, "trap": 7.0, "hex": 2.0}[shape]
    out = []
    for i in range(count):
        a = math.tau * i / count
        c, s = math.cos(a), math.sin(a)
        r = (abs(c) ** power + abs(s) ** power) ** (-1 / power)
        if shape == "hex":
            r = math.cos(math.pi / 6) / math.cos((a % (math.pi / 3)) - math.pi / 6)
        x, y = r * c * w / 2, r * s * h / 2
        out.append((x * (1 + (.16 * y / (h / 2) if shape == "trap" else 0)) + tilt * y, y))
    return out


def light(car, lens, points, width, sink=.0070, depth=.010, look="lamp", crown=.0015, steps=5, angle=50, raw=False):
    chain = car.path(lens.frame, points if raw else lens.curve(points, steps), -sink)
    car.put(look, *strip(chain, width, depth, crown), angle=angle, mirror=True)


def patch(car, lens, u0, u1, v0, v1, sink=.004, thick=.010, look="ruby", nu=6, nv=3, slant=0.0, bevel=.0022):
    spots = [[car.on(lens.frame, lens.at(min(1, max(0, u0 + (u1 - u0) * i / nu + slant * (v0 + (v1 - v0) * j / nv - .5))), v0 + (v1 - v0) * j / nv)) for j in range(nv + 1)]
             for i in range(nu + 1)]
    ring = [(i, 0) for i in range(nu + 1)] + [(nu, j) for j in range(1, nv + 1)] + [(i, nv) for i in range(nu - 1, -1, -1)] + [(0, j) for j in range(nv - 1, 0, -1)]
    centre = sum((spots[i][j][0] for i, j in ring), Vector()) / len(ring)
    verts = [p - n * sink for col in spots for p, n in col]
    faces = [[i * (nv + 1) + j, (i + 1) * (nv + 1) + j, (i + 1) * (nv + 1) + j + 1, i * (nv + 1) + j + 1] for i in range(nu) for j in range(nv)]
    base = len(verts)
    for i, j in ring:
        p, n = spots[i][j]
        out = p - centre
        out = (out - n * out.dot(n)).normalized()
        verts += [p - n * (sink + bevel) + out * bevel, p - n * (sink + thick) + out * bevel]
    m = len(ring)
    for k in range(m):
        a, b = ring[k], ring[(k + 1) % m]
        l = (k + 1) % m
        faces += [[b[0] * (nv + 1) + b[1], a[0] * (nv + 1) + a[1], base + 2 * k, base + 2 * l], [base + 2 * l, base + 2 * k, base + 2 * k + 1, base + 2 * l + 1]]
    v, f = [Vector(p) for p in verts], faces
    n = spots[nu // 2][nv // 2][1]
    k = f[0]
    if (v[k[1]] - v[k[0]]).cross(v[k[2]] - v[k[0]]).dot(n) < 0:
        f = [q[::-1] for q in f]
    car.put(look, v, f, angle=30, mirror=True)


def module(car, lens, u, v, w, h, sink=.020, look="lamp", lean=.3, bezel="metal"):
    q = lens.at(u, v)
    p, n = car.on(lens.frame, q)
    ahead = car.on(lens.frame, lens.at(min(1, u + .06), v))[0]
    back = car.on(lens.frame, lens.at(max(0, u - .06), v))[0]
    aim = Vector((n.x * .8, math.copysign(max(.35, abs(n.y)), n.y), n.z * .15)).normalized()
    p = p - n * sink
    x = ahead - back
    x = (x - aim * x.dot(aim)).normalized()
    y = (UP - aim * UP.dot(aim)).normalized()
    up = (x * lean + y * math.sqrt(1 - lean * lean)).normalized()
    corner = lambda k, d: [p + x * (sx * (w / 2 - k)) + up * (sy * (h / 2 - k)) + aim * d for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    def shell(levels, name, angle):
        rows = [corner(*l) for l in levels]
        verts = [q for r in rows for q in r]
        faces = [[4 * i + k, 4 * i + (k + 1) % 4, 4 * i + 4 + (k + 1) % 4, 4 * i + 4 + k] for i in range(len(rows) - 1) for k in range(4)]
        faces.append([4 * len(rows) - 4 + k for k in range(4)])
        flip = (rows[-1][1] - rows[-1][0]).cross(rows[-1][2] - rows[-1][0]).dot(aim) < 0
        car.put(name, verts, [f[::-1] for f in faces] if flip else faces, angle, mirror=True)
    shell([(0, -.030), (0, .002), (.0012, .0034), (.0026, .0030), (.0032, -.004)], bezel, 25)
    shell([(.0032, -.0045), (.0038, .0006), (.0052, .0016)], look, 60)


def projector(car, lens, u, v, r, sink=.022, look="lamp", halo=True, bezel="metal"):
    p, n = car.on(lens.frame, lens.at(u, v))
    aim = Vector((n.x * .75, math.copysign(max(.4, abs(n.y)), n.y), n.z * .15)).normalized()
    m = facing(p - n * sink, aim) @ Matrix.Rotation(-math.pi / 2, 4, "Y")
    for name, profile in ((bezel, [(-.030, r), (.002, r), (.0040, r * .95), (.0032, r * .86), (-.004, r * .82)]),
                          ("optics", [(-.004, r * .82), (-.010, r * .70), (-.010, 0)]),
                          (look, [(-.010, r * .60), (-.001, r * .56), (.0045, r * .34), (.0060, 0)])):
        car.put(name, *outward_lathe(profile, 28, m), angle=45, mirror=True)
    if halo:
        car.put(look, *outward_lathe([(.0010, r * 1.10), (.0050, r * 1.12), (.0050, r * 1.24), (.0010, r * 1.26)], 32, m), angle=30, mirror=True)


def hoop(car, frame, q, r, width=.012, sink=.010, look="lamp", shape="round", start=0.0, end=1.0, aim=None, squash=1.0, count=40):
    p, n = car.on(frame, q)
    aim = aim or Vector((n.x * .6, math.copysign(1, n.y), 0)).normalized()
    m = facing(p - n * sink, aim)
    pts = ring_points(shape, 2 * r, 2 * r * squash, count)
    a, b = round(start * count), round(end * count)
    whole = b - a >= count
    chain = [m @ Vector((*pts[i % count], 0)) for i in range(a, b if whole else b + 1)]
    car.put(look, *tube(chain, width / 2, 6, closed=whole, squash=1.0), angle=60, mirror=True)


def reflector(car, frame, points, width=.016, sink=.010, look="ruby"):
    car.put(look, *strip(car.path(frame, trim.smooth(points, 4), -sink), width, .014, .002), angle=40, mirror=True)


def grille(car, frame, poly, style="hex", pitch=.034, sink=.030, width=.0042, look="gloss", rows=None, origin=0.0, half=True, holes=()):
    poly = trim.inset([tuple(p[:2]) for p in poly], .0006)
    x0, x1 = min(p[0] for p in poly), max(p[0] for p in poly)
    z0, z1 = min(p[1] for p in poly), max(p[1] for p in poly)
    if half:
        x0 = 0.0
    lines = []
    if style == "hex":
        step = (rows[1] - rows[0]) if rows else pitch * .75
        side = step / 1.5
        wide = side * math.sqrt(3)
        base = rows[0] if rows else z0 + step * .5
        first, last = math.floor((z0 - base) / step) - 1, math.ceil((z1 - base) / step) + 1
        for j in range(first, last + 1):
            z = base + j * step
            shift = wide / 2 if j % 2 else 0
            for i in range(math.floor((x0 - origin) / wide) - 1, math.ceil((x1 - origin) / wide) + 2):
                x = origin + i * wide + shift
                a, b, c = (x - wide / 2, z - side / 4), (x, z + side / 4), (x + wide / 2, z - side / 4)
                lines += [(a, b), (b, c), (b, (x, z + step - side / 4))]
    elif style == "diamond":
        tall = pitch * 1.25
        n = math.ceil((z1 - z0) / tall)
        for i in range(-n - 1, math.ceil((x1 - x0) / pitch) + n + 2):
            x = x0 + i * pitch
            for sign in (1, -1):
                lines += [((x + sign * pitch * j, z0 + tall * j), (x + sign * pitch * (j + 1), z0 + tall * (j + 1))) for j in range(n)]
    elif style == "bars":
        lines += [((x0 + i * pitch, z0), (x0 + i * pitch, z1)) for i in range(math.ceil((x1 - x0) / pitch) + 1)]
    else:
        lines += [((x0 + i * pitch, z0), (x0 + i * pitch, z1)) for i in range(math.ceil((x1 - x0) / pitch) + 1)]
        lines += [((x0, z0 + j * pitch), (x1, z0 + j * pitch)) for j in range(math.ceil((z1 - z0) / pitch) + 1)]
    seen, spots, verts, normals, faces = set(), {}, [], [], []

    def spot(q):
        key = (round(q[0], 5), round(q[1], 5))
        if key not in spots:
            try:
                spots[key] = car.on(frame, q, -sink)
            except ValueError:
                spots[key] = None
        return spots[key]

    for a, b in lines:
        for p, q in trim.chop(poly, a, b):
            if half and max(p[0], q[0]) <= 1e-5:
                continue
            if half and min(p[0], q[0]) < 0:
                p, q = (p, q) if p[0] < q[0] else (q, p)
                k = p[0] / (p[0] - q[0])
                p = (0.0, p[1] + (q[1] - p[1]) * k)
            key = tuple(sorted(((round(p[0], 4), round(p[1], 4)), (round(q[0], 4), round(q[1], 4)))))
            if key in seen or math.dist(p, q) < .0015:
                continue
            middle = ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)
            if any(math.dist(middle, h[:2]) < h[2] for h in holes):
                continue
            seen.add(key)
            cells = max(1, math.ceil(math.dist(p, q) / .055))
            run = [spot((p[0] + (q[0] - p[0]) * k / cells, p[1] + (q[1] - p[1]) * k / cells)) for k in range(cells + 1)]
            for (s, n), (e, m) in zip(run, run[1:]) if None not in run else ():
                t = (e - s).normalized()
                w = t.cross(n).normalized() * (width / 2)
                c = len(verts)
                verts += [s - w - n * width * .5, s, s + w - n * width * .5, e - w - m * width * .5, e, e + w - m * width * .5]
                faces += [[c, c + 1, c + 4, c + 3], [c + 1, c + 2, c + 5, c + 4]]
    if verts:
        v, f = verts, faces
        fixed = []
        for k in f:
            face_n = (v[k[1]] - v[k[0]]).cross(v[k[2]] - v[k[0]])
            out = car.skin.nearest(Vector((abs(v[k[0]].x), v[k[0]].y, v[k[0]].z)))[1]
            fixed.append(k if face_n.dot(out) > 0 else k[::-1])
        car.put(look, v, fixed, angle=120, mirror=True)


def slats(car, frame, poly, levels, chord=.040, height=.012, sink=.010, look="gloss", tilt=-8, grow=.004):
    poly = trim.inset([tuple(p[:2]) for p in poly], -grow)
    x0, x1 = min(p[0] for p in poly) - .01, max(p[0] for p in poly) + .01
    whole = min(p[0] for p in poly) < -.01 and isinstance(frame, trim.Flat) and frame.u == 0
    for z in levels:
        for a, b in trim.chop(poly, (x0, z), (x1, z)):
            count = max(3, math.ceil(math.dist(a, b) / .055))
            chain = car.path(frame, [(a[0] + (b[0] - a[0]) * i / count, z) for i in range(count + 1)], -sink)
            level = [(p, Vector((n.x * .5, math.copysign(1, n.y), 0)).normalized() if abs(n.y) > .2 else Vector((n.x, n.y, 0)).normalized()) for p, n in chain]
            car.put(look, *blade(level, chord, height, UP, math.radians(tilt)), angle=45, mirror=not whole)


def louvres(car, frame, poly, count, angle=0.0, chord=.030, height=.006, sink=.006, look="gloss", tilt=35, grow=.003):
    poly = trim.inset([tuple(p[:2]) for p in poly], -grow)
    a = math.radians(angle)
    d, up = Vector((math.cos(a), math.sin(a))), Vector((-math.sin(a), math.cos(a)))
    low, high = min(up.dot(Vector(p)) for p in poly), max(up.dot(Vector(p)) for p in poly)
    mid = sum((Vector(p) for p in poly), Vector((0, 0))) / len(poly)
    for i in range(count):
        o = d * d.dot(mid) + up * (low + (high - low) * (i + .5) / count)
        for p, q in trim.chop(poly, tuple(o - d * 3), tuple(o + d * 3)):
            if math.dist(p, q) < .012:
                continue
            k = max(2, math.ceil(math.dist(p, q) / .05))
            chain = car.path(frame, [(p[0] + (q[0] - p[0]) * j / k, p[1] + (q[1] - p[1]) * j / k) for j in range(k + 1)], -sink)
            t = (chain[-1][0] - chain[0][0]).normalized()
            across = chain[0][1].cross(t).normalized()
            car.put(look, *blade(chain, chord, height, across if across.z >= 0 else -across, math.radians(tilt)), angle=45, mirror=True)


def fin(car, frame, points, chord=.045, height=.010, sink=.006, look="paint", up=None, tilt=0.0, steps=5):
    chain = car.path(frame, trim.smooth(points, steps), -sink)
    t = (chain[-1][0] - chain[0][0]).normalized()
    across = up or chain[0][1].cross(t).normalized()
    car.put(look, *blade(chain, chord, height, Vector(across), math.radians(tilt)), angle=40, mirror=True)


def _apron(car, rows, low, reach, thick, depth, look, edge, fade):
    sections, tips = [], []
    last = len(rows) - 1
    for i, (p, n, top) in enumerate(rows):
        k = fade(i / last)
        out = reach * k - .010 * (1 - min(1, k))
        t = thick * (.35 + .65 * k)
        z = low + (top - .004 - t - low) * (1 - min(1, k)) ** 1.3
        o = Vector((p.x, p.y, 0))
        at = lambda d, h: o + n * d + UP * h
        sections.append([at(out - .004, z), at(out, z + t * .35), at(out - .001, z + t), at(-.006, z + t + .004), at(-.010, top + .010), at(-.030, top + .010), at(-depth, z + t), at(-depth, z)])
        tips.append((at(out + .0002, z + t * .70), n))
    car.put(look, *outward(*sweep(sections)), angle=40, mirror=True)
    if edge:
        inside = [tips[i] for i in range(len(tips)) if fade(i / last) > .55]
        car.put(edge, *strip(inside, thick * .42, .006, .0012), angle=50, mirror=True)


def splitter(car, z=.092, reach=.020, thick=.012, depth=.13, look="gloss", edge="metal", front=True, sample=None, ends=.12):
    low = min(car.skin.edge_z[-20:]) if front else min(car.skin.edge_z[:20])
    plan = car.plan(sample or low + .045, front, 28)
    rows = []
    for p, n in plan:
        x, top = car.skin.hem(p.y)
        rows.append((Vector((p.x, p.y, 0)) - n * .012, n, top))
    fade = lambda f: min(1, max(0, (1 - f) / ends)) ** .6
    _apron(car, rows, z, reach, thick, depth, look, edge, fade)


def skirt(car, z=.092, reach=.014, thick=.012, depth=.09, look="gloss", edge=None, kick=0.0, ends=.10):
    a, b = car.arches[0], car.arches[-1]
    h = car.skin.hem((a.hub[0] + b.hub[0]) / 2)[1] + .012
    front = next(a.hub[0] - .001 * i for i in range(2000) if a.gap(a.hub[0] - .001 * i, h) > .002)
    rear = next(b.hub[0] + .001 * i for i in range(2000) if b.gap(b.hub[0] + .001 * i, h) > .002)
    rows = []
    for i in range(25):
        f = i / 24
        f = f - math.sin(math.tau * f) / math.tau * .55
        y = front + (rear - front) * f
        x, top = car.skin.hem(y)
        hit = car.skin.on(SIDE, (y, top + .02))
        rows.append((Vector((hit[0].x - .004, y, 0)), Vector((1, 0, 0)), top))
    fade = lambda f: min(1, min(f, 1 - f) / ends) ** .6 + kick * max(0, f - .70) / .30
    _apron(car, rows, z, reach, thick, depth, look, edge, fade)


def diffuser(car, fins, top=.44, bottom=.13, reach=.012, inner=.20, thick=.0075, look="gloss", notch=.05, blade=None):
    for x in fins:
        zs = [top - (top - bottom) * k for k in (0, .25, .5, .75, .92)]
        outer = []
        for k, z in zip((0, .25, .5, .75, .92), zs):
            hit = car.skin.on(REAR, (max(0, x), max(z, car.skin.hem(car.skin.edge_y[0])[1] + .012)))
            y = hit[0].y if hit else outer[-1][0]
            outer.append((y + notch * (1 - k) ** 1.5 - reach * k, z))
        y = outer[-1][0]
        line = outer + [(y + .020, bottom), (y + inner * .7, bottom + .012), (y + inner, bottom + .05), (y + inner, top)]
        w = thick / 2
        m = len(line)
        verts, faces = [], []
        for q, k in ((-w, .004), (-w * .5, 0), (w * .5, 0), (w, .004)):
            cy, cz = sum(p[0] for p in line) / m, sum(p[1] for p in line) / m
            for yy, zz in line:
                d = Vector((cy - yy, cz - zz)).normalized() * k
                verts.append(Vector((x + q, yy + d.x, zz + d.y)))
        faces = [[r * m + i, r * m + (i + 1) % m, (r + 1) * m + (i + 1) % m, (r + 1) * m + i] for r in range(3) for i in range(m)]
        faces += [list(range(m))[::-1], [3 * m + i for i in range(m)]]
        car.put(look, *outward(verts, faces), angle=28, mirror=x > 0)
    if blade:
        rows = []
        for i in range(17):
            u = i / 8 - 1
            hit = car.skin.on(REAR, (abs(blade * u), car.skin.hem(car.skin.edge_y[0])[1] + .014))
            y, z = hit[0].y - reach * .4 + .030 * abs(u) ** 5, bottom + .030 + .022 * abs(u) ** 5
            deep = .115 - .050 * abs(u) ** 4
            rows.append([Vector((blade * u, y + a, z + b)) for a, b in ((0, 0), (-.002, .007), (.006, .012), (deep, .009), (deep, 0), (.012, -.003))])
        car.put(look, *outward(*sweep(rows)), angle=40)


def exhaust(car, x, z, size=.052, shape="round", squash=1.0, stick=.010, tilt=0.0, look="metal", count=1, gap=.02, wall=.15, sink=.16):
    for i in range(count):
        cx = x + (i - (count - 1) / 2) * (2 * size + gap)
        hit = car.skin.on(REAR, (cx, z))
        y = hit[0].y - stick
        def ring(k, d):
            return [Vector((cx + px, y + d, z + pz)) for px, pz in ring_points(shape, 2 * size * k, 2 * size * squash * k, 40, tilt)]
        flip = lambda v, f: ([Vector((-p.x, p.y, p.z)) for p in v], [k[::-1] for k in f])
        t = wall
        v, f = sweep([ring(.93, sink), ring(.98, .030), ring(1.0, .010), ring(1.0, .003), ring(.985, 0), ring(1 - t * .75, 0), ring(1 - t, .004), ring(.98 - t, .055)], caps=False)
        v, f = _face(v, f, Vector((0, -1, 0)), 4 * 40)
        car.put(look, v, f, angle=40, mirror=True)
        v, f = sweep([ring(.985 - t, .040), ring(.94 - t, sink * .9)], caps=False)
        f = f + [[40 + k for k in range(40)]]
        v, f = _face(v, f, Vector((0, -1, 0)), len(f) - 1)
        car.put("bore_r", v, f, 60)
        car.put("bore_l", *flip(v, f), 60)


def _face(verts, faces, direction, index):
    f = faces[index]
    n = sum((verts[a].cross(verts[b]) for a, b in zip(f, f[1:] + f[:1])), Vector())
    return (verts, faces) if n.dot(direction) > 0 else (verts, [k[::-1] for k in faces])


def plate(car, z, size=(.46, .105), sink=.012, frame=REAR, x=0.0, text="YUNXIN", back="dark"):
    p, n = car.on(frame, (x, z))
    n = Vector((0, n.y, n.z)).normalized()
    base = facing(p - n * sink, n)
    w, h = size
    v, f = block((w, h, .006), bevel=.0025)
    car.put(back, [base @ q for q in v], f, 30)
    corners = [(w / 2 - .004, h / 2 - .004), (-w / 2 + .004, h / 2 - .004), (-w / 2 + .004, -h / 2 + .004), (w / 2 - .004, -h / 2 + .004)]
    car.put("metal", *tube([base @ Vector((a, b, .003)) for a, b in corners], .0020, 6, closed=True), angle=60)
    car.put("metal", *letters(text, h * .62, .0012, base @ Matrix.Translation((0, 0, .0042)), 1.15), angle=30)


def badge(car, frame, q, size=.030, style="slash", lift=.0012, look="metal"):
    p, n = car.on(frame, q)
    n = Vector((0, n.y, n.z)).normalized()
    m = facing(p + n * lift, n)
    if style == "letters":
        car.put(look, *letters("YUNXIN", size, .0014, m, 1.5), angle=30)
        return
    shapes = {"slash": [[(-.50, -.5), (-.24, -.5), (.12, .5), (-.14, .5)], [(-.02, -.5), (.24, -.5), (.60, .5), (.34, .5)]],
              "wing": [[(.05, -.50), (.28, -.50), (.92, .50), (.64, .50), (.16, -.26), (.05, -.40)], [(-.05, -.40), (-.16, -.26), (-.64, .50), (-.92, .50), (-.28, -.50), (-.05, -.50)]],
              "bar": [[(-1.0, -.14), (1.0, -.14), (.92, .14), (-.92, .14)]],
              "prow": [[(0, -.55), (.62, .12), (.62, .45), (0, -.18), (-.62, .45), (-.62, .12)]]}[style]
    for poly in shapes:
        pts = [Vector((x * size, y * size, 0)) for x, y in poly]
        c = sum(pts, Vector()) / len(pts)
        k = len(pts)
        v = [m @ (a + Vector((0, 0, d))) for d in (-.002, .0018) for a in pts] + [m @ (a + (c - a).normalized() * .0014 + Vector((0, 0, .0034))) for a in pts]
        f = [[r * k + i, r * k + (i + 1) % k, (r + 1) * k + (i + 1) % k, (r + 1) * k + i] for r in range(2) for i in range(k)] + [[2 * k + i for i in range(k)]]
        v, f = _face([Vector(a) for a in v], f, n, len(f) - 1)
        car.put(look, v, f, angle=20)


def mirror(car, y, z, out=.175, lift=.065, size=(.200, .125, .118), style="aero", back=.030, look="paint", under="gloss", glass="metal"):
    root, n = car.on(SIDE, (y, z))
    car.mirrors = y
    w, d, h = size
    c = root + Vector((out, -.010, lift))
    shape = {"aero": [(-.50, -.36, .10), (-.44, .30, .12), (.26, .50, .22), (.50, .16, .10), (.34, -.40, .12)],
             "block": [(-.50, -.50, .12), (-.50, .50, .12), (.50, .46, .16), (.50, -.46, .16)],
             "blade": [(-.50, -.30, .10), (-.40, .34, .14), (.50, .22, .12), (.46, -.12, .08)]}[style]
    ends = {"aero": [(0, .16, .84), (.03, .32, .88), (.09, .50, .92), (.20, .70, .955), (.36, .87, .985), (.58, .985, 1.0), (.82, 1.0, 1.0), (1.0, .975, .985)],
            "block": [(0, .74, .84), (.04, .86, .92), (.12, .95, .97), (.34, 1.0, 1.0), (.66, 1.0, 1.0), (.90, .99, .99), (1.0, .97, .97)],
            "blade": [(0, .14, .80), (.05, .40, .88), (.18, .72, .95), (.42, .96, 1.0), (.70, 1.0, 1.0), (1.0, .82, .96)]}[style]
    count = 32
    ring0 = trim.rounded(shape, .1, 6)
    run = [0.0]
    for a, b in zip(ring0, ring0[1:] + ring0[:1]):
        run.append(run[-1] + math.dist(a, b))
    loop = []
    for i in range(count):
        goal = run[-1] * i / count
        k = max(j for j in range(len(ring0)) if run[j] <= goal)
        a, b = ring0[k], ring0[(k + 1) % len(ring0)]
        f = (goal - run[k]) / max(1e-9, run[k + 1] - run[k])
        loop.append((a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f))
    if trim.area(loop) < 0:
        loop.reverse()
    first = min(range(count), key=lambda i: math.dist(loop[i], (.60, -.12)))
    loop = loop[first:] + loop[:first]
    low_end = min(range(count), key=lambda i: math.dist(loop[i], (-.60, -.14)))
    sections = []
    for t, kz, kx in ends:
        ring = []
        for x, zz in loop:
            o = x + .5
            ring.append(c + Vector((x * w * kx, d * (.5 - t) - back * o ** 1.7 * (.7 + .3 * t), (zz + .10) * h * kz - .10 * h)))
        sections.append(ring)
    lower = range(low_end, count)
    skin, belly = [], []
    for j in range(len(sections) - 1):
        for i in range(count):
            l = (i + 1) % count
            (belly if i in lower else skin).append([j * count + i, j * count + l, (j + 1) * count + l, (j + 1) * count + i])
    verts = [p for s in sections for p in s]
    skin.append(list(range(count))[::-1])
    volume = outward(verts, skin + belly + [[(len(sections) - 1) * count + i for i in range(count)]])[1]
    flip = volume[0] != (skin + belly)[0]
    turn = lambda fs: [f[::-1] for f in fs] if flip else fs
    for name, fs in ((look, skin), (under, belly)):
        used = sorted({i for f in fs for i in f})
        slot = {i: k for k, i in enumerate(used)}
        car.put(name, [verts[i] for i in used], [[slot[i] for i in f] for f in turn(fs)], angle=50, mirror=True)
    rim = sections[-1]
    middle = sum(rim, Vector()) / count
    step = lambda k, dy: [middle + (p - middle) * k + Vector((0, dy, 0)) for p in rim]
    v, f = sweep([rim, step(.95, -.0012), step(.90, .004)], caps=False)
    v, f = _face(v, f, Vector((0, -1, 0)), 0)
    car.put(under, v, f, angle=45, mirror=True)
    face = step(.90, .0038)
    v, f = _face(face, [list(range(count))], Vector((0, -1, 0)), 0)
    car.put(glass, v, f, mirror=True)
    foot = [root - n * .022, root + n * .002, root + Vector((out * .20, .004, lift * .22)), root + Vector((out * .40, .002, lift * .46)), c + Vector((-w * .26, .004, -h * .20))]
    arms = [0] if style != "block" else [-h * .22, h * .16]
    for a in arms:
        pts = foot if style != "block" else [root - n * .022 + UP * a, root + n * .004 + UP * a, Vector((c.x - w * .35, c.y, root.z + lift + a))]
        rows = []
        for i, p in enumerate(pts):
            f = i / (len(pts) - 1)
            l, t = (.036 - .012 * f, .0075 - .0015 * f) if style != "block" else (.018, .012)
            ahead = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            side = ahead.cross(Vector((0, 1, 0))).normalized()
            rows.append([p + Vector((0, l * math.cos(q), 0)) + side * (t * math.sin(q)) for q in (math.tau * k / 12 for k in range(12))])
        car.put(under, *outward(*sweep(rows)), angle=60, mirror=True)
    pad = Matrix.Translation(root - n * .001) @ facing(Vector(), n)
    v, f = [], []
    for k, up in ((1.0, 0), (1.0, .0022), (.90, .0040)):
        v += [pad @ Vector((a * k, b * k, up)) for a, b in ring_points("rect", .100, .024, 20)]
    f = [[r * 20 + i, r * 20 + (i + 1) % 20, (r + 1) * 20 + (i + 1) % 20, (r + 1) * 20 + i] for r in range(2) for i in range(20)] + [[40 + i for i in range(20)]]
    v, f = _face([Vector(p) for p in v], f, n, len(f) - 1)
    car.put(under, v, f, angle=40, mirror=True)


def wipers(car, name="screen", spans=((-.56, -.04), (.02, .54)), gap=.040, look="dark"):
    region = car.region(name)
    poly = region.polys[0]

    def base(x):
        hits = []
        for (x0, y0), (x1, y1) in zip(poly, poly[1:] + poly[:1]):
            if (x0 > x) != (x1 > x):
                hits.append(y0 + (y1 - y0) * (x - x0) / (x1 - x0))
        return max(hits) if flat else min(hits)

    flat = region.frame.v == 1
    away = -1 if flat else 1
    for x0, x1 in spans:
        lay = lambda x, back, lift: car.on(region.frame, (x, base(x) + away * back), lift)[0]
        chain = [lay(x0 + (x1 - x0) * i / 12, gap + .010 * math.sin(math.pi * i / 12), .0050) for i in range(13)]
        car.put(look, *tube(chain, lambda f: .0030 + .0022 * math.sin(math.pi * min(1, max(0, f))) ** .5, 6, squash=1.5), angle=50)
        px = x1 - (x1 - x0) * .10
        pts = [lay(px, -.014, .004), lay(px - (x1 - x0) * .05, gap * .40, .010), lay(px - (x1 - x0) * .13, gap * .94, .0095), lay(px - (x1 - x0) * .22, gap + .007, .0085)]
        car.put(look, *tube(pts, lambda f: .0080 - .0040 * f, 6, squash=.65), angle=50)


def handle(car, y, z, length=.19, height=.022, stand=.018, slope=0.0, look="paint", frame=SIDE):
    chain = car.path(frame, [(y - length * i / 8, z + slope * i / 8) for i in range(9)])
    pts = []
    for i, (p, n) in enumerate(chain):
        k = min(1, min(i, 8 - i) / 1.3 + .02)
        pts.append((p + n * (stand * k - .004), n))
    car.put(look, *strip(pts, height, .012, .003), angle=50, mirror=True)


def wing(car, y, z, half, chord=.26, thick=.022, sweep_back=.05, droop=.0, posts=(.42,), plate=(.24, .15), look="gloss", post="gloss", swan=False, angle=6, foot=None):
    rows = []
    foil = [(0, 0), (.02, .30), (.10, .62), (.30, .95), (.55, .85), (.80, .50), (1.0, .10), (1.0, -.02), (.80, .02), (.50, -.05), (.20, -.22), (.04, -.22)]
    a = math.radians(angle)
    for i in range(21):
        u = i / 10 - 1
        x = half * u
        dy, dz = -sweep_back * abs(u) ** 2.2, -droop * abs(u) ** 2.5
        rows.append([Vector((x, y + dy - (c * chord) * math.cos(a) - t * thick * math.sin(a), z + dz + c * chord * math.sin(a) + t * thick * math.cos(a))) for c, t in foil])
    car.put(look, *outward(*sweep(rows)), angle=40)
    if plate:
        long, tall = plate
        y0 = y - sweep_back + .015
        shape = [(0, .012), (-.02, .030), (-long * .5, .040), (-long, .055), (-long, -tall * .35), (-long * .82, -tall), (-long * .30, -tall * .85), (-.012, -tall * .22)]
        shape = trim.rounded([(p, q) for p, q in shape], .012, 3)
        v = [Vector((half + dx, y0 + p, z - droop + q)) for dx in (-.003, .005) for p, q in shape]
        m = len(shape)
        f = [list(range(m)), [m + i for i in range(m)][::-1]] + [[(i + 1) % m, i, m + i, m + (i + 1) % m] for i in range(m)]
        car.put(look, *outward(v, f), angle=25, mirror=True)
    for x in posts:
        yb = foot if foot is not None else y - chord * .35
        base = car.on(TOP, (x, yb), -.012)[0]
        if swan:
            pts = [base, Vector((x, yb + .015, base.z + (z - base.z) * .55)), Vector((x, y + .026, z + .022)), Vector((x, y - chord * .14, z + .038)), Vector((x, y - chord * .32, z + thick * .7))]
        else:
            pts = [base, Vector((x, yb - .010, base.z + (z - base.z) * .5)), Vector((x, y - chord * .42, z - thick * .1))]
        pts = [Vector(p) for p in trim.smooth([tuple(p) for p in pts], 5)]
        rows = []
        for i, p in enumerate(pts):
            k = .034 - .012 * i / (len(pts) - 1)
            ahead = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            across = Vector((0, -ahead.z, ahead.y))
            rows.append([p + across * (k * c) + Vector((s, 0, 0)) for c, s in ((-1, 0), (-.7, .0045), (.7, .0045), (1, 0), (.7, -.0045), (-.7, -.0045))])
        car.put(post, *outward(*sweep(rows)), angle=40, mirror=True)


def lip(car, points, height=.030, chord=.060, look="gloss", frame=TOP, lean=.35):
    chain = car.path(frame, trim.smooth(points, 5))
    rows = []
    last = len(chain) - 1
    for i, (p, n) in enumerate(chain):
        k = min(1, (last - i) / (last * .25) + .10)
        t = Vector((0, 1, 0))
        rows.append([p + t * chord - n * .004, p + t * chord * .5 + UP * height * .30 * k, p - t * .004 + UP * height * k, p - t * (.010 + lean * height * k) + UP * height * k * .92,
                     p - t * .006 + UP * height * k * .35, p - t * .004 - n * .006])
    car.put(look, *outward(*sweep(rows)), angle=35, mirror=True)


def stop(car, frame, points, width=.010, lift=.0008, depth=.006):
    half = [p for p in points if p[0] >= 0]
    chain = car.path(frame, half, lift)
    car.put("stop", *strip(chain, width, depth, .001), angle=50, mirror=True)


def scoop(car, y, width=.34, length=.55, height=.060, look="paint", mouth="dark", frame=TOP, x=0.0, back=False):
    s = -1 if back else 1
    rows, inner = [], []
    for j in range(9):
        f = j / 8
        yy = y - s * length * f
        k = (1 - f ** 1.6) * (.86 + .14 * min(1, f * 6))
        row = []
        for i in range(15):
            u = i / 7 - 1
            w = width / 2 * (1 - .30 * f)
            p, n = car.on(frame, (x + u * w, yy))
            row.append(p + n * (height * k * (1 - abs(u) ** 3.2) - .003))
        rows.append(row)
    v = [p for r in rows for p in r]
    f = [[a * 15 + i, a * 15 + i + 1, a * 15 + 16 + i, a * 15 + 15 + i] for a in range(8) for i in range(14)]
    v, f = _face(v, f, UP, 7)
    car.put(look, v, f, angle=50, mirror=x > 0)
    lip_row = rows[0]
    floor = [car.on(frame, (x + (i / 7 - 1) * width / 2, y), .001)[0] for i in range(15)]
    deep = [q + Vector((0, -s * .05, 0)) for q in lip_row]
    v = lip_row + [q - UP * .005 + Vector((0, -s * .004, 0)) for q in lip_row]
    f = [[i, i + 1, 16 + i, 15 + i] for i in range(14)]
    v, f = _face(v, f, Vector((0, s, 0)), 7)
    car.put(look, v, f, mirror=x > 0)
    v = [q + Vector((0, -s * .012, 0)) for q in lip_row] + [q + Vector((0, -s * .012, 0)) for q in floor]
    v, f = _face(v, [[i, i + 1, 16 + i, 15 + i] for i in range(14)], Vector((0, s, 0)), 7)
    car.put(mouth, v, f, mirror=x > 0)


def fin_antenna(car, y, look="gloss", size=(.13, .045, .016)):
    l, h, w = size
    base = car.on(TOP, (0, y))[0]
    rows = []
    for j in range(6):
        f = j / 5
        k = 1 - f ** 2
        z = base.z - .004 + h * f
        rows.append([Vector((w * (1 - .6 * f) * c, base.y - l * .5 * s * (1 - .62 * f) - l * .30 * f, z)) for c, s in ((math.cos(a), math.sin(a)) for a in (math.tau * i / 12 for i in range(12)))])
    car.put(look, *outward(*sweep(rows)), angle=50)


def rack(car, x, front, rear, bars=4, lift=.055, look="dark", tubes=.014, basket=True):
    rail = [car.on(TOP, (x, front + (rear - front) * i / 10))[0] for i in range(11)]
    top = max(p.z for p in rail) + lift
    line = [Vector((x, p.y, top)) for p in rail]
    car.put(look, *tube(line, tubes, 8), angle=60, mirror=True)
    for f in (.06, .5, .94):
        y = front + (rear - front) * f
        p = car.on(TOP, (x, y), -.006)[0]
        car.put(look, *tube([p, Vector((x, y, top))], tubes * 1.1, 8, squash=1.0), angle=60, mirror=True)
    for i in range(bars):
        y = front + (rear - front) * (i + .5) / bars
        v, f = block((2 * x, .045, .018), (0, y, top), bevel=.006)
        car.put(look, v, f, 40)
    if basket:
        for y in (front, rear):
            pts = [Vector((-x, y, top)), Vector((-x * .5, y, top)), Vector((x * .5, y, top)), Vector((x, y, top))]
            car.put(look, *tube(pts, tubes, 8), angle=60)


def pod(car, centre, r=.070, deep=.060, aim=(0, 1, 0), look="dark", lit=True, bracket=None):
    m = facing(Vector(centre), Vector(aim)) @ Matrix.Rotation(-math.pi / 2, 4, "Y")
    car.put(look, *outward_lathe([(-deep, 0), (-deep, r * .55), (-deep * .5, r * .92), (-.006, r), (.004, r), (.006, r * .95), (.002, r * .88), (-.012, r * .84)], 30, m), angle=40, mirror=True)
    car.put("metal", *outward_lathe([(-.012, r * .84), (-.026, r * .50), (-.028, r * .30)], 30, m), angle=60, mirror=True)
    car.put("lamp" if lit else "optics", *outward_lathe([(-.028, r * .34), (-.018, r * .30), (-.012, 0)], 24, m), angle=60, mirror=True)
    car.put("cover", *outward_lathe([(-.004, r * .88), (.003, r * .60), (.005, 0)], 24, m), angle=60, mirror=True)
    if bracket:
        car.put(look, *tube([Vector(centre) - Vector(aim).normalized() * deep * .5, Vector(bracket)], .012, 8), angle=60, mirror=True)


def skid(car, y0, z0, y1, z1, half, look="metal", thick=.010, holes=4, front=True):
    s = 1 if front else -1
    rows = []
    for j in range(5):
        f = j / 4
        y, z, w = y0 + (y1 - y0) * f, z0 + (z1 - z0) * f, half * (1 - .12 * f)
        rows.append([Vector((x * w, y, z + (.016 if abs(x) > .94 else 0))) for x in (-1, -.93, -.4, 0, .4, .93, 1)])
    v = [p for r in rows for p in r]
    f = [[j * 7 + i, j * 7 + i + 1, j * 7 + 8 + i, j * 7 + 7 + i] for j in range(4) for i in range(6)]
    v, f = _face(v, f, Vector((0, s, -.4)), 2)
    car.put(look, v, f, 30)
    car.put(look, [p + Vector((0, -s * .004, thick)) for p in v], [k[::-1] for k in f], 30)
    n = Vector((0, -(z1 - z0), y1 - y0)).normalized()
    n = n if n.dot(Vector((0, s, -.4))) > 0 else -n
    for i in range(holes):
        x = half * .72 * (i / max(1, holes - 1) * 2 - 1)
        c = Vector((x, y0 + (y1 - y0) * .45, z0 + (z1 - z0) * .45)) + n * .001
        m = facing(c, n)
        ring = [m @ Vector((a, b, 0)) for a, b in ring_points("rect", half * .20, .030, 20)]
        car.put("dark", *_face(ring, [list(range(20))], n, 0))


def bumper(car, low, high, out=.05, front=True, look="clad", wrap=1.0, tuck=.10, soft=.018, sample=None):
    plan = car.plan(sample or (low + high) / 2, front, 26)
    plan = plan[:max(6, round(len(plan) * wrap))]
    h = high - low
    rows = []
    for i, (p, n) in enumerate(plan):
        k = min(1, (len(plan) - 1 - i) / 3 + .25)
        o, d = Vector((p.x, p.y, 0)), out * k
        shape = [(d - soft * .3, low + soft * .3), (d, low + soft), (d, high - soft), (d - soft * .35, high - soft * .3), (d - soft, high), (-.02, high - h * .04), (-tuck, high - h * .1), (-tuck, low + .01), (d - soft, low)]
        rows.append([o + n * a + UP * b for a, b in shape])
    car.put(look, *outward(*sweep(rows)), angle=40, mirror=True)


def spare(car, style, centre, radius=.36, half=.12, look=None):
    spun = wheels.Hub({**style, "dish": style.get("dish", .05)}, radius, half, 1, True)
    wheels.TYRES[style.get("tyre", "road")](spun)
    design = style["design"]
    (wheels.DESIGNS[design] if isinstance(design, str) else design)(spun, **({"count": style["count"]} if "count" in style else {}))
    m = Matrix.Translation(centre) @ Matrix.Rotation(-math.pi / 2, 4, "Z")
    spun.ring("detail", [(-half * .80, 0), (-half * .80, spun.rim + .010)], 32)
    looks = {**wheels.LOOK, **style.get("looks", {}), "tyre": "dark", "detail": "dark", "spokes": "gloss", "machined": "metal"}
    for name, shell in spun.parts.items():
        car.add(looks[name], [m @ Vector(p) for p in shell.v], [m.to_3x3() @ Vector(p) for p in shell.n], shell.f)


def step(car, front, rear, z, out=.05, look="dark", width=.10, height=.030):
    rows = []
    for i in range(9):
        f = i / 8
        y = front + (rear - front) * f
        x = car.skin.hem(y)[0] + out - .05 * abs(2 * f - 1) ** 6
        rows.append([Vector((x + a, y, z + b)) for a, b in ((0, 0), (0, height * .6), (-.012, height), (-width, height), (-width, 0), (-.012, -height * .2))])
    car.put(look, *outward(*sweep(rows)), angle=35, mirror=True)
    for f in (.15, .85):
        y = front + (rear - front) * f
        x, top = car.skin.hem(y)
        car.put(look, *tube([Vector((x + out - .05, y, z + .01)), Vector((x - .06, y, top + .02))], .016, 8), angle=60, mirror=True)


def tubes(car, paths, radius=.020, look="dark", sides=10, mirror=True):
    for path in paths:
        pts = [Vector(p) for p in trim.smooth([tuple(p) for p in path], 5)] if len(path) > 2 else [Vector(p) for p in path]
        car.put(look, *tube(pts, radius, sides), angle=60, mirror=mirror)


def seat(car, x, y, z, look="dark", insert=None, scale=1.0, recline=18):
    def pad(size, centre, tilt, front, sides, bulge, name, narrow=.14, lift=0.0):
        w, l, t = (q * scale for q in size)
        nx, ny = 10, 7
        rot = Matrix.Rotation(math.radians(tilt), 3, "X")
        verts, faces = [], []
        for face in (1, -1):
            for j in range(ny + 1):
                for i in range(nx + 1):
                    u, v = i / nx * 2 - 1, j / ny * 2 - 1
                    edge = max(abs(u), abs(v)) >= 1
                    zz = face * t / 2 * (.35 if edge else 1)
                    if face == front:
                        zz += front * scale * (sides * min(1, max(0, abs(u) - .52) / .30) * (1 - max(0, abs(u) - .82) * 2.2) - bulge * (1 - u * u) * (1 - v ** 4) + lift)
                    p = Vector((u * w / 2 * (1 - narrow * max(0, v)) * (1 - .10 * v ** 6 * abs(u)), v * l / 2 * (1 - .06 * u ** 6), zz))
                    verts.append(rot @ p + Vector(centre) * scale + Vector((x, y, z)))
        m = (nx + 1) * (ny + 1)
        for j in range(ny):
            for i in range(nx):
                a = j * (nx + 1) + i
                faces += [[a, a + 1, a + nx + 2, a + nx + 1], [m + a, m + a + nx + 1, m + a + nx + 2, m + a + 1]]
        loop = [i for i in range(nx + 1)] + [j * (nx + 1) + nx for j in range(1, ny + 1)]
        loop += [ny * (nx + 1) + i for i in range(nx - 1, -1, -1)] + [j * (nx + 1) for j in range(ny - 1, 0, -1)]
        faces += [[b, a, m + a, m + b] for a, b in zip(loop, loop[1:] + loop[:1])]
        car.put(name, *outward(verts, faces), angle=60, mirror=x > 0)
    r = math.radians(recline)
    up, ahead = Vector((0, -math.sin(r), math.cos(r))), Vector((0, math.cos(r), math.sin(r)))
    base = Vector((0, -.19, .06))
    pad((.50, .50, .13), (0, .06, .05), 7, 1, .055, .010, look)
    pad((.52, .66, .11), base + up * .33, 90 + recline, -1, .060, .012, look)
    if insert:
        pad((.24, .40, .03), (0, .07, .115), 7, 1, 0, .006, insert, 0)
        pad((.25, .46, .03), base + up * .33 + ahead * .050, 90 + recline, -1, 0, .006, insert, .1)
    pad((.27, .17, .085), base + up * .755 + ahead * .012, 90 + recline, -1, .010, 0, look, .2)


def cabin(car, seats=(.36, -.33), rows=1, second=-.95, wheel_x=-.36, dash=None, look="dark", insert=None, floor=None, console=True, drop=.0):
    body = car.body
    front, rear = body["cabin"]
    edge = sorted(body["top"][5])
    pick = lambda y, i: trim.lerp1([k[0] for k in edge], [k[i] for k in edge], y)
    belt = [k for k in edge if rear <= k[0] <= front]
    top = sum(k[2] for k in belt) / len(belt) - .02 - drop
    half = sum(k[1] for k in belt) / len(belt) - .035
    z0 = floor or car.skin.hem(0)[1] + .055
    y0, y1 = body["cowl"][0] + .012, rear - .03
    dash = dash if dash is not None else front - .30
    back = max(second - .36 if rows > 1 else seats[1] - .62, rear + .12)
    s = lambda v, f, angle=35, mirror=False, name=look: car.put(name, v, f, angle, mirror)
    wide = lambda y: min(half, pick(y, 1) - .045, body.get("well", .47) - .02 if any(a.gap(y, a.hub[1]) < .035 for a in car.arches) else 9)
    sill = lambda y: (pick(y, 1) + .012, pick(y, 2) - .010) if y <= front + .02 else (wide(y) + .002, top)
    ys = [y0 + (back - y0) * i / 8 for i in range(9)]
    v = [p for y in ys for p in ((wide(y) - .03, y, z0), (wide(y), y, car.under(wide(y), y, top - .015, .030)), (sill(y)[0], y, car.under(sill(y)[0], y, sill(y)[1], .014 if y <= front + .02 else .030)))]
    s(v, [[3 * i + k, 3 * i + 3 + k, 3 * i + 4 + k, 3 * i + 1 + k] for i in range(8) for k in (0, 1)], mirror=True)
    v = [p for y in ys for p in ((0, y, z0), (wide(y) - .03, y, z0))]
    s(v, [[2 * i + 2, 2 * i + 3, 2 * i + 1, 2 * i] for i in range(8)], mirror=True)
    w = wide(back)
    s([(-w, back, z0), (w, back, z0), (w, back, top - .01), (-w, back, top - .01)], [[3, 2, 1, 0]])
    w = wide(y0)
    xs = [w * (i / 6 - 1) for i in range(13)]
    v = [q for x in xs for q in ((x, y0, z0), (x, y0, car.under(x, y0, top + .02, .045)))]
    s(v, [[2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1] for i in range(12)], 50)
    ys = [back + (y1 - back) * i / 5 for i in range(6)]
    v = [p for y in ys for p in ((0, y, sill(y)[1] - .020), (wide(y) * .9, y, sill(y)[1] - .020), (sill(y)[0], y, sill(y)[1]))]
    s(v, [[3 * i + k, 3 * i + 3 + k, 3 * i + 4 + k, 3 * i + 1 + k] for i in range(5) for k in (0, 1)], 50, mirror=True)
    w = sill(back)[0]
    s([(0, back, top - .012), (wide(back), back, top - .012), (w, back, sill(back)[1]), (wide(back) * .9, back, sill(back)[1] - .020), (0, back, sill(back)[1] - .020)], [[4, 3, 2, 1, 0]], mirror=True)
    rows_ = []
    for i in range(17):
        u = i / 8 - 1
        hood = .035 * math.exp(-((u * half - wheel_x) / .15) ** 2)
        xx = u * (half - .004)
        ahead = y0 - dash - .002
        shape = ((ahead, -.050, 0), (.16 + (ahead - .16) * .72, -.040, 0), (.16 + (ahead - .16) * .42, -.030, 0), (.16, -.018, .4), (.05, -.012, 1), (0, -.035, .8),
                 (.02, -.085, 0), (.01, -.10, 0), (.03, -.20, 0), (.10, -.30, 0), (ahead, -.34, 0))
        line = []
        for a, b, c in shape:
            x = u * min(half, wide(dash + a)) * .994
            line.append(Vector((x, dash + a, car.under(x, dash + a, top + b + hood * c, .030))))
        rows_.append(line)
    s(*outward(*sweep(rows_)), 50)
    v, f = block((.24, .010, .085), (0, dash - .012, top - .075), bevel=.004)
    s(v, f, 30, name="gloss")
    if console:
        v, f = block((.20, dash - seats[1] + .30, .30), (0, (dash + seats[1] - .30) / 2, z0 + .15), bevel=.03, segments=2)
        s(v, f, 50)
    m = Matrix.Translation((wheel_x, dash - .13, top - .075)) @ Euler((math.radians(-68), 0, 0)).to_matrix().to_4x4()
    s(*tube([m @ Vector((.172 * math.cos(a), .165 * math.sin(a) * (.92 if math.sin(a) < -.75 else 1), 0)) for a in (math.tau * i / 28 for i in range(28))], .0145, 7, closed=True), 60)
    for a in (0, math.pi, -math.pi / 2):
        s(*tube([m @ Vector((.03 * math.cos(a), .03 * math.sin(a), -.012)), m @ Vector((.162 * math.cos(a), .152 * math.sin(a), 0))], .013, 6), 60)
    v, f = block((.12, .10, .05), (0, 0, -.018), bevel=.018, segments=2)
    s([m @ p for p in v], f, 60)
    seat(car, seats[0], seats[1], z0 + .06, look, insert)
    if rows > 1:
        seat(car, seats[0], second, z0 + .09, look, insert, .94)
    roof = car.on(TOP, (0, body["roof"]["spine"][0][0] - .16))[0]
    v, f = block((.20, .020, .052), (0, roof.y + .02, roof.z - .085), bevel=.009, segments=2)
    s(v, f, 50)


def flush_handle(name, y, z, length=.185, height=.026, slope=.010, width=.0042):
    ring = trim.rounded([(y, z + height / 2), (y, z - height / 2), (y - length, z - height / 2 + slope), (y - length, z + height / 2 + slope)], height * .42, 5)
    return trim.seam(name, SIDE, ring, width, True)
