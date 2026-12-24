import math

import bmesh
import bpy
from mathutils import Matrix, Vector

import parts
import wheels
from designs import surfacing
from mesh import block, facing, from_bmesh, lathe, outward, strip, sweep, tube
from trim import SIDE

UP = Vector((0, 0, 1))


def pin(car, look, m, r, h, sides=6, mirror=True):
    v, f = lathe([(-.004, r), (h * .7, r), (h, r * .72), (h, 0)], sides, matrix=m @ Matrix.Rotation(-math.pi / 2, 4, "Y"))
    car.put(look, *outward(v, f), angle=25, mirror=mirror)


def boss(car, look, frame, q, size, bevel=.004, lift=-.003, turn=0.0, mirror=True, segments=1):
    p, n = car.on(frame, q)
    m = facing(p + n * lift, n) @ Matrix.Rotation(math.radians(turn), 4, "Z")
    v, f = block(size, (0, 0, size[2] / 2), bevel=bevel, segments=segments)
    car.put(look, [m @ a for a in v], f, 30, mirror=mirror)
    return m


def ribbon(car, look, rows, angle=32, mirror=True, caps=False, aim=None, at=None):
    m = len(rows[0])
    v = [Vector(p) for r in rows for p in r]
    f = [[i * m + k, i * m + k + 1, (i + 1) * m + k + 1, (i + 1) * m + k] for i in range(len(rows) - 1) for k in range(m - 1)]
    if caps:
        f += [list(range(m))[::-1], [(len(rows) - 1) * m + k for k in range(m)]]
    index = at if at is not None else (len(rows) // 2) * (m - 1) + m // 2
    v, f = parts._face(v, f, aim or Vector((1, 0, 0)), index)
    car.put(look, v, f, angle, mirror=mirror)


def reach(car, arch, low=None):
    out = []
    for end, s in ((0, 1), (math.pi, -1)):
        z = low or car.skin.hem(arch.at(end, .03)[0])[1] + .004
        out.append(next(end + s * math.radians(k * .25) for k in range(-120, 260) if arch.at(end + s * math.radians(k * .25), 0)[1] >= z))
    return out


def flare(car, arch, profile, look="clad", bolts=0, low=None, steps=44, pinned=(.030, .046)):
    def edge(q, e):
        spot = arch.at(q, max(e, .004))
        hit = car.skin.on(SIDE, spot)
        return hit[0].x if hit else car.skin.hem(spot[0])[0]

    start, end = reach(car, arch, low)
    rows = []
    for i in range(steps + 1):
        q = start + (end - start) * i / steps
        rows.append([Vector((edge(q, e) + dx, *arch.at(q, e))) for e, dx in profile])
    ribbon(car, look, rows, 32, caps=True)
    for k in range(bolts):
        q = start + (end - start) * (k + .5) / bolts
        x = edge(q, pinned[0]) + pinned[1]
        pin(car, "dark", Matrix.Translation((x - .002, *arch.at(q, pinned[0]))) @ Matrix.Rotation(math.pi / 2, 4, "Y"), .0080, .006)


def clear_liner(car, test):
    shell = car.shells["dark"]
    shell.f = [f for f in shell.f if not test(sum((Vector(shell.v[i]) for i in f), Vector()) / len(f))]


def bar(car, look, keys, way=1, mirror=True, angle=22, edge=.018, tip=.006):
    pts = [Vector((k[0], k[1])) for k in keys]
    rows = []

    def section(p, n, low, high, deep, k=0.0):
        h = high - low
        shape = [(deep, low + k), (.050, low + k), (.010, low + h * .22), (k, low + h * .34), (k, high - edge - k), (edge + k * .5, high - k), (deep, high - k)]
        return [Vector((p.x - n.x * a, p.y - n.y * a, z)) for a, z in shape]

    for i, (x, y, low, high, deep) in enumerate(keys):
        dirs = [(pts[j + 1] - pts[j]).normalized() for j in (i - 1, i) if 0 <= j < len(pts) - 1]
        sides = [way * Vector((-t.y, t.x)) for t in dirs]
        n = sum(sides, Vector((0, 0)))
        n = n / max(.3, n.dot(sides[0]))
        if i == 0 and not mirror:
            rows.append(section(pts[i] + dirs[0] * -tip, n, low, high, deep, tip))
        rows.append(section(pts[i], n, low, high, deep))
        if i == len(keys) - 1:
            rows.append(section(pts[i] + dirs[-1] * tip, n, low, high, deep, tip))
    car.put(look, *outward(*sweep(rows)), angle=angle, mirror=mirror)


def guard(car, path, look="metal", flange=.040, thick=.006, ribs=3, bolts=((.12, .62), (.12, .18))):
    rows, line = [], []
    for j, (y, z, w) in enumerate(path):
        a, b = path[max(j - 1, 0)], path[min(j + 1, len(path) - 1)]
        t = Vector((0, b[0] - a[0], b[1] - a[1])).normalized()
        up = Vector((0, -t.z, t.y)) if t.y > 0 else Vector((0, t.z, -t.y))
        line.append((Vector((0, y, z)), -up))
        outer = [(-w, flange), (-w, .012), (-w + .012, 0), (w - .012, 0), (w, .012), (w, flange)]
        k = thick
        inner = [(w - k, flange), (w - k, .014), (w - .014, k), (-w + .014, k), (-w + k, .014), (-w + k, flange)]
        rows.append([Vector((x, y, z)) + up * d for x, d in outer + inner])
    car.put(look, *outward(*sweep(rows)), angle=28)
    for i in range(ribs):
        u = (i / max(1, ribs - 1) - .5) * 1.1
        inside = [(p.lerp(q, f) + Vector((u * (a[2] + (b[2] - a[2]) * f), 0, 0)), n) for (p, n), (q, _), a, b in zip(line, line[1:], path, path[1:]) for f in ((.12, .5, .92) if len(line) == 2 else (.10, .5, .90))]
        car.put(look, *strip([(p + n * .001, n) for p, n in inside], .034, .004, .0040), angle=50)
    for f, u in bolts:
        p, n = line[0][0].lerp(line[1][0], f), line[0][1]
        pin(car, "dark", facing(p + Vector((u * path[0][2], 0, 0)), n) @ Matrix.Rotation(-math.pi / 2, 4, "Y"), .012, .006)


def rod(car, a, b, r, look="clad", sides=8, mirror=True):
    car.put(look, *tube([Vector(a), Vector(b)], r, sides), angle=50, mirror=mirror)


def shock(car, low, high, r=.030, spring="ruby", can="metal"):
    a, b = Vector(low), Vector(high)
    axis = (b - a).normalized()
    m = facing(a, axis, Vector((0, 1, 0))) @ Matrix.Rotation(-math.pi / 2, 4, "Y")
    long = (b - a).length
    v, f = lathe([(0, 0), (0, r * .70), (long * .46, r * .70), (long * .46, r * .34), (long, r * .34), (long, 0)], 10, matrix=m)
    car.put(can, *outward(v, f), angle=40, mirror=True)
    turns, s0, s1 = 6, long * .16, long * .92
    coil = [(s0, r * .72)]
    for k in range(turns):
        c, step = s0 + (s1 - s0) * (k + .5) / turns, (s1 - s0) / turns
        coil += [(c - step * .20, r * 1.22), (c + step * .20, r * 1.22), (c + step * .5, r * .84)]
    coil.append((s1, r * .40))
    v, f = lathe(coil, 9, matrix=m)
    car.put(spring, *outward(v, f), angle=60, mirror=True)
    for p in (a, b):
        rod(car, p - Vector((0, .026, 0)), p + Vector((0, .026, 0)), r * .62)


def differential(car, x, y, z, r, nose, look="clad"):
    m = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.pi / 2 * (1 if nose > 0 else -1), 4, "Z")
    v, f = lathe([(-r * .92, 0), (-r * .90, r * .52), (-r * .66, r * .80), (-r * .62, r * .98), (-r * .50, r * .98), (-r * .46, r * .92), (r * .10, r * .96), (r * .62, r * .62), (r * 1.10, r * .36), (r * 1.55, r * .34), (r * 1.55, 0)], 18, matrix=m)
    car.put(look, *outward(v, f), angle=35)
    for i in range(10):
        a = math.tau * i / 10
        pin(car, "metal", m @ Matrix.Translation((-r * .62, r * .89 * math.cos(a), r * .89 * math.sin(a))) @ Matrix.Rotation(math.pi, 4, "Z"), .009, .007, mirror=False)


