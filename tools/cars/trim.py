import math

import bmesh
import bpy
from mathutils import Vector


class Flat:
    inside_out = False
    steps, reach = 1, 1e9

    def __init__(self, u, v, d, near, far):
        self.u, self.v, self.d, self.near, self.far = u, v, d, near, far

    def to2d(self, p):
        return p[self.u], p[self.v]

    def valid(self, p):
        return min(self.near, self.far) <= p[self.d] <= max(self.near, self.far)

    def wall(self, q):
        out = []
        for i in range(self.steps + 1):
            p = [0, 0, 0]
            p[self.u], p[self.v], p[self.d] = q[0], q[1], self.near + (self.far - self.near) * i / self.steps
            out.append(tuple(p))
        return [out[0], out[-1]] if self.steps == 1 else out


class Radial:
    inside_out = True
    scale = .55
    steps, reach = 3, .042

    def __init__(self, x, y, sign, near=.46, far=.95, low=0.0, high=2.0):
        self.x, self.y, self.sign, self.near, self.far, self.low, self.high = x, y, sign, near, far, low, high

    def to2d(self, p):
        return math.atan2(p[0] - self.x, self.sign * (p[1] - self.y)) * self.scale, p[2]

    def valid(self, p):
        return (self.near <= math.hypot(p[0] - self.x, p[1] - self.y) <= self.far
                and self.sign * (p[1] - self.y) > -.05 and self.low <= p[2] <= self.high)

    def wall(self, q):
        a = q[0] / self.scale
        reach = [self.near + (self.far - self.near) * i / self.steps for i in range(self.steps + 1)]
        return [(self.x + r * math.sin(a), self.y + self.sign * r * math.cos(a), q[1]) for r in reach]


SIDE = Flat(1, 2, 0, .30, 1.30)
TOP = Flat(0, 1, 2, .50, 2.40)
FRONT = Flat(0, 2, 1, 1.40, 2.80)
REAR = Flat(0, 2, 1, -1.45, -2.90)


def lerp1(xs, ys, x):
    if x <= xs[0]:
        return ys[0]
    for a, b, p, q in zip(xs, xs[1:], ys, ys[1:]):
        if x <= b:
            return p + (q - p) * (x - a) / (b - a)
    return ys[-1]


def arc(degrees):
    return math.radians(degrees) * Radial.scale


def polar(points):
    return [(arc(p[0]), *p[1:]) for p in points]


def smooth(points, steps=6, closed=False):
    n = len(points)
    out = []
    for i in range(n if closed else n - 1):
        p = [points[(i + k) % n] if closed else points[min(max(i + k, 0), n - 1)] for k in (-1, 0, 1, 2)]
        if not closed and i == 0:
            p[0] = tuple(2 * a - b for a, b in zip(p[1], p[2]))
        if not closed and i == n - 2:
            p[3] = tuple(2 * a - b for a, b in zip(p[2], p[1]))
        t = [0.0]
        for a, b in zip(p, p[1:]):
            t.append(t[-1] + max(math.dist(a, b), 1e-6) ** .5)
        for s in range(steps):
            x = t[1] + (t[2] - t[1]) * s / steps
            mix = lambda a, b, ta, tb: tuple(((tb - x) * i + (x - ta) * j) / (tb - ta) for i, j in zip(a, b))
            a1, a2, a3 = mix(p[0], p[1], t[0], t[1]), mix(p[1], p[2], t[1], t[2]), mix(p[2], p[3], t[2], t[3])
            b1, b2 = mix(a1, a2, t[0], t[2]), mix(a2, a3, t[1], t[3])
            out.append(mix(b1, b2, t[1], t[2]))
    if not closed:
        out.append(tuple(points[-1]))
    return out


