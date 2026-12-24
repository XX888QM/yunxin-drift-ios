import math

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.interpolate import poly_3d_calc


class Curve:
    def __init__(self, keys):
        keys = sorted(keys)
        self.t = np.array([k[0] for k in keys], float)
        self.v = np.array([k[1:] for k in keys], float)
        if np.diff(self.t).min(initial=1) <= 0:
            raise ValueError(f"Repeated key position in {keys}")
        n = len(keys)
        h = np.diff(self.t)
        a, b = np.zeros((n, n)), np.zeros((n, self.v.shape[1]))
        a[0, 0] = a[-1, -1] = 1
        for i in range(1, n - 1):
            a[i, i - 1], a[i, i], a[i, i + 1] = h[i - 1], 2 * (h[i - 1] + h[i]), h[i]
            b[i] = 6 * ((self.v[i + 1] - self.v[i]) / h[i] - (self.v[i] - self.v[i - 1]) / h[i - 1])
        self.m = np.linalg.solve(a, b)

    def __call__(self, t):
        t = min(max(t, self.t[0]), self.t[-1])
        i = min(max(int(np.searchsorted(self.t, t)) - 1, 0), len(self.t) - 2)
        h = self.t[i + 1] - self.t[i]
        a, b = (self.t[i + 1] - t) / h, (t - self.t[i]) / h
        return a * self.v[i] + b * self.v[i + 1] + ((a ** 3 - a) * self.m[i] + (b ** 3 - b) * self.m[i + 1]) * h * h / 6


def ramp(keys, t):
    if isinstance(keys, (int, float)):
        return float(keys)
    keys = sorted(keys)
    return float(np.interp(t, [k[0] for k in keys], [k[1] for k in keys]))


class Arch:
    def __init__(self, hub, radius, power=2.0, flare=.010, fade=.055, lip=.030, drop=0.0):
        self.hub, self.radius, self.power, self.flare, self.fade, self.lip, self.drop = hub, radius, power, flare, fade, lip, drop

    def edge(self, q):
        c, s = abs(math.cos(q)), abs(math.sin(q))
        return self.radius * (c ** self.power + s ** self.power) ** (-1 / self.power)

    def at(self, q, extra=0.0):
        r = self.edge(q) + extra
        y, z = r * math.cos(q), r * math.sin(q)
        return self.hub[0] + y * (1 + self.drop * max(0, -z / self.radius)), self.hub[1] + z

    def gap(self, y, z):
        dy, dz = y - self.hub[0], z - self.hub[1]
        dy /= 1 + self.drop * max(0, -dz / self.radius)
        return math.hypot(dy, dz) - self.edge(math.atan2(dz, dy))

    def outline(self, steps=72):
        return [self.at(math.tau * i / steps) for i in range(steps)]


class Cage:
    def __init__(self):
        self.points, self.faces, self.creases = [], [], {}

    def add(self, p):
        self.points.append(tuple(float(c) for c in p))
        return len(self.points) - 1

    def grid(self, ids, skip=lambda i, j: False):
        for i in range(len(ids) - 1):
            for j in range(len(ids[0]) - 1):
                if not skip(i, j):
                    self.face(ids[i][j], ids[i + 1][j], ids[i + 1][j + 1], ids[i][j + 1])

    def face(self, *ids):
        ids = [v for k, v in enumerate(ids) if v != ids[k - 1]]
        if len(ids) > 2:
            self.faces.append(ids)

    def crease(self, a, b, sharp):
        if a is not None and b is not None and a != b and sharp > 0:
            self.creases[tuple(sorted((a, b)))] = sharp


def fair(points, tolerance):
    base = np.array(points, float)
    if tolerance <= 0:
        return base
    twin = base[-2:0:-1] * [-1, 1, 1]
    loop = np.concatenate([base, twin])
    n = len(loop)
    step = np.linalg.norm(np.roll(loop, -1, 0) - loop, axis=1)
    second = np.zeros((n, n))
    for i in range(n):
        a, b = step[i - 1], step[i]
        second[i, i - 1] += 2 / (a * (a + b))
        second[i, i] -= 2 / (a * b)
        second[i, (i + 1) % n] += 2 / (b * (a + b))
    third = (np.roll(second, -1, 0) - second) / np.sqrt(step)[:, None]
    energy = third.T @ third
    low, high = -14.0, 0.0
    best = loop
    for _ in range(18):
        middle = (low + high) / 2
        trial = np.linalg.solve(np.eye(n) + 10 ** middle * energy, loop)
        if np.linalg.norm(trial - loop, axis=1).max() <= tolerance:
            low, best = middle, trial
        else:
            high = middle
    out = best[:len(base)].copy()
    out[[0, -1], 0] = 0
    return out