def chassis(car, front, rear, hub, rails, inner=.66, spring="ruby", twin=False):
    y0, y1 = front, rear
    rod(car, (-inner, y1, hub), (inner, y1, hub), .040, sides=12, mirror=False)
    differential(car, .06, y1, hub, .132, 1)
    differential(car, -.10, y0, hub - .015, .112, -1)
    rod(car, (.02, y0, hub), (inner + .04, y0, hub), .021, "metal")
    for dy in (.17, -.17):
        rod(car, (.30, y0 + dy, hub - .060), (.640, y0 + dy * .22, hub - .100), .022)
        v, f = block((.660, .056, .062), (0, y0 + dy, hub - .058), bevel=.012)
        car.put("clad", v, f, 30)
    pivot = Vector((.655, y0, hub - .098))
    v, f = block((.075, .110, .046), pivot, bevel=.012)
    car.put("clad", v, f, 30, mirror=True)
    rod(car, (-.525, y0 - .150, hub - .030), (.525, y0 - .150, hub - .030), .016, "metal", mirror=False)
    shock(car, (.565, y0 + .012, hub - .075), (.545, y0 + .012, hub + .345), .031, spring)
    shock(car, (.585, y1 - .110, hub - .050), (.545, y1 - .060, hub + .310), .031, spring)
    if twin:
        shock(car, (.585, y1 + .110, hub - .050), (.545, y1 + .060, hub + .310), .031, spring)
    rod(car, (.440, y1 + .02, hub - .055), (.440, y1 + .66, hub - .020), .024)
    rod(car, (-.420, y1 - .10, hub + .030), (.440, y1 - .10, hub - .030), .017, mirror=False)
    v, f = block((.060, .100, .110), (.440, y1, hub - .030), bevel=.012)
    car.put("clad", v, f, 30, mirror=True)
    rows = [[Vector((x + dx, y, z + dz)) for dx, dz in ((-.032, -.048), (.032, -.048), (.032, .048), (-.032, .048))] for x, y, z in rails]
    car.put("clad", *outward(*sweep(rows)), angle=25, mirror=True)
    rod(car, (0, y1 + .20, hub + .005), (0, y0 - .40, hub + .020), .030, "metal", 10, mirror=False)