def rounded(points, radius, steps=5, closed=True):
    out = []
    n = len(points)
    for i, p in enumerate(points):
        r = p[2] if len(p) > 2 else radius
        if not closed and i in (0, n - 1):
            out.append(tuple(p[:2]))
            continue
        o, a, b = Vector(p[:2]), Vector(points[i - 1][:2]), Vector(points[(i + 1) % n][:2])
        da, db = (a - o), (b - o)
        la, lb = da.length, db.length
        da.normalize()
        db.normalize()
        half = math.acos(max(-1, min(1, da.dot(db)))) / 2
        if r <= 0 or half > math.pi / 2 - .02:
            out.append(tuple(o))
            continue
        t = min(r / math.tan(half), la * .48, lb * .48)
        r = t * math.tan(half)
        axis = (da + db).normalized()
        c = o + axis * (r / math.sin(half))
        s, e = o + da * t - c, o + db * t - c
        turn = math.pi - 2 * half
        sign = 1 if s.x * e.y - s.y * e.x > 0 else -1
        for k in range(steps + 1):
            q = sign * turn * k / steps
            out.append((c.x + s.x * math.cos(q) - s.y * math.sin(q), c.y + s.x * math.sin(q) + s.y * math.cos(q)))
    return out


def _shorten(line, cut):
    line = [tuple(p[:2]) for p in line]
    while len(line) > 1:
        k = math.dist(line[0], line[1])
        if k > cut:
            f = cut / k
            return [(line[0][0] + (line[1][0] - line[0][0]) * f, line[0][1] + (line[1][1] - line[0][1]) * f)] + line[1:]
        cut -= k
        line = line[1:]
    raise ValueError("Corner radius is longer than the edge it trims")


def joined(edges, radius, closed=True, steps=6):
    n = len(edges)
    radii = list(radius) if isinstance(radius, (list, tuple)) else [radius] * n
    edges = [[tuple(p[:2]) for p in e] for e in edges]
    corners = []
    for i in range(n if closed else n - 1):
        a, b = edges[i][-1], edges[(i + 1) % n][0]
        corners.append(((a[0] + b[0]) / 2, (a[1] + b[1]) / 2))
    for i, c in enumerate(corners):
        j = (i + 1) % n
        edges[i] = _shorten([c] + edges[i][-2::-1], radii[i])[::-1]
        edges[j] = _shorten([c] + edges[j][1:], radii[i])
    out = []
    for i in range(n):
        out += edges[i]
        if i < len(corners):
            a, c, b = edges[i][-1], corners[i], edges[(i + 1) % n][0]
            for k in range(1, steps):
                f = k / steps
                w = (1 - f) ** 2 + 1.6 * f * (1 - f) + f ** 2
                out.append(tuple((a[d] * (1 - f) ** 2 + 1.6 * c[d] * f * (1 - f) + b[d] * f ** 2) / w for d in (0, 1)))
    return out


def area(poly):
    return .5 * sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(poly, poly[1:] + poly[:1]))


def shifted(poly, distance, closed=True):
    n = len(poly)
    out = []
    for i in range(n):
        a = Vector(poly[i - 1][:2]) if closed or i else None
        b = Vector(poly[i][:2])
        c = Vector(poly[(i + 1) % n][:2]) if closed or i < n - 1 else None
        normals = []
        for p, q in ((a, b), (b, c)):
            if p is not None and q is not None and (q - p).length > 1e-9:
                e = (q - p).normalized()
                normals.append(Vector((-e.y, e.x)))
        m = sum(normals, Vector((0, 0)))
        m = m.normalized() if m.length > 1e-6 else normals[0]
        out.append(tuple(b + m * distance / max(.45, m.dot(normals[0]))))
    return out


def inset(poly, distance):
    return shifted(poly, distance if area(poly) > 0 else -distance)


def full(half):
    return [tuple(p) for p in half] + [(-p[0], *p[1:]) for p in half[::-1] if abs(p[0]) > 1e-6]


def dense(poly, step, closed=True):
    out = []
    n = len(poly)
    for i in range(n if closed else n - 1):
        a, b = poly[i], poly[(i + 1) % n]
        k = max(1, math.ceil(math.dist(a[:2], b[:2]) / step - 1e-6))
        out += [(a[0] + (b[0] - a[0]) * j / k, a[1] + (b[1] - a[1]) * j / k) for j in range(k)]
    return out if closed else out + [tuple(poly[-1][:2])]


