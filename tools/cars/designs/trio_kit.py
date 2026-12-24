import math
import os
import shutil
import tempfile
from pathlib import Path
from types import SimpleNamespace

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

import mesh
import parts
import surface
import wheels
from designs import trio_mesh
from mesh import block, facing, from_bmesh, outward_lathe, shade
from trim import full, smooth

UP = Vector((0, 0, 1))

surface.math = SimpleNamespace(**{**{k: v for k, v in vars(math).items() if not k.startswith("__")}, "radians": np.radians, "cos": np.cos})
_mesh = surface.Skin.mesh


def _zoned(self, angle=.8, sag=.002):
    if callable(angle):
        middle = self.raw_co[self.grids[:, self.size // 2, self.size // 2]]
        angle = np.array([angle(*p) for p in middle])[:, None, None]
    return _mesh(self, angle, sag)


surface.Skin.mesh = _zoned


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


def flush(arch, x, fade=.13, ahead=0.0, behind=0.0, inner=.72):
    hy, hz = arch.hub
    ease = lambda v: v * v * (3 - 2 * v)

    def field(p, n):
        if abs(p.y - hy) > .95 or n.x < .05 or p.x < inner:
            return 0.0
        gap = max(0.0, arch.gap(p.y, p.z))
        k = ease(min(1, (n.x - .05) / .5)) * ease(min(1, (p.x - inner) / .12))
        t = (p.y - hy) / arch.radius
        aim = x - (ahead if t > 0 else behind) * min(1, abs(t)) ** 2
        return Vector(((aim - p.x) * math.exp(-(gap / fade) ** 2) * k, 0, 0))
    return field


def bulkhead(car, start, end, z, aim=1, half=.54, margin=.016):
    xs = [half * (i / 6 - 1) for i in range(13)]
    rows = [[Vector((x, y, car.under(x, y, h, margin))) for x in xs] for y, h in ((start, z), (end, z), (end, 9))]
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

    shell(bezel, [(w + .002, h + .002, r + .001, -.012), (w + .002, h + .002, r + .001, -.0008), (w, h, r, .0008), (w - .0034, h - .0034, r - .001, .0006), (w - .0044, h - .0044, r - .0015, -.002)], 28)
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


def flank(ys, xs, zs, low, rows):
    many = lambda v: v if isinstance(v, (list, tuple)) else [v] * len(ys)
    out = []
    for t, push in rows:
        out.append([(y, x + d, z + (b - z) * k) for y, x, z, b, k, d in zip(ys, xs, zs, many(low), many(t), many(push))])
    return out


def hoop(car, frame, poly, width, sink=.004, depth=.012, look="gloss", crown=.0012, mirror=True, angle=40):
    pts = car.path(frame, [tuple(p[:2]) for p in poly], -sink)
    if (pts[0][0] - pts[-1][0]).length < 5e-4:
        pts.pop()
    count = len(pts)
    sections = []
    for i, (p, n) in enumerate(pts):
        a, b = (p - pts[i - 1][0]).normalized(), (pts[(i + 1) % count][0] - p).normalized()
        t = (a + b).normalized()
        m = (n - t * n.dot(t)).normalized()
        s = t.cross(m)
        k = min(1.8, 1 / max(.3, a.dot(t)))
        w, c = width / 2 * k, min(width * .28, depth * .5)
        sections.append([p + s * w - m * depth, p + s * w - m * c, p + s * (w - c * k) + m * crown, p - s * (w - c * k) + m * crown, p - s * w - m * c, p - s * w - m * depth])
    car.put(look, *parts.outward(*parts.sweep(sections, closed_path=True)), angle=angle, mirror=mirror)


def pipe(car, x, z, r, stick=.02, wall=.0055, deep=.070, taper=.80, sleeve=.74, count=1, gap=.02, shape="round", squash=1.0, look="metal", tilt=0.0, body=.16, inside="satin"):
    for i in range(count):
        cx = x + (i - (count - 1) / 2) * (2 * r + gap)
        hit = car.skin.on(parts.REAR, (cx, z))
        y = hit[0].y - stick
        ring = lambda k, d: [Vector((cx + px, y + d, z + pz)) for px, pz in parts.ring_points(shape, 2 * r * k, 2 * r * squash * k, 44, tilt)]
        flip = lambda v, f: ([Vector((-p.x, p.y, p.z)) for p in v], [k[::-1] for k in f])
        k = 1 - wall * 1.4 / r
        v, f = parts.sweep([ring(.90, body), ring(.955, .046), ring(.955, .040)], caps=False)
        car.put(inside, *parts._face(v, f, Vector((0, 0, 1)), 11), angle=60, mirror=True)
        v, f = parts.sweep([ring(.955, .040), ring(.990, .038), ring(1.0, .032), ring(1.0, .012), ring(1.0, .004), ring(1 - wall * .25 / r, .0008), ring(1 - wall * .7 / r, 0), ring(1 - wall * 1.15 / r, .0012), ring(k, .005)], caps=False)
        v, f = parts._face(v, f, Vector((0, -1, 0)), 6 * 44)
        car.put(look, v, f, angle=60, mirror=True)
        v, f = parts.sweep([ring(k, .005), ring(k * .97, .018), ring(k * (.5 + .5 * taper), deep * .55), ring(k * taper, deep)], caps=False)
        v, f = parts._face(v, f, Vector((0, -1, 0)), 0)
        car.put(inside, v, f, angle=60, mirror=True)
        if sleeve:
            v, f = parts.sweep([ring(sleeve, deep), ring(sleeve, .020), ring(sleeve * .985, .0165), ring(sleeve * .94, .0150), ring(sleeve * .87, .0150), ring(sleeve * .83, .0175), ring(sleeve * .82, .024)], caps=False)
            v, f = parts._face(v, f, Vector((0, -1, 0)), 3 * 44)
            car.put(look, v, f, angle=60, mirror=True)
            v, f = parts.sweep([ring(sleeve * .82, .024), ring(sleeve * .74, deep)], caps=False)
            car.put(inside, *parts._face(v, f, Vector((0, -1, 0)), 0), angle=60, mirror=True)
        v, f = parts.sweep([ring(k * taper, deep), ring(k * taper * .92, deep + .020)], caps=False)
        f = f + [[44 + q for q in range(44)]]
        v, f = parts._face(v, f, Vector((0, -1, 0)), len(f) - 1)
        car.put("bore_r", v, f, 60)
        car.put("bore_l", *flip(v, f), 60)


def relief(car, frame, q, polys, height=.006, look="metal", lift=-.001, slope=.0022):
    p, n = car.on(frame, q)
    m = facing(p + Vector((0, n.y, n.z)).normalized() * lift, Vector((0, n.y, n.z)).normalized())
    for poly in polys:
        low = [m @ Vector((*k, 0)) for k in poly]
        mid = [m @ Vector((*k, height - slope * .6)) for k in poly]
        top = [m @ Vector((*k, height)) for k in parts.trim.inset(poly, slope)]
        k = len(poly)
        v, f = low + mid + top, [[r * k + i, r * k + (i + 1) % k, (r + 1) * k + (i + 1) % k, (r + 1) * k + i] for r in range(2) for i in range(k)] + [[2 * k + i for i in range(k)]]
        v, f = parts._face(v, f, n, len(f) - 1)
        car.put(look, v, f, angle=20)


_write = mesh.write_usdz


def paired(path, nodes, wheels, palette):
    from pxr import Usd, UsdGeom, UsdUtils, Sdf
    _write(path, nodes, wheels, palette)
    folder = tempfile.mkdtemp(prefix=".pair-", dir=Path(path).parent)
    crate = os.path.join(folder, Path(path).stem + ".usdc")
    stage = Usd.Stage.Open(str(path))
    stage.GetRootLayer().Export(crate)
    del stage
    stage = Usd.Stage.Open(crate)
    for axle in ("WheelFront", "WheelRear"):
        for part in wheels[axle + "L"][1]:
            if part == "caliper":
                continue
            left, right = (UsdGeom.Mesh(stage.GetPrimAtPath(f"/Vehicle/{axle}{s}/{axle}{s}_{part}")) for s in "LR")
            for name in ("points", "normals", "faceVertexCounts", "faceVertexIndices", "extent"):
                right.GetPrim().GetAttribute(name).Set(left.GetPrim().GetAttribute(name).Get())
            right.AddRotateYOp().Set(180.0)
    clean = os.path.join(folder, "clean", Path(path).stem + ".usdc")
    os.mkdir(os.path.dirname(clean))
    stage.GetRootLayer().Export(clean)
    bundle = os.path.join(folder, "bundle.usdz")
    if not UsdUtils.CreateNewUsdzPackage(Sdf.AssetPath(clean), bundle):
        raise RuntimeError("Packaging failed")
    os.replace(bundle, path)
    shutil.rmtree(folder)


mesh.write_usdz = paired


def eye(car, lens, u, v, r, sink=.030, core=.26, rim="metal", bezel="gloss", turn=.75):
    p, n = car.on(lens.frame, lens.at(u, v))
    aim = Vector((n.x * turn, math.copysign(max(.4, abs(n.y)), n.y), n.z * .15)).normalized()
    m = facing(p - n * sink, aim) @ Matrix.Rotation(-math.pi / 2, 4, "Y")
    for look, profile in ((bezel, [(-.034, r * 1.16), (.004, r * 1.16), (.0060, r * 1.13), (.0052, r * 1.08), (.0006, r * 1.02)]),
                          (rim, [(.0006, r * 1.02), (.0020, r), (.0014, r * .955), (-.004, r * .93)]),
                          ("optics", [(-.004, r * .93), (.0020, r * .80), (.0072, r * .55), (.0092, r * core)]),
                          ("lamp", [(.0092, r * core), (.0100, 0)])):
        car.put(look, *outward_lathe(profile, 30, m), angle=50, mirror=True)


def closed(points, steps=5):
    return smooth(full(points), steps, True)


def flap(car, arch, front=False, rise=.03, gap=.0275):
    inner = car.body.get("well", .47) - .004
    floor = car.skin.hem(arch.hub[0])[1]
    span = range(300, 361, 6) if front else range(180, 241, 6)
    rows = []
    for q in span:
        y, z = arch.at(math.radians(q), gap)
        x, hem = car.skin.hem(y)
        if z < hem + rise:
            rows.append((x - .006, y + (.0035 if front else -.0035), max(z, floor)))
        if z < floor:
            break
    if len(rows) < 2:
        return
    verts = [p for x, y, z in rows for p in (Vector((inner, y, z)), Vector((x, y, z)))]
    v, f = parts._face(verts, [[2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2] for i in range(len(rows) - 1)], Vector((0, 1 if front else -1, 0)), 0)
    car.put("dark", v, f, 60, mirror=True)