def studs(w, name, count, r, x, size, height):
    for i in range(count):
        a = math.tau * (i + .5) / count
        ring = [(math.cos(math.tau * k / 6), math.sin(math.tau * k / 6)) for k in range(6)]
        v = [Vector((x + d, r * math.cos(a) + s * c, r * math.sin(a) + s * e)) for d, s in ((-.001, size), (height, size * .80)) for c, e in ring]
        w.put(name, v, [[k, (k + 1) % 6, 6 + (k + 1) % 6, 6 + k] for k in range(6)] + [[6 + k for k in range(6)]], 65)


def shield(w, x=-.60):
    r = w.rim - .030
    line = [(w.half * (x - .10), 0), (w.half * (x - .10), .060), (w.half * x, .075), (w.half * x, r - .012), (w.half * (x + .10), r)]
    w.ring("detail", line, 24, 30)
    w.ring("detail", [(p + .003, q) for p, q in line[:1:-1]], 24, 30)


def text(words, size, depth, matrix, spacing=1.0, bold=0.0, fine=6):
    curve = bpy.data.curves.new("t", "FONT")
    curve.body, curve.size, curve.extrude, curve.space_character = words, size, depth, spacing
    curve.align_x = curve.align_y = "CENTER"
    curve.resolution_u, curve.offset = fine, bold
    ob = bpy.data.objects.new("t", curve)
    bpy.context.collection.objects.link(ob)
    graph = bpy.context.evaluated_depsgraph_get()
    graph.update()
    bm = bmesh.new()
    bm.from_mesh(bpy.data.meshes.new_from_object(ob.evaluated_get(graph), depsgraph=graph))
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
    bpy.data.objects.remove(ob)
    return from_bmesh(bm, matrix)