def lean(points, tolerance):
    if len(points) < 3:
        return list(points)
    a, b = Vector(points[0][:2]), Vector(points[-1][:2])
    d = b - a
    worst, at = 0.0, 0
    for i in range(1, len(points) - 1):
        p = Vector(points[i][:2]) - a
        k = min(1, max(0, p.dot(d) / max(d.length_squared, 1e-12)))
        far = (p - d * k).length
        if far > worst:
            worst, at = far, i
    if worst <= tolerance:
        return [points[0], points[-1]]
    return lean(points[:at + 1], tolerance)[:-1] + lean(points[at:], tolerance)


def tidy(poly, frame, closed=True, tolerance=.0003):
    pts = []
    for p in poly:
        if not pts or math.dist(p[:2], pts[-1]) > 4e-4:
            pts.append(tuple(p[:2]))
    if closed and len(pts) > 1 and math.dist(pts[0], pts[-1]) < 4e-4:
        pts.pop()
    if closed:
        k = len(pts) // 2
        pts = lean(pts[:k + 1], tolerance)[:-1] + lean(pts[k:] + pts[:1], tolerance)[:-1]
    else:
        pts = lean(pts, tolerance)
    return dense(pts, frame.reach, closed)


def clip(poly, a, b):
    side = lambda p: (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0])
    out = []
    for p, q in zip(poly, poly[1:] + poly[:1]):
        sp, sq = side(p), side(q)
        if sp >= 0:
            out.append(p)
        if sp * sq < 0:
            t = sp / (sp - sq)
            out.append((p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t))
    return out


def contains(poly, q):
    x, y = q
    hit = False
    for (x0, y0), (x1, y1) in zip(poly, poly[1:] + poly[:1]):
        if (y0 > y) != (y1 > y) and x < (x1 - x0) * (y - y0) / (y1 - y0) + x0:
            hit = not hit
    return hit


def chop(poly, a, b):
    cuts = [0.0, 1.0]
    d = (b[0] - a[0], b[1] - a[1])
    for (x0, y0), (x1, y1) in zip(poly, poly[1:] + poly[:1]):
        e = (x1 - x0, y1 - y0)
        det = d[0] * e[1] - d[1] * e[0]
        if abs(det) < 1e-12:
            continue
        t = ((x0 - a[0]) * e[1] - (y0 - a[1]) * e[0]) / det
        u = ((x0 - a[0]) * d[1] - (y0 - a[1]) * d[0]) / det
        if 0 < t < 1 and 0 <= u <= 1:
            cuts.append(t)
    cuts.sort()
    at = lambda t: (a[0] + d[0] * t, a[1] + d[1] * t)
    return [(at(s), at(e)) for s, e in zip(cuts, cuts[1:]) if e - s > 1e-6 and contains(poly, at((s + e) / 2))]