def weave(body):
    cage = Cage()
    inner = body["stations"]
    n, t = len(inner) + 1, 7
    pillar = t - 2
    edit = body.get("edit") or (lambda part, i, j, p: p)
    s = len(body["side"]) - 1
    for end in ("nose", "tail"):
        if len(body[end]["rows"]) != s + 1:
            raise ValueError(f"{end} needs {s + 1} rows to match the side, found {len(body[end]['rows'])}")
        if len(body[end]["columns"]) != t + 1:
            raise ValueError(f"{end} needs {t + 1} column fractions")
    if len(body["top"]) != t:
        raise ValueError(f"top needs {t} columns")

    def fascia(end):
        e = body[end]
        p, q = e.get("bow", (2.4, 1.6))
        rows = []
        for r in e["rows"]:
            yc, zc, zk, xk, yk = r[:5]
            pp, qq = (r[5], r[6]) if len(r) > 6 else (p, q)
            rows.append([(xk * f, yc - (yc - yk) * f ** pp, zc + (zk - zc) * f ** qq) for f in e["columns"]])
        return rows

    front, rear = fascia("nose"), fascia("tail")
    base = []
    for r, row in enumerate(body["side"]):
        ends = [front[r][t], rear[r][t]]
        if isinstance(row, dict):
            lead = row["follow"]
            delta = [(p[1], p[0] - q[0], p[2] - q[2]) for p, q in zip(ends, (front[lead][t], rear[lead][t]))]
            shift = Curve(delta[:1] + list(row["by"]) + delta[1:])
            base.append(lambda y, a=base[lead], b=shift: a(y) + b(y))
        else:
            base.append(Curve([(ends[0][1], ends[0][0], ends[0][2])] + list(row) + [(ends[1][1], ends[1][0], ends[1][2])]))
    raw, smooth, rows = [], [], []
    for r in range(s + 1):
        flank = [(x, y, z) for y in inner for x, z in (base[r](y),)]
        line = np.array(front[r] + flank + rear[r][::-1], float)
        raw.append(line)
        row = body["side"][r]
        if isinstance(row, dict):
            line = smooth[row["follow"]] + line - raw[row["follow"]]
        else:
            line = np.array(fair(line, body.get("fairing", .0035)))
        smooth.append(line)
        front[r], rear[r] = [tuple(p) for p in line[:t + 1]], [tuple(p) for p in line[:-t - 2:-1]]
        seg = line[t:t + n + 1]
        gaps = seg[:-1, 1] - seg[1:, 1]
        if gaps.min() < .015:
            k = int(gaps.argmin())
            raise ValueError(f"Row {r} folds back between y {seg[k, 1]:.3f} and y {seg[k + 1, 1]:.3f}: keep the nose and tail corners (yk) at least 25 mm beyond the end stations")
        rows.append(Curve([(p[1], p[0], p[2]) for p in seg]))
    ys = [front[0][t][1]] + list(inner) + [rear[0][t][1]]

    def side(y, r):
        x, z = rows[r](y)
        return x, y, z

    first, last = (inner.index(y) + 1 for y in body["cabin"])
    top = [[None] * (t + 1) for _ in range(n + 1)]
    columns = []
    for c, col in enumerate(body["top"]):
        head, back = front[0][c], rear[0][c]
        head, back = (head[1], head[0], head[2]), (back[1], back[0], back[2])
        if isinstance(col, dict):
            columns.append((Curve([head] + list(col["hood"])), Curve(list(col["deck"]) + [back])))
        else:
            whole = Curve([head] + list(col) + [back])
            columns.append((whole, whole))
    bows = {}
    for key, st in (("cowl", first), ("deck", last)):
        yc, yp, p = body[key]
        edge = columns[pillar][0 if key == "cowl" else 1](yp)[0]
        for c in range(pillar + 1):
            bows[(key, c)] = yc - (yc - yp) * min(1, (columns[c][0 if key == "cowl" else 1](yc)[0] / edge)) ** p
        bows[(key, t - 1)] = (yp + ys[st]) / 2
    for st in range(n + 1):
        for c in range(t + 1):
            if st == 0:
                p = front[0][c]
            elif st == n:
                p = rear[0][c]
            elif c == t:
                p = side(ys[st], 0)
            else:
                if st <= first:
                    w = (ys[0] - ys[st]) / (ys[0] - ys[first])
                    y = ys[st] + (front[0][c][1] - ys[0]) * (1 - w) + (bows[("cowl", c)] - ys[first]) * w
                    x, z = columns[c][0](y)
                elif st >= last:
                    w = (ys[st] - ys[n]) / (ys[last] - ys[n])
                    y = ys[st] + (rear[0][c][1] - ys[n]) * (1 - w) + (bows[("deck", c)] - ys[last]) * w
                    x, z = columns[c][1](y)
                else:
                    w = (ys[first] - ys[st]) / (ys[first] - ys[last])
                    y = ys[st] + (bows[("cowl", c)] - ys[first]) * (1 - w) ** 3 + (bows[("deck", c)] - ys[last]) * w ** 3
                    x, z = columns[c][0](y)
                p = (x, y, z)
            top[st][c] = edit("top", st, c, p)

    top_ids = [[None] * (t + 1) for _ in range(n + 1)]
    for st in range(n + 1):
        for c in range(t + 1):
            if not (first < st < last and c < pillar):
                top_ids[st][c] = cage.add(top[st][c])
    front_ids = [top_ids[0]] + [[cage.add(edit("nose", r + 1, c, p)) for c, p in enumerate(row)] for r, row in enumerate(front[1:])]
    rear_ids = [top_ids[n]] + [[cage.add(edit("tail", r + 1, c, p)) for c, p in enumerate(row)] for r, row in enumerate(rear[1:])]
    side_ids = [[None] * (s + 1) for _ in range(n + 1)]
    for st in range(n + 1):
        for r in range(s + 1):
            if r == 0:
                side_ids[st][r] = top_ids[st][t]
            elif st == 0:
                side_ids[st][r] = front_ids[r][t]
            elif st == n:
                side_ids[st][r] = rear_ids[r][t]
            else:
                side_ids[st][r] = cage.add(edit("side", st, r, side(ys[st], r)))
    cage.grid(top_ids, lambda i, j: first <= i < last and j < pillar)
    cage.grid(front_ids)
    cage.grid(rear_ids)
    cage.grid(side_ids)

    roof = body["roof"]
    m = last - first
    rail, spine = Curve([(-k[0], *k[1:]) for k in roof["rail"]]), Curve([(-k[0], *k[1:]) for k in roof["spine"]])
    crown = []
    for k in range(m + 1):
        w = (ys[first] - ys[first + k]) / (ys[first] - ys[last])
        yr, yc = (a.t[0] + (a.t[-1] - a.t[0]) * w for a in (rail, spine))
        x1, z1 = rail(yr)
        zc = float(spine(yc)[0])
        crown.append([edit("roof", k, c, (x1 * f, -(yc + (yr - yc) * f ** roof.get("bow", 2.2)), zc + (z1 - zc) * f ** roof.get("arc", 2.3)))
                      for c, f in enumerate(roof.get("columns", (0, .25, .48, .68, .86, 1)))])
    crown_ids = [[cage.add(p) for p in row] for row in crown]
    cage.grid(crown_ids)

    def level(k, c, fractions, bulge, out):
        a, b = Vector(top[first + k][c]), Vector(crown[k][c])
        ids = [top_ids[first + k][c]]
        ids += [cage.add(a.lerp(b, f) + Vector(out) * (bulge * 4 * f * (1 - f))) for f in fractions]
        return ids + [crown_ids[k][c]]

    g = body["glass"]
    lines = {}
    for c in range(pillar + 1):
        lines[(0, c)] = level(0, c, g["front"], g.get("front_bulge", .014), (0, .42, .9))
        lines[(m, c)] = level(m, c, g["rear"], g.get("rear_bulge", .012), g.get("rear_out", (0, -.25, .97)))
    for k in range(1, m):
        w = k / m
        lines[(k, pillar)] = level(k, pillar, [a + (b - a) * w for a, b in zip(g["front"], g["rear"])] if "side" not in g else g["side"],
                                   g.get("side_bulge", .014), (.9, 0, .43))
    if len({len(v) for v in lines.values()}) != 1:
        raise ValueError("glass front, rear and side need the same number of levels")
    for keys in ([(0, c) for c in range(pillar + 1)], [(m, c) for c in range(pillar + 1)], [(k, pillar) for k in range(m + 1)]):
        cage.grid([lines[k] for k in keys])

    fr = lambda end: body[end]["columns"]
    for kind, index, sharp in body.get("creases", ()):
        if kind == "side":
            for st in range(n):
                cage.crease(side_ids[st][index], side_ids[st + 1][index], ramp(sharp, (ys[st] + ys[st + 1]) / 2))
        elif kind in ("nose", "tail"):
            ids, f = (front_ids if kind == "nose" else rear_ids), fr(kind)
            for c in range(t):
                cage.crease(ids[index][c], ids[index][c + 1], ramp(sharp, (f[c] + f[c + 1]) / 2))
        elif kind == "top":
            for st in range(n):
                cage.crease(top_ids[st][index], top_ids[st + 1][index], ramp(sharp, (ys[st] + ys[st + 1]) / 2))
        elif kind == "roof":
            for k in range(m):
                cage.crease(crown_ids[k][index], crown_ids[k + 1][index], ramp(sharp, (k + .5) / m))
        elif kind in ("header", "tailgate"):
            for c in range(pillar):
                row = crown_ids[0 if kind == "header" else m]
                cage.crease(row[c], row[c + 1], ramp(sharp, (c + .5) / pillar))
        elif kind == "corner":
            line = lines[(0 if index == 0 else m, pillar)]
            for a, b in zip(line, line[1:]):
                cage.crease(a, b, ramp(sharp, 0))
        else:
            raise ValueError(f"Unknown crease kind {kind}")
    return cage