class Spot:
    def __init__(self, car, y, side=0):
        self.car, self.y, self.side, self.skin = car, y, side, self

    def on(self, frame, q, lift=0.0):
        if self.side:
            return self.car.on(frame, q, lift)
        n = Vector((0, 1 if self.y > 0 else -1, 0))
        return Vector((q[0], self.y, q[1])) + n * lift, n

    def path(self, *a):
        return self.car.path(*a)

    def put(self, look, verts, faces, angle=35, mirror=False):
        if not self.side:
            return self.car.put(look, verts, faces, angle, mirror)
        s = self.side
        self.car.put(look, [(s * p[0], p[1], p[2]) for p in verts], faces if s > 0 else [f[::-1] for f in faces], angle)


def tailpipe(car, x, y, z, size, run, **more):
    parts.exhaust(Spot(car, y), x, z, size, stick=0, **more)
    rod(car, (x, y + .12, z), (x, y + run, z + .010), size * .80, "clad", 12)


def bench(car, x, y, z, look="dark", insert=None, scale=1.0, recline=18):
    turn = Matrix.Rotation(math.radians(-recline), 4, "X")
    for size, centre, tilt in (((.50, .50, .15), (0, .06, .05), False), ((.52, .13, .62), (0, -.19 - .10, .36), True), ((.26, .085, .16), (0, -.19 - .21, .75), True)):
        v, f = block(size, bevel=.034, segments=2)
        m = Matrix.Translation(Vector((x, y, z)) + Vector(centre) * scale) @ (turn if tilt else Matrix.Identity(4))
        car.put(look, [m @ (p * scale) for p in v], f, 60, mirror=x > 0)


def cabin(car, seats, second, **more):
    full, count = parts.seat, []

    def seat(*a, **k):
        count.append(1)
        (full if len(count) == 1 else bench)(*a, **k)

    parts.seat = seat
    parts.cabin(car, seats, 2, second, **more)
    parts.seat = full


def shackle(car, x, y, z, look="ruby", r=.030, out=1):
    v, f = block((.046, .014, .094), (x, y + out * .003, z), bevel=.005)
    car.put("dark", v, f, 30, mirror=True)
    pts = [Vector((x, y + out * dy, z + dz)) for dy, dz in ((-.020, r), (.026, r), (.046, r * .72), (.056, 0), (.046, -r * .72), (.026, -r), (-.020, -r))]
    car.put(look, *tube(pts, .0115, 10), angle=60, mirror=True)


def hinge(car, y, z, look="clad", tall=.066):
    boss(car, look, SIDE, (y - .034, z), (.056, tall, .012), .003)
    boss(car, look, SIDE, (y + .028, z), (.044, tall, .012), .003)
    p, n = car.on(SIDE, (y, z), .012)
    car.put(look, *tube([p - UP * tall * .58, p + UP * tall * .58], .0125, 8), angle=50, mirror=True)


def latch(car, frame, q, turn=0.0, scale=1.0):
    boss(car, "dark", frame, q, (.030 * scale, .110 * scale, .009), .003, turn=turn)
    boss(car, "clad", frame, q, (.018 * scale, .092 * scale, .022), .006, turn=turn, segments=2)