class Lens:
    def __init__(self, frame, lower, upper, radius=.006):
        self.frame = frame
        self.lower, self.upper = [tuple(p[:2]) for p in lower], [tuple(p[:2]) for p in upper]
        self.radius = radius

    @staticmethod
    def _along(line, u):
        size = [math.dist(a, b) for a, b in zip(line, line[1:])]
        goal = u * sum(size)
        for (a, b), k in zip(zip(line, line[1:]), size):
            if goal <= k or (a, b) == (line[-2], line[-1]):
                f = goal / k
                return a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f
            goal -= k

    def at(self, u, v):
        a, b = self._along(self.lower, u), self._along(self.upper, u)
        return a[0] + (b[0] - a[0]) * v, a[1] + (b[1] - a[1]) * v

    def curve(self, points, steps=5):
        fine = smooth(points, steps) if len(points) > 2 else dense(points, .12, False)
        return [self.at(min(1, max(0, u)), v) for u, v in fine]

    def rail(self, u0, u1, drop, edge="upper", steps=20):
        line, other = (self.upper, self.lower) if edge == "upper" else (self.lower, self.upper)
        pts = [self._along(line, u0 + (u1 - u0) * i / steps) for i in range(steps + 1)]
        side = shifted(pts, drop, False)
        far = shifted(pts, -drop, False)
        goal = self._along(other, .5)
        return side if math.dist(side[steps // 2], goal) < math.dist(far[steps // 2], goal) else far

    def part(self, u0, u1, steps=24):
        cut = lambda line: [self._along(line, u0 + (u1 - u0) * i / steps) for i in range(steps + 1)]
        return self.outline(cut(self.upper), cut(self.lower), [k for k, u in ((0, u0), (1, u1)) if 0 < u < 1])

    def outline(self, upper=None, lower=None, square=()):
        ring = [*(upper or self.upper), *(lower or self.lower)[::-1]]
        top = len(upper or self.upper)
        plain = {k for side in square for k in ((0, len(ring) - 1) if side == 0 else (top - 1, top))}
        n = len(ring)
        turned = []
        for i, p in enumerate(ring):
            a, b, c = Vector(ring[i - 1]), Vector(p), Vector(ring[(i + 1) % n])
            sharp = (b - a).length > 1e-6 and (c - b).length > 1e-6 and (b - a).angle(c - b) > .5
            middle = isinstance(self.frame, Flat) and self.frame.u == 0 and abs(p[0]) < 1e-6
            turned.append((*p, self.radius if sharp and i not in plain and not middle else 0))
        return rounded(turned, 0, 4)


class Region:
    def __init__(self, name, frame, *polys, outline=None):
        self.name, self.frame, self.polys = name, frame, [list(p) for p in polys]
        self.outline = outline or [(p, True) for p in self.polys]
        self.boxes = [(min(p[0] for p in q), max(p[0] for p in q), min(p[1] for p in q), max(p[1] for p in q)) for q in self.polys]

    def holds(self, p):
        if not self.frame.valid(p):
            return False
        q = self.frame.to2d(p)
        return any(b[0] <= q[0] <= b[1] and b[2] <= q[1] <= b[3] and contains(poly, q) for poly, b in zip(self.polys, self.boxes))


class Cut:
    def __init__(self, kind, name, frame, regions, side=0, **look):
        self.kind, self.name, self.frame, self.regions, self.side, self.look = kind, name, frame, regions, side, look


def seam(name, frame, points, width=.0055, closed=False, side=0, depth=.0028):
    points = tidy(points, frame, closed)
    if closed:
        a, b = shifted(points, width / 2), shifted(points, -width / 2)
        n = len(points)
        strips = [[a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]] for i in range(n)]
        region = Region(name, frame, *strips, outline=[(a, True), (b, True)])
    else:
        a, b = shifted(points, width / 2, False), shifted(points, -width / 2, False)
        region = Region(name, frame, a + b[::-1])
    return Cut("seam", name, frame, [region], side, depth=depth)


def pocket(name, frame, poly, depth, wall="dark", floor="dark", rim=None, along=None, cover=False, side=0, taper=0.0, lip=.0035, joins=()):
    poly = tidy(poly, frame)
    regions = []
    if rim:
        regions.append(Region(name + ".rim", frame, poly))
        poly = tidy(inset(poly, rim[1]), frame)
    regions.insert(0, Region(name, frame, poly))
    return Cut("pocket", name, frame, regions, side, depth=depth, wall=wall, floor=floor, rim=rim, along=along, cover=cover, taper=taper, lip=lip, joins=set(joins))


def skin(name, frame, poly, look, lift=-.0008, side=0):
    return Cut("skin", name, frame, [Region(name, frame, tidy(poly, frame))], side, look=look, lift=lift)


def pane(name, frame, poly, border=.014, pillars=(), split=.045, look="gloss"):
    outer = tidy(poly, frame)
    glass = [inset([tuple(p[:2]) for p in poly], border)]
    for a, b in pillars:
        d = (Vector(b) - Vector(a)).normalized() * 0 + Vector((-(b[1] - a[1]), b[0] - a[0])).normalized() * (split / 2)
        left = lambda p: (p[0] + d.x, p[1] + d.y)
        right = lambda p: (p[0] - d.x, p[1] - d.y)
        glass = [piece for g in glass for piece in (clip(g, left(a), left(b)), clip(g, right(b), right(a))) if len(piece) > 2]
    regions = [Region(f"{name}.{i}", frame, tidy(g, frame)) for i, g in enumerate(glass)]
    return Cut("pane", name, frame, regions + [Region(name, frame, outer)], look=look)


class Panels:
    def __init__(self, skin, regions, angle=.8, sag=.002):
        self.skin, self.regions = skin, regions
        self.points, self.faces = skin.co, skin.mesh(angle, sag)
        bm = bmesh.new()
        used = sorted({v for f in self.faces for v in f})
        made = {v: bm.verts.new(self.points[v]) for v in used}
        for f in self.faces:
            bm.faces.new([made[v] for v in f]).material_index = 0
        for region in regions:
            for poly, closed in region.outline:
                pairs = [[bm.verts.new(p) for p in region.frame.wall(q)] for q in poly]
                for i in range(len(pairs) if closed else len(pairs) - 1):
                    a, b = pairs[i], pairs[(i + 1) % len(pairs)]
                    for k in range(len(a) - 1):
                        bm.faces.new((a[k], b[k], b[k + 1], a[k + 1])).material_index = 1
        me = bpy.data.meshes.new("work")
        me.materials.append(None)
        me.materials.append(None)
        for f in bm.faces:
            f.select_set(f.material_index == 1)
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new("work", me)
        bpy.context.collection.objects.link(ob)
        bpy.context.view_layer.objects.active = ob
        ob.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_mode(type="FACE")
        bpy.ops.mesh.intersect(mode="SELECT_UNSELECT", separate_mode="NONE", solver="EXACT")
        bpy.ops.object.mode_set(mode="OBJECT")
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index == 1], context="FACES")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=2e-5)
        bmesh.ops.dissolve_degenerate(bm, dist=1e-5, edges=bm.edges[:])
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4], quad_method="BEAUTY", ngon_method="BEAUTY")
        bpy.data.objects.remove(ob)
        bm.verts.index_update()
        self.points, self.normals = [], []
        for v in bm.verts:
            p, n = skin.nearest(v.co)
            self.points.append(p if abs(v.co.x) > 1e-5 else Vector((0, p.y, p.z)))
            self.normals.append(n)
            if abs(v.co.x) < 1e-5:
                n.x = 0
                n.normalize()
        self.faces, self.labels = [], []
        for f in bm.faces:
            ids = [v.index for v in f.verts]
            if f.normal.dot(sum((self.normals[i] for i in ids), Vector())) < 0:
                ids.reverse()
            c = f.calc_center_median()
            self.faces.append(ids)
            self.labels.append({r.name for r in regions if r.holds(c)})
        bm.free()
        self.touch = {}
        for f, names in zip(self.faces, self.labels):
            for v in f:
                self.touch.setdefault(v, set()).update(names)
        self.owner = {}

    def assign(self, order):
        self.owner = {i: next((n for n in order if n in names), "paint") for i, names in enumerate(self.labels)}

    def piece(self, names, offset=0.0, profile=None, along=None, keep=None):
        self.gate = keep
        remap, verts, normals, faces = {}, [], [], []
        for i, owner in self.owner.items():
            if owner not in names or not self.kept(i):
                continue
            for k in self.faces[i]:
                if k not in remap:
                    remap[k] = len(verts)
                    verts.append(self.points[k] + (along * -offset if along else self.normals[k] * offset))
                    normals.append(self.normals[k])
            faces.append([remap[k] for k in self.faces[i]])
        if profile:
            source = {v: k for k, v in remap.items()}
            flange(verts, normals, faces, (lambda v: profile(source[v])) if callable(profile) else profile)
        return verts, normals, faces

    def kept(self, i):
        return self.gate is None or self.gate(sum((self.points[k] for k in self.faces[i]), Vector()) / len(self.faces[i]))

    def tunnel(self, names, start, end, taper=0.0, along=None, joins=()):
        verts, normals, faces = self.piece(names)
        base = len(faces)
        shared = set()
        if joins:
            order = {}
            for i, owner in self.owner.items():
                if owner in names:
                    for k in self.faces[i]:
                        order.setdefault(k, len(order))
            shared = {i for k, i in order.items() if self.touch[k] & joins}
        flange(verts, normals, faces, [(0, start, 90), (-taper, end, 90)], 1, along, shared)
        kept, out_v, out_n, out_f = {}, [], [], []
        for f in faces[base:]:
            ids = []
            for i in f:
                if i not in kept:
                    kept[i] = len(out_v)
                    out_v.append(verts[i])
                    out_n.append(-normals[i])
                ids.append(kept[i])
            out_f.append(ids[::-1])
        return out_v, out_n, out_f