def cage_object(cage):
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in cage.points]
    for f in cage.faces:
        bm.faces.new([vs[i] for i in f])
    layer = bm.edges.layers.float.new("crease_edge")
    for (a, b), sharp in cage.creases.items():
        e = bm.edges.get((vs[a], vs[b]))
        if e:
            e[layer] = min(1, math.sqrt(sharp / 10))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    up = max(bm.faces, key=lambda f: f.calc_center_median().z)
    up.normal_update()
    if up.normal.z < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    for v in bm.verts:
        if abs(v.co.x) < 1e-5:
            v.co.x = 0
    twin = bmesh.ops.duplicate(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:])["geom"]
    faces = [e for e in twin if isinstance(e, bmesh.types.BMFace)]
    for v in twin:
        if isinstance(v, bmesh.types.BMVert):
            v.co.x = -v.co.x
    bmesh.ops.reverse_faces(bm, faces=faces)
    bmesh.ops.remove_doubles(bm, verts=[v for v in bm.verts if abs(v.co.x) < 1e-5], dist=1e-4)
    me = bpy.data.meshes.new("cage")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("cage", me)
    bpy.context.collection.objects.link(ob)
    return ob


def subdivided(ob, level):
    mod = ob.modifiers.new("s", "SUBSURF")
    mod.levels = mod.render_levels = level
    mod.subdivision_type = "CATMULL_CLARK"
    mod.boundary_smooth = "PRESERVE_CORNERS"
    mod.quality = 5
    dg = bpy.context.evaluated_depsgraph_get()
    dg.update()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), depsgraph=dg)
    ob.modifiers.remove(mod)
    return me