def terrain_tyre(w, tall=.013):
    count = w.style.get("lugs", 20)
    h, r, rim = w.half, w.radius - tall, w.rim
    s = r - rim
    w.ring("tyre", [(-h * .84, rim - .004), (-h, rim + s * .35), (-h * .97, r - s * .18), (-h * .84, r), (h * .82, r), (h * .92, r - s * .06), (h * .975, r - s * .22),
                    (h, r - s * .44), (h * 1.006, rim + s * .47), (h * .992, rim + s * .45), (h * .992, rim + s * .35), (h * 1.002, rim + s * .33), (h * .985, rim + s * .16),
                    (h * .92, rim + .004), (h * .84, rim - .006)], 48, 50)

    def chunk(a, pts, low=-.004):
        v = []
        cu, cd = sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)
        for lift, k in ((low, 1.0), (tall, .88)):
            for u, d in pts:
                uu, dd = cu + (u - cu) * k, a + (cd + (d - cd) * k) * step
                rr = r + lift - max(0, abs(uu) - .84) * tall * 5.5
                v.append(Vector((h * uu, rr * math.cos(dd), rr * math.sin(dd))))
        n = len(pts)
        v, f = outward(v, [[n + i for i in range(n)]] + [[k, (k + 1) % n, n + (k + 1) % n, n + k] for k in range(n)] + [[n - 1 - i for i in range(n)]])
        w.put("tyre", v, f[:-1], 22)

    step = math.tau / count
    for i in range(count):
        a = i * step
        long = .955 if i % 2 else .99
        chunk(a, [(.58, .02), (long, -.02), (long, .54), (.72, .60), (.58, .50)])
        chunk(a + step * .5, [(-long, -.02), (-.58, .02), (-.58, .50), (-.72, .60), (-long, .54)])
        chunk(a + step * .30, [(.05, .02), (.28, -.10), (.50, .10), (.50, .52), (.30, .40), (.05, .56)])
        chunk(a + step * .80, [(-.05, .02), (-.05, .56), (-.30, .40), (-.50, .52), (-.50, .10), (-.28, -.10)])
        v = []
        base = a + step * .02
        for x, rr in ((h * .985, r - s * .10), (h * 1.012, r - s * .22), (h * 1.012, r - s * .36), (h * .994, r - s * .42)):
            for d in (0, step * .50):
                v.append(Vector((x, rr * math.cos(base + d), rr * math.sin(base + d))))
        v += [Vector((h * .96, p.y, p.z)) for p in v]
        v, f = outward(v, [[0, 1, 3, 2], [2, 3, 5, 4], [4, 5, 7, 6], [0, 2, 10, 8], [2, 4, 12, 10], [4, 6, 14, 12], [1, 9, 11, 3], [3, 11, 13, 5], [5, 13, 15, 7], [6, 7, 15, 14]])
        w.put("tyre", v, f, 50)


wheels.TYRES["terrain"] = terrain_tyre


class Facing:
    def __init__(self, car, keep):
        self.car, self.keep = car, keep

    def add(self, look, verts, normals, faces, mirror=False):
        self.car.add(look, verts, normals, [f for f in faces if self.keep(sum((Vector(verts[i]) for i in f), Vector()) / len(f), sum((Vector(normals[i]) for i in f), Vector()))], mirror)


class Swap:
    def __init__(self, car, looks):
        self.car, self.looks = car, looks

    def add(self, look, *a, **k):
        self.car.add(self.looks.get(look, look), *a, **k)


def rear_spare(car, style, centre, radius, half):
    parts.spare(Facing(car, lambda p, n: not (p.y > centre.y and n.y > .5 * n.length and (Vector((p.x, 0, p.z)) - Vector((centre.x, 0, centre.z))).length < radius * .62)), style, centre, radius, half)
