import math
from types import SimpleNamespace

import bmesh
import bpy
import numpy as np
from mathutils import Vector

import parts
import surface
import wheels
from designs import lean_mesh
from mesh import block, from_bmesh, shade

UP = Vector((0, 0, 1))

surface.math = SimpleNamespace(**{**{k: v for k, v in vars(math).items() if not k.startswith("__")}, "radians": np.radians, "cos": np.cos})
_mesh = surface.Skin.mesh


_flange = parts.trim.flange


def _hemmed(verts, normals, faces, profile, *rest, **more):
    def shallow(v):
        k = min(1, max(0, (normals[v].z + .80) / .45))
        return [(side, min(depth, .004) + max(0, depth - .004) * k, tilt) for side, depth, tilt in profile(v)]
    _flange(verts, normals, faces, shallow if callable(profile) else profile, *rest, **more)


parts.trim.flange = _hemmed


def _zoned(self, angle=.8, sag=.002):
    if callable(angle):
        middle = self.raw_co[self.grids[:, self.size // 2, self.size // 2]]
        angle = np.array([angle(*p) for p in middle])[:, None, None]
    return _mesh(self, angle, sag)


surface.Skin.mesh = _zoned
surface.Arch.outline.__defaults__ = (120,)


_ring = wheels.Hub.ring
wheels.Hub.ring = lambda self, name, profile, segments, *a, **k: _ring(self, name, profile, segments if name == "tyre" else round(segments * .8), *a, **k)


def tyre(w):
    h, r, rim = w.half, w.radius, w.rim
    s, g = r - rim, .0065
    tread = [q for u in (-.24, .24) for q in ((h * u - .0075, r), (h * u, r - g), (h * u + .0075, r))]
    w.ring("tyre", [(-h * .84, rim - .004), (-h, rim + s * .44), (-h * .84, r - .003)] + tread + [
        (h * .80, r - .0012), (h * .905, r - s * .12), (h * .97, r - s * .30), (h, r - s * .52), (h * 1.003, rim + s * .40),
        (h * .994, rim + s * .37), (h * .988, rim + s * .19), (h * .94, rim + .005), (h * .84, rim - .006)], 56, 50)
    v, f = [], []
    for i in range(44):
        a, b = math.tau * i / 44, len(v)
        for da, u, lift in ((0, .60, 0), (.030, .60, 0), (.044, .80, -.0010), (.050, .895, -.0080), (.037, .895, -.0080), (.022, .80, -.0010)):
            v.append((h * u, (r + lift) * math.cos(a + da), (r + lift) * math.sin(a + da)))
        f += [[b, b + 1, b + 2, b + 5], [b + 5, b + 2, b + 3, b + 4]]
    w.put("detail", v, f, 20)


wheels.TYRES["slim"] = tyre


def seat(car, x, y, z, look="dark", insert=None, scale=1.0, recline=18):
    from mathutils import Euler
    lean = Euler((math.radians(-recline), 0, 0)).to_matrix()
    base = Vector((x, y - .19 * scale, z + .06))
    for size, at, turn, bevel in (((.36, .46, .12), (0, .24, .04), 0, .035), ((.07, .44, .17), (.205, .24, .05), 0, .028), ((.07, .44, .17), (-.205, .24, .05), 0, .028),
                                  ((.36, .11, .60), (0, 0, .33), 1, .035), ((.075, .17, .46), (.205, .035, .32), 1, .030), ((.075, .17, .46), (-.205, .035, .32), 1, .030),
                                  ((.25, .075, .16), (0, .015, .745), 1, .030)):
        v, f = block([q * scale for q in size], bevel=bevel * scale)
        spot = Vector(at) * scale
        car.put(insert if insert and abs(at[0]) < .01 and at[2] < .7 else look, [base + ((lean @ (q + spot)) if turn else q + spot) for q in v], f, 60, mirror=x > 0)


parts.seat = seat


def flush(arch, x, fades=(.13, .13), ahead=0.0, behind=0.0):
    hy, hz = arch.hub

    def field(p, n):
        if abs(p.y - hy) > .95 or n.x < .05:
            return 0.0
        gap = max(0.0, arch.gap(p.y, p.z))
        k = min(1, max(0, (n.x - .05) / .5))
        t = (p.y - hy) / arch.radius
        aim = x - (ahead if t > 0 else behind) * min(1, abs(t)) ** 2
        fade = fades[1] + (fades[0] - fades[1]) * min(1, max(0, (t + 1) / 2))
        return Vector(((aim - p.x) * math.exp(-(gap / fade) ** 2) * k * k * (3 - 2 * k), 0, 0))
    return field


def wells(car):
    inner = car.body.get("well", .47)
    for a in car.arches:
        floor = car.skin.hem(a.hub[0])[1]
        low = next(q for q in (math.radians(k * .5) for k in range(-160, 60)) if a.at(q, .024)[1] > floor - .003)
        for first, last in ((low, .55), (math.pi - .55, math.pi - low)):
            rows = []
            for i in range(9):
                y, z = a.at(first + (last - first) * i / 8, .0265)
                hit = car.skin.on(parts.SIDE, (y, max(z, car.skin.hem(y)[1] + .008)))
                rows += [(inner, y, max(z, floor)), ((hit[0].x if hit else car.skin.hem(y)[0]) - .026, y, max(z, floor))]
            out = Vector((0, math.copysign(1, rows[8][1] - a.hub[0]), 0))
            car.put("dark", *parts._face([Vector(p) for p in rows], [[2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2] for i in range(8)], out, 4), 50, mirror=True)


def bulkhead(car, start, end, z, aim=1):
    xs = [-.72 + .12 * i for i in range(13)]
    rows = [[Vector((x, y, car.under(x, y, h, .004))) for x in xs] for y, h in ((start, z), (end, z), (end, 9))]
    verts = [p for r in rows for p in r]
    faces = [[13 * r + i, 13 * r + i + 1, 13 * r + 14 + i, 13 * r + 13 + i] for r in (0, 1) for i in range(12)]
    for part, way in ((faces[:12], Vector((0, 0, 1))), (faces[12:], Vector((0, aim, 0)))):
        car.put("dark", *parts._face(verts, part, way, 6))


def fine_letters(text, size, depth, matrix, spacing=1.0):
    curve = bpy.data.curves.new("t", "FONT")
    curve.body, curve.size, curve.extrude, curve.space_character = text, size, depth, spacing
    curve.align_x = curve.align_y = "CENTER"
    curve.resolution_u = 6
    ob = bpy.data.objects.new("t", curve)
    bpy.context.collection.objects.link(ob)
    dg = bpy.context.evaluated_depsgraph_get()
    dg.update()
    bm = bmesh.new()
    bm.from_mesh(bpy.data.meshes.new_from_object(ob.evaluated_get(dg), depsgraph=dg))
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
    bpy.data.objects.remove(ob)
    return from_bmesh(bm, matrix)


parts.letters = fine_letters


def line(car, lens, points, width, look, sink=.0065, depth=.010, crown=.0015):
    chain = car.path(lens.frame, points, -sink)
    while len(chain) > 2 and chain[1][0].x < 1e-6:
        chain.pop(0)
    car.put(look, *parts.strip(chain, width, depth, crown), angle=50, mirror=True)


def box_ring(w, h, r, count=4):
    r = min(r, w * .49, h * .49)
    out = []
    for cx, cy, a in ((w / 2 - r, h / 2 - r, 0), (r - w / 2, h / 2 - r, 90), (r - w / 2, r - h / 2, 180), (w / 2 - r, r - h / 2, 270)):
        out += [(cx + r * math.cos(math.radians(a + 90 * k / count)), cy + r * math.sin(math.radians(a + 90 * k / count))) for k in range(count + 1)]
    return out


def cell(car, frame, q, w, h, r=.007, sink=.010, deep=.026, lean=.0, turn=.55, look="lamp", bezel="metal", lit=(.70, .62)):
    p, n = car.on(frame, q)
    aim = Vector((n.x * turn, math.copysign(max(.35, abs(n.y)), n.y), n.z * .10)).normalized()
    x = aim.cross(UP).normalized()
    x = x if x.x > 0 else -x
    y = x.cross(aim).normalized()
    y = y if y.z > 0 else -y
    y = (y + x * lean).normalized()
    p = p - n * sink
    count = len(box_ring(1, 1, .1))

    def shell(name, levels, angle, cap=False):
        verts = [p + x * a + y * b + aim * d for ww, hh, rr, d in levels for a, b in box_ring(ww, hh, rr)]
        faces = [[k * count + i, k * count + (i + 1) % count, (k + 1) * count + (i + 1) % count, (k + 1) * count + i] for k in range(len(levels) - 1) for i in range(count)]
        cx = (len(levels) - 1) * count
        faces.append([cx + i for i in range(count)])
        verts, faces = parts._face(verts, faces, aim, len(faces) - 1)
        car.put(name, verts, faces if cap else faces[:-1], angle, mirror=True)

    shell(bezel, [(w + .002, h + .002, r + .001, -deep - .004), (w + .002, h + .002, r + .001, -.0008), (w, h, r, .0008), (w - .0034, h - .0034, r - .001, .0006), (w - .0044, h - .0044, r - .0015, -.002)], 28)
    shell("gloss", [(w - .0044, h - .0044, r - .0015, -.002), (w * .84, h * .80, r * .8, -deep), (w * .4, h * .4, r * .4, -deep - .001)], 28, True)
    a, b = w * lit[0], h * lit[1]
    shell(look, [(a, b, r * .8, -deep), (a, b, r * .8, -deep + .006), (a * .90, b * .84, r * .7, -deep + .0092), (a * .45, b * .40, r * .4, -deep + .0106)], 50, True)


class Track:
    def __init__(self, car, lens, v=.5, count=240):
        self.car, self.lens = car, lens
        self.u, self.s = [], []
        last = None
        for i in range(count + 1):
            u = i / count
            p = car.on(lens.frame, lens.at(u, v))[0]
            if p.x < 1e-6:
                last = p
                self.u, self.s = [u], [0.0]
                continue
            self.s.append(self.s[-1] + (p - last).length if last else 0.0)
            self.u.append(u)
            last = p
        self.length = self.s[-1]

    def spot(self, s, v):
        p, n = self.car.on(self.lens.frame, self.lens.at(float(np.interp(abs(s), self.s, self.u)), v))
        return (p, n) if s >= 0 else (Vector((-p.x, p.y, p.z)), Vector((-n.x, n.y, n.z)))

    def tile(self, look, low, high, v0, v1, sink=.012, thick=.008, bevel=.0018, nu=3, nv=1, mirror=True):
        grid = []
        for i in range(nu + 1):
            for j in range(nv + 1):
                f, g = i / nu, j / nv
                a = low[0] + (low[1] - low[0]) * f
                b = high[0] + (high[1] - high[0]) * f
                grid.append(self.spot(a + (b - a) * g, v0 + (v1 - v0) * g))
        row = nv + 1
        ring = [i * row for i in range(nu + 1)] + [nu * row + j for j in range(1, nv + 1)] + [i * row + nv for i in range(nu - 1, -1, -1)] + [j for j in range(nv - 1, 0, -1)]
        middle = sum((grid[k][0] for k in ring), Vector()) / len(ring)
        verts = [p - n * sink for p, n in grid]
        faces = [[i * row + j, (i + 1) * row + j, (i + 1) * row + j + 1, i * row + j + 1] for i in range(nu) for j in range(nv)]
        base, m = len(verts), len(ring)
        for k in ring:
            p, n = grid[k]
            out = p - middle
            out = (out - n * out.dot(n)).normalized()
            verts += [p - n * (sink + bevel) + out * bevel, p - n * (sink + thick) + out * bevel]
        for k in range(m):
            l = (k + 1) % m
            faces += [[ring[l], ring[k], base + 2 * k, base + 2 * l], [base + 2 * l, base + 2 * k, base + 2 * k + 1, base + 2 * l + 1]]
        a, b, c = (verts[i] for i in faces[0][:3])
        if (b - a).cross(c - a).dot(grid[0][1]) < 0:
            faces = [f[::-1] for f in faces]
        self.car.put(look, verts, faces, angle=30, mirror=mirror)

    def strip(self, look, s0, s1, v, width, sink=.0065, depth=.010, crown=.0012, steps=36):
        rail = v if callable(v) else lambda f: v
        chain = [self.spot(s0 + (s1 - s0) * i / steps, rail(i / steps)) for i in range(steps + 1)]
        self.car.put(look, *parts.strip([(p - n * sink, n) for p, n in chain], width, depth, crown), angle=50, mirror=True)


def raked(car, x, z, size, *rest, **more):
    ys = [car.skin.on(parts.REAR, (x + s * size, z))[0].y for s in (-1, 1)]
    slope, put = (ys[1] - ys[0]) / (2 * size), car.put
    car.put = lambda look, verts, *a, **k: put(look, [Vector((v[0], v[1] + slope * (abs(v[0]) - x), v[2])) for v in verts], *a, **k)
    parts.exhaust(car, x, z, *rest, **more)
    del car.put


def veil(car, names, look, sink=.0012):
    car.add(look, *car.panels.piece(set(names), -sink), mirror=True)


def vanes(car, frame, poly, xs, chord=.020, width=.006, sink=.03, look="dark", grow=.003, steps=2, up=(1, 0, 0), depth=None):
    z0, z1 = min(p[1] for p in poly) - .01, max(p[1] for p in poly) + .01
    for x in xs:
        for a, b in parts.trim.chop(poly, (x, z0), (x, z1)):
            if b[1] - a[1] < .012:
                continue
            pts = [(x, a[1] - grow + (b[1] - a[1] + 2 * grow) * i / steps) for i in range(steps + 1)]
            chain = car.path(frame, pts, -sink)
            if len(chain) > 1:
                car.put(look, *parts.blade(chain, chord, width, Vector(up)), angle=45, mirror=x > 1e-6)


def mirror(car, y, z, out=.125, lift=.072, size=(.195, .120, .112), rise=.10, look="paint", under="gloss", glass="metal", foot=(.074, .026), split=(-.20, .10), corners=((-.50, -.34, .14), (-.47, .20, .20), (.18, .50, .40), (.50, .22, .22), (.42, -.40, .18))):
    root, n = car.on(parts.SIDE, (y, z))
    car.mirrors = y
    w, d, h = size
    c = root + Vector((out + w * .5 - .030, -.012, lift))
    loop = parts.trim.rounded(list(corners), .1, 5)
    count = len(loop)
    ends = [(0, .26, .74), (.018, .47, .84), (.07, .68, .91), (.18, .85, .96), (.38, .965, .99), (.68, 1.0, 1.0), (1.0, .965, .965)]
    sections = []
    for t, kz, kx in ends:
        sections.append([c + Vector((a * w * kx, d * (.5 - t) - .046 * max(0.0, a + .5) ** 1.7 * (.6 + .4 * t), (b + .08) * h * kz - .08 * h + rise * h * a)) for a, b in loop])
    low = {i for i in range(count) if (loop[i][1] + loop[(i + 1) % count][1]) / 2 < split[0] + split[1] * (loop[i][0] + loop[(i + 1) % count][0])}
    skin, belly = [], []
    for j in range(len(sections) - 1):
        for i in range(count):
            l = (i + 1) % count
            (belly if i in low else skin).append([j * count + i, j * count + l, (j + 1) * count + l, (j + 1) * count + i])
    verts = [p for s in sections for p in s]
    skin.append(list(range(count))[::-1])
    whole = parts.outward(verts, skin + belly + [[(len(sections) - 1) * count + i for i in range(count)]])[1]
    v, nn, f = shade(verts, whole, 60)
    for name, part in ((look, range(len(skin))), (under, range(len(skin), len(skin) + len(belly)))):
        ids = sorted({i for k in part for i in f[k]})
        slot = {i: q for q, i in enumerate(ids)}
        car.add(name, [v[i] for i in ids], [nn[i] for i in ids], [[slot[i] for i in f[k]] for k in part], mirror=True)
    rim = sections[-1]
    middle = sum(rim, Vector()) / count
    step = lambda k, dy: [middle + (p - middle) * k + Vector((0, dy, 0)) for p in rim]
    v, f = parts.sweep([rim, step(.965, -.0016), step(.915, .003)], caps=False)
    v, f = parts._face(v, f, Vector((0, -1, 0)), 0)
    car.put(under, v, f, angle=45, mirror=True)
    v, f = parts._face(step(.92, .0028), [list(range(count))], Vector((0, -1, 0)), 0)
    car.put(glass, v, f, mirror=True)
    knee = c + Vector((-w * .34, .006, -h * .30))
    pts = [root - n * .020, root + n * .004, root + n * .016 + UP * .010, knee.lerp(root, .40) + UP * .004, knee, knee + Vector((w * .18, 0, h * .14))]
    pts = [Vector(p) for p in parts.trim.smooth([tuple(p) for p in pts], 2)]
    rows = []
    for i, p in enumerate(pts):
        f = i / (len(pts) - 1)
        long, thin = foot[0] / 2 * (1 - .30 * f), foot[1] / 2 * (1 - .42 * min(1, f * 1.6))
        ahead = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        side = ahead.cross(Vector((0, 1, 0))).normalized()
        rows.append([p + Vector((0, long * math.copysign(abs(math.cos(q)) ** .7, math.cos(q)), 0)) + side * (thin * math.copysign(abs(math.sin(q)) ** .8, math.sin(q))) for q in (math.tau * k / 14 for k in range(14))])
    car.put(under, *parts.outward(*parts.sweep(rows)), angle=60, mirror=True)