def flares(arches):
    def field(p, n):
        push = sum(a.flare * math.exp(-(max(0, a.gap(p.y, p.z)) / a.fade) ** 2) for a in arches if abs(p.y - a.hub[0]) < 1)
        return Vector((push * max(0, n.x) ** .5, 0, 0))
    return field


class Skin:
    def __init__(self, body, level=4):
        ob = cage_object(weave(body))
        fine = subdivided(ob, level)
        bpy.data.objects.remove(ob)
        self._load(fine)
        for field in [flares(body["arches"])] + list(body.get("sculpt", ())):
            self._sculpt(fine, field)
            self._load(fine)
        self._hem()
        self.size = 2 ** level
        self._grids()
        bpy.data.meshes.remove(fine)

    def _load(self, fine):
        nv, nf = len(fine.vertices), len(fine.polygons)
        co, no, fs = np.empty(nv * 3), np.empty(nv * 3), np.empty(nf * 4, int)
        fine.vertices.foreach_get("co", co)
        fine.vertices.foreach_get("normal", no)
        fine.loops.foreach_get("vertex_index", fs)
        self.raw_co, self.raw_no, self.raw_faces = co.reshape(-1, 3), no.reshape(-1, 3), fs.reshape(-1, 4)
        fs = self.raw_faces[self.raw_co[self.raw_faces, 0].max(axis=1) > -.02]
        self.co, self.no = [Vector(p) for p in self.raw_co], [Vector(p) for p in self.raw_no]
        self.faces = [tuple(f) for f in fs.tolist()]
        self.tree = BVHTree.FromPolygons(self.co, self.faces)

    def _grids(self):
        k = self.size
        cells = self.raw_faces.reshape(-1, k * k, 4)
        first = cells[0].tolist()
        follow = {(f[c], f[(c + 1) % 4]): (i, c) for i, f in enumerate(first) for c in range(4)}
        seen = [v for f in first for v in f]
        i, c = next((i, c) for i, f in enumerate(first) for c in range(4) if seen.count(f[c]) == 1)
        order = np.empty((k, k, 4, 2), int)
        for row in range(k):
            line = (i, c)
            for col in range(k):
                order[row, col] = [(line[0], (line[1] + q) % 4) for q in range(4)]
                f, q = first[line[0]], line[1]
                if col < k - 1:
                    n, e = follow[(f[(q + 2) % 4], f[(q + 1) % 4])]
                    line = (n, (e + 1) % 4)
            if row < k - 1:
                f = first[i]
                n, e = follow[(f[c - 1], f[(c + 2) % 4])]
                i, c = n, e
        quads = cells[:, order[..., 0], order[..., 1]]
        grid = np.empty((len(cells), k + 1, k + 1), int)
        grid[:, :k, :k] = quads[..., 0]
        grid[:, :k, k] = quads[:, :, k - 1, 1]
        grid[:, k, k] = quads[:, k - 1, k - 1, 2]
        grid[:, k, :k] = quads[:, k - 1, :, 3]
        if (quads[..., 2] != grid[:, 1:, 1:]).any():
            raise RuntimeError("Unexpected subdivision order")
        self.grids = grid[self.raw_co[grid[:, k // 2, k // 2], 0] > 0]

    def mesh(self, angle=.8, sag=.002):
        k = self.size
        limit = math.cos(math.radians(angle))
        co, no = self.raw_co[self.grids], self.raw_no[self.grids]

        def blend(data, n):
            step = k // n
            t = (np.arange(k + 1) % step) / step
            lo = np.minimum(np.arange(k + 1) // step * step, k - step)
            t = np.where(np.arange(k + 1) == k, 1.0, t)[None, :, None, None]
            return data[:, lo] * (1 - t) + data[:, lo + step] * t

        def error(p, n):
            unit = n / np.linalg.norm(n, axis=-1, keepdims=True)
            return (np.einsum("...i,...i", unit, no_ref) < limit) | (np.linalg.norm(p - co_ref, axis=-1) > sag)

        need = []
        for axis in (0, 1):
            c, m = (co, no) if axis == 0 else (co.swapaxes(1, 2), no.swapaxes(1, 2))
            co_ref, no_ref = c, m
            best = np.full((len(c), k + 1), k)
            n = k // 2
            while n >= 1:
                bad = error(blend(c, n), blend(m, n)).any(axis=1)
                best = np.where(bad, best, np.where(best == n * 2, n, best))
                n //= 2
            need.append(best)
        faces = []
        quads = self.grids
        edges = {}
        sides = [(0, 0, (0, 0), (k, 0)), (0, k, (0, k), (k, k)), (1, 0, (0, 0), (0, k)), (1, k, (k, 0), (k, k))]
        for g, grid in enumerate(quads):
            for axis, line, a, b in sides:
                key = tuple(sorted((int(grid[a]), int(grid[b]))))
                edges[key] = max(edges.get(key, 1), int(need[axis][g][line]))
        for g, grid in enumerate(quads):
            n = [int(need[axis][g].max()) for axis in (0, 1)]
            ends = {}
            for axis, line, a, b in sides:
                ends[(axis, line)] = edges[tuple(sorted((int(grid[a]), int(grid[b]))))]
                n[axis] = max(n[axis], ends[(axis, line)])
            si, sj = k // n[0], k // n[1]

            def at(i, j):
                if j in (0, k):
                    step = k // ends[(0, j)]
                    i = int(i / step + .5) * step
                if i in (0, k):
                    step = k // ends[(1, i)]
                    j = int(j / step + .5) * step
                return int(grid[i, j])

            for i in range(0, k, si):
                for j in range(0, k, sj):
                    ids = [at(i, j), at(i, j + sj), at(i + si, j + sj), at(i + si, j)]
                    ids = [v for q, v in enumerate(ids) if v != ids[q - 1]]
                    if len(set(ids)) > 2:
                        faces.append(ids)
        return faces

    def _hem(self):
        count = {}
        for f in self.faces:
            for a, b in zip(f, f[1:] + f[:1]):
                k = (min(a, b), max(a, b))
                count[k] = count.get(k, 0) + 1
        rim = {v for k, c in count.items() if c == 1 for v in k if self.co[v].x > -1e-6}
        pts = sorted((self.co[v].y, self.co[v].x, self.co[v].z) for v in rim)
        self.edge_y, self.edge_x, self.edge_z = (np.array([p[i] for p in pts]) for i in range(3))

    def hem(self, y):
        return float(np.interp(y, self.edge_y, self.edge_x)), float(np.interp(y, self.edge_y, self.edge_z))

    def _sculpt(self, me, sculpt):
        moved = []
        for v in me.vertices:
            p, n = self.nearest(Vector((abs(v.co.x), v.co.y, v.co.z)))
            d = sculpt(p, n)
            d = d if isinstance(d, Vector) else n * d
            sign = 1 if v.co.x > 1e-6 else -1 if v.co.x < -1e-6 else 0
            moved += [v.co.x + sign * d.x, v.co.y + d.y, v.co.z + d.z]
        me.vertices.foreach_set("co", moved)
        me.update()

    def _normal(self, point, index):
        ids = self.faces[index]
        w = poly_3d_calc([self.co[i] for i in ids], point)
        return sum((self.no[i] * k for i, k in zip(ids, w)), Vector()).normalized()

    def nearest(self, point):
        hit, _, index, _ = self.tree.find_nearest(point)
        return hit, self._normal(hit, index)

    def cast(self, origin, direction):
        direction = Vector(direction)
        hit, _, index, _ = self.tree.ray_cast(Vector(origin), direction.normalized(), direction.length)
        return None if hit is None else (hit, self._normal(hit, index))

    def on(self, frame, q):
        line = frame.wall(q)
        near, far = Vector(line[0]), Vector(line[-1])
        start, end = (near, far) if frame.inside_out else (far, near)
        return self.cast(start, end - start)


def brush(path, width, height, power=2.0):
    pts = [Vector(p) for p in path]

    def field(p, n):
        best, weight = 1e9, 1.0
        total = len(pts) - 1
        for i in range(total):
            a, b = pts[i], pts[i + 1]
            d = b - a
            k = min(1, max(0, (p - a).dot(d) / d.length_squared))
            r = (p - a - d * k).length
            if r < best:
                best, along = r, (i + k) / total
                weight = min(1, min(along, 1 - along) * 4)
        return 0.0 if best > width * 3 else height * weight * math.exp(-(best / width) ** power)
    return field