def flange(verts, normals, faces, profile, skip=0, along=None, shared=(), skipped=()):
    count = {}
    for f in faces:
        for a, b in zip(f, f[1:] + f[:1]):
            count[(a, b)] = count.get((a, b), 0) + 1
    rim = [(a, b) for a, b in count if (b, a) not in count and not (abs(verts[a].x) < 1e-5 and abs(verts[b].x) < 1e-5)]
    links = {}
    for a, b in rim:
        links.setdefault(a, []).append(b)
        links.setdefault(b, []).append(a)
    island = {}
    for start in links:
        if start in island:
            continue
        stack, members, length = [start], [], 0.0
        island[start] = start
        while stack:
            v = stack.pop()
            members.append(v)
            for w in links[v]:
                length += (verts[v] - verts[w]).length / 2
                if w not in island:
                    island[w] = start
                    stack.append(w)
        if length < .02:
            for v in members:
                island[v] = None
    rim = [(a, b) for a, b in rim if island[a] is not None]
    pull = {}
    for a, b in rim:
        e = verts[b] - verts[a]
        for v in (a, b):
            pull.setdefault(v, []).append(e.cross(normals[v]))
    aim = {}
    for v, gs in pull.items():
        g = sum(gs, Vector())
        units = [k.normalized() for k in gs if k.length > .0012] or [k.normalized() for k in gs if k.length > 1e-12]
        if g.length < 1e-10:
            g = units[0] if units else Vector((0, 0, 1))
        corner = len(units) > 1 and units[0].dot(units[-1]) < .8
        if corner:
            g = units[0] + units[-1]
            g = g if g.length > 1e-3 else units[0]
        aim[v] = (g.normalized(), max(.55, g.normalized().dot(units[0])) if corner else 1.0, corner)
    for _ in range(3):
        fresh = {}
        for v, (g, k, corner) in aim.items():
            if corner:
                fresh[v] = (g, k, corner)
                continue
            total = g * 1.0
            for w in links[v]:
                other = aim.get(w)
                if other and other[0].dot(g) > .8:
                    total += other[0] * min(1.0, .012 / max(.0004, (verts[v] - verts[w]).length)) * .5
            fresh[v] = (total.normalized(), k, corner)
        aim = fresh
    rings = {}
    for v, (g, k, _) in aim.items():
        if abs(verts[v].x) < 1e-5:
            g = Vector((0, g.y, g.z)).normalized()
        g = (g - normals[v] * g.dot(normals[v])).normalized()
        steps = profile(v) if callable(profile) else profile
        ring = [v]
        for side, depth, tilt in steps:
            verts.append(verts[v] + g * (side / k) + (along * depth if along else -normals[v] * depth))
            t = math.radians(tilt)
            normals.append((normals[v] * math.cos(t) + g * math.sin(t)).normalized())
            ring.append(len(verts) - 1)
        rings[v] = ring
    for a, b in rim:
        ra, rb = rings.get(a), rings.get(b)
        if ra and rb and not (a in shared and b in shared) and a not in skipped and b not in skipped:
            for i in range(skip, min(len(ra), len(rb)) - 1):
                faces.append([rb[i], ra[i], ra[i + 1], rb[i + 1]])
