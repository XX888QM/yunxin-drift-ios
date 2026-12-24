import heapq
import importlib
import math
import os
import sys
import tempfile
from collections import Counter
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector

TOOLS = Path(__file__).resolve().parent / "cars"
sys.path.insert(0, str(TOOLS))

MODELS = {"suv": ("SUV", 5), "pickup": ("Pickup", 5), "fastback": ("Fastback", 12), "hatch": ("Hatch", 8), "coupe": ("Coupe", 5), "wagon": ("Wagon", 5), "sedan": ("Sedan", 10), "mini": ("Mini", 6)}
SKIPPED = {"brake", "latch", "press", "gap", "extractor", "vent", "hoodvent", "fender", "marker", "pano"}
CODES = {"paint": 0, "dark": 1, "glass": 2, "alloy": 3, "rubber": 4, "head": 5, "tail": 6}
NEAR, FAR, SHINE = 3300, 820, .04
EDGES = {None: 24, "alloy": 60, "tail": 60, "head": 20}


def fresh():
    for name, module in list(sys.modules.items()):
        if str(TOOLS) in str(getattr(module, "__file__", None) or ""):
            del sys.modules[name]
    for block in (bpy.data.objects, bpy.data.meshes, bpy.data.curves):
        for item in list(block):
            block.remove(item)


class Source:
    def __init__(self, path):
        from pxr import Usd, UsdGeom
        stage = Usd.Stage.Open(str(path))
        self.parts, cache = {}, UsdGeom.XformCache()
        for prim in stage.Traverse():
            if prim.IsA(UsdGeom.Mesh):
                shape, place = UsdGeom.Mesh(prim), np.array(cache.GetLocalToWorldTransform(prim))
                points = np.array(shape.GetPointsAttr().Get()) @ place[:3, :3] + place[3, :3]
                faces, start = [], 0
                ids = list(shape.GetFaceVertexIndicesAttr().Get())
                for count in shape.GetFaceVertexCountsAttr().Get():
                    faces += [(ids[start], ids[start + k], ids[start + k + 1]) for k in range(1, count - 1)]
                    start += count
                self.parts[prim.GetName()] = np.stack([-points[:, 0], points[:, 2], points[:, 1]], 1), np.array(faces)

    def span(self, names):
        points = np.concatenate([v for k, (v, _) in self.parts.items() if names(k)])
        return points.min(0), points.max(0)


def loops(mask):
    links = {}
    for i, j in zip(*np.nonzero(mask)):
        for a, b, di, dj in (((i, j), (i + 1, j), 0, -1), ((i + 1, j), (i + 1, j + 1), 1, 0), ((i + 1, j + 1), (i, j + 1), 0, 1), ((i, j + 1), (i, j), -1, 0)):
            if not mask[i + di, j + dj]:
                links.setdefault((int(a[0]), int(a[1])), []).append((int(b[0]), int(b[1])))
    found = []
    while links:
        start = next(iter(links))
        line, at = [], start
        while True:
            line.append(at)
            onward = links[at].pop()
            if not links[at]:
                del links[at]
            at = onward
            if at == start:
                break
        found.append(line)
    return found


def grown(mask, count):
    for _ in range(count):
        wide = mask.copy()
        wide[1:] |= mask[:-1]
        wide[:-1] |= mask[1:]
        wide[:, 1:] |= mask[:, :-1]
        wide[:, :-1] |= mask[:, 1:]
        mask = wide
    return mask


def glow(trim, frame, poly, triangles, close, swell, cell=.003):
    low = np.min(poly, 0) - .06
    size = np.ceil((np.max(poly, 0) + .06 - low) / cell).astype(int)
    mask = np.zeros(size, bool)
    for triangle in triangles:
        if not all(frame.valid(p) for p in triangle):
            continue
        flat = np.array([frame.to2d(p) for p in triangle])
        if not trim.contains(poly, tuple(flat.mean(0))):
            continue
        flat = (flat - low) / cell
        first, last = np.clip(np.floor(flat.min(0)).astype(int), 0, size - 1), np.clip(np.ceil(flat.max(0)).astype(int), 0, size - 1)
        x, y = np.meshgrid(np.arange(first[0], last[0] + 1), np.arange(first[1], last[1] + 1), indexing="ij")
        sides = [(b[0] - a[0]) * (y - a[1]) - (b[1] - a[1]) * (x - a[0]) for a, b in zip(flat, np.roll(flat, -1, 0))]
        mask[first[0]:last[0] + 1, first[1]:last[1] + 1] |= np.all([s >= -.7 for s in sides], 0) | np.all([s <= .7 for s in sides], 0)
    if not mask.any():
        return []
    mask = ~grown(~grown(mask, close + swell), close)
    mask[[0, -1]] = mask[:, [0, -1]] = False
    shapes = [[tuple(low + np.array(p) * cell) for p in line] for line in loops(mask)]
    return [line for line in shapes if trim.area(line) > .0004]


def drawn(design, trim, source):
    regions, roles = [], []

    def cut(name, frame, poly, role, inside=None, tolerance=.004):
        poly = trim.tidy(poly, frame, tolerance=tolerance)
        if len(poly) > 2:
            regions.append(trim.Region(name, frame, poly))
            roles.append((name, role, inside))

    lights = {role: source.parts[name][0][source.parts[name][1]] for role, name in (("head", "BodyHeadlights"), ("tail", "BodyTaillights"))}
    for i, arch in enumerate(design.BODY["arches"]):
        cut(f"arch{i}", trim.SIDE, arch.outline(), None, tolerance=.002)
    if design.__name__.endswith(("pickup", "mini")):
        for i, arch in enumerate(design.BODY["arches"]):
            cut(f"flare{i}", trim.SIDE, [arch.at(math.tau * k / 48, .066) for k in range(48)], "dark")
    if not any(item.name == "sill" for item in design.cuts()):
        hem = min(row[2] for row in design.BODY["side"][-1])
        cut("skirt", trim.SIDE, [(1.6, 0), (1.6, hem + .062), (-1.5, hem + .062), (-1.5, 0)], "dark")
        cut("chin", trim.FRONT, [(-1.1, 0), (-1.1, hem + .045), (1.1, hem + .045), (1.1, 0)], "dark")
    for item in design.cuts():
        outer = item.regions[-1]
        if item.kind == "seam" or item.name in SKIPPED or item.name.startswith(("grip", "gill")):
            continue
        if item.kind == "pane":
            for i, (a, b) in enumerate(item.look["pillars"]):
                side = Vector((a[1] - b[1], b[0] - a[0])).normalized() * (item.look["split"] / 2)
                cut(f"{item.name}.pillar{i}", item.frame, [(a[0] + side.x, a[1] + side.y), (b[0] + side.x, b[1] + side.y), (b[0] - side.x, b[1] - side.y), (a[0] - side.x, a[1] - side.y)], "dark", item.name)
            cut(item.name, item.frame, outer.polys[0], "glass")
        elif item.kind == "pocket":
            base = {"bed": "bed", "plate": "alloy"}.get(item.name, "tail" if item.look["floor"] == "ruby" and not item.name.startswith("tail") else "dark")
            for role, triangles in lights.items() if base == "dark" else ():
                shapes = glow(trim, item.frame, outer.polys[0], triangles, 4 if role == "head" else 12, 1 if role == "head" else 2)
                if sum(map(trim.area, shapes)) > .72 * abs(trim.area(outer.polys[0])):
                    base, shapes = role, []
                for i, shape in enumerate(shapes):
                    cut(f"{item.name}.{role}{i}", item.frame, shape, role, item.name)
            cut(item.name, item.frame, outer.polys[0], base)
        elif item.look["look"] in ("dark", "clad", "gloss", "paint"):
            cut(item.name, item.frame, outer.polys[0], {"gloss": "glass", "paint": "paint"}.get(item.look["look"], "dark"))
    return regions, roles


def painted(panels, roles):
    def role(names):
        for name, value, inside in roles:
            if name in names and (inside is None or inside in names):
                return value
        return "paint"
    return [role(names) for names in panels.labels]


class Slim:
    def __init__(self, panels, roles, skin):
        self.skin, self.points, self.normals = skin, [np.array(p) for p in panels.points], [np.array(n) for n in panels.normals]
        self.faces, self.roles = [], []
        for face, role in zip(panels.faces, roles):
            for k in range(1, len(face) - 1):
                self.faces.append((face[0], face[k], face[k + 1]))
                self.roles.append(role)
        self.star = {}
        for i, face in enumerate(self.faces):
            for v in face:
                self.star.setdefault(v, set()).add(i)
        self.cost = {v: np.zeros((7, 7)) for v in self.star}
        edges = {}
        for i, face in enumerate(self.faces):
            a, b, c = (self.points[v] for v in face)
            n = np.cross(b - a, c - a)
            size = np.linalg.norm(n)
            n = n / max(size, 1e-15)
            bend = self.bend(*(self.spot(v) for v in face)) * size
            for v in face:
                self.cost[v] += bend
            for u, w in zip(face, face[1:] + face[:1]):
                edges.setdefault((min(u, w), max(u, w)), []).append((i, n))
        self.rim = {}
        for (u, w), sides in edges.items():
            if len(sides) == 2 and self.roles[sides[0][0]] == self.roles[sides[1][0]]:
                continue
            self.rim.setdefault(u, set()).add(w)
            self.rim.setdefault(w, set()).add(u)
            line = self.points[w] - self.points[u]
            middle = len(sides) == 1 and abs(self.points[u][0]) + abs(self.points[w][0]) < 1e-5
            for _, n in sides[:1]:
                across = np.array([1.0, 0, 0]) if middle else np.cross(line, n)
                across = across / max(np.linalg.norm(across), 1e-15)
                plane = np.array([*across, 0, 0, 0, -across @ self.points[u]])
                force = np.outer(plane, plane) * max(line @ line, 1e-5) * max(EDGES.get(self.roles[i], 6) for i, _ in sides)
                self.cost[u] += force
                self.cost[w] += force
        self.fixed = {v for v, around in self.rim.items() if len(around) != 2}
        self.clock, self.heap = Counter(), []

    @staticmethod
    def bend(a, b, c):
        one = (b - a) / max(np.linalg.norm(b - a), 1e-12)
        two = c - a - one * (one @ (c - a))
        two /= max(np.linalg.norm(two), 1e-12)
        out = np.zeros((7, 7))
        out[:6, :6] = np.eye(6) - np.outer(one, one) - np.outer(two, two)
        out[:6, 6] = out[6, :6] = -out[:6, :6] @ a
        out[6, 6] = a @ out[:6, :6] @ a
        return out

    def spot(self, v):
        return np.append(self.points[v], self.normals[v] * SHINE)

    def middle(self, v):
        return abs(self.points[v][0]) < 1e-5

    def offer(self, u, w):
        rims = u in self.rim, w in self.rim
        if (u in self.fixed and w in self.fixed) or (all(rims) and w not in self.rim[u]):
            return
        q, a, b = self.cost[u] + self.cost[w], self.spot(u), self.spot(w)
        if u in self.fixed or (rims[0] and not rims[1]):
            spots = [a]
        elif w in self.fixed or (rims[1] and not rims[0]):
            spots = [b]
        else:
            spots = [a, b, (a + b) / 2]
            best = np.linalg.solve(q[:6, :6] + np.eye(6) * 1e-9, -q[:6, 6] + (a + b) / 2 * 1e-9)
            if np.linalg.norm(best - (a + b) / 2) < np.linalg.norm(b - a):
                spots.append(best)
            if self.middle(u) or self.middle(w):
                spots = [np.array([0, *s[1:3], 0, *s[4:]]) for s in spots]
        value, k = min((float(np.append(s, 1) @ q @ np.append(s, 1)), k) for k, s in enumerate(spots))
        heapq.heappush(self.heap, (value + 1e-7 * float((b - a) @ (b - a)), u, w, self.clock[u], self.clock[w], tuple(spots[k][:3])))

    def around(self, v):
        return {k for i in self.star[v] for k in self.faces[i]} - {v}

    def fits(self, i, v, spot):
        old = [self.points[k] for k in self.faces[i]]
        new = [spot if k == v else p for k, p in zip(self.faces[i], old)]
        before, after = np.cross(old[1] - old[0], old[2] - old[0]), np.cross(new[1] - new[0], new[2] - new[0])
        size = max((new[a] - new[b]) @ (new[a] - new[b]) for a, b in ((0, 1), (1, 2), (2, 0)))
        area, was = np.linalg.norm(after), np.linalg.norm(before)
        facing = sum(self.normals[k] for k in self.faces[i])
        return after @ before > .3 * area * was and area > min(.02 * size, was * .8) and after @ facing > .5 * area * np.linalg.norm(facing)

    def reduce(self, goal):
        count = before = sum(f is not None for f in self.faces)
        while count > goal:
            for u, w in {(min(e), max(e)) for f in self.faces if f for e in zip(f, f[1:] + f[:1])}:
                self.offer(u, w)
            count = self.collapse(count, goal)
            self.heap.clear()
            if count == before:
                break
            before = count
        return count

    def collapse(self, count, goal):
        while count > goal and self.heap:
            _, u, w, tu, tw, spot = heapq.heappop(self.heap)
            if u not in self.star or w not in self.star or tu != self.clock[u] or tw != self.clock[w]:
                continue
            spot, shared = np.array(spot), self.star[u] & self.star[w]
            if len(self.around(u) & self.around(w)) != len(shared):
                continue
            if u in self.rim and w in self.rim and self.rim[u] & self.rim[w]:
                continue
            if not all(self.fits(i, v, spot) for v in (u, w) for i in self.star[v] - shared):
                continue
            for i in shared:
                for v in self.faces[i]:
                    self.star[v].discard(i)
                self.faces[i] = None
            count -= len(shared)
            for i in self.star.pop(w):
                self.faces[i] = tuple(u if v == w else v for v in self.faces[i])
                self.star[u].add(i)
            self.points[u], self.cost[u] = spot, self.cost[u] + self.cost[w]
            near = self.skin.nearest(Vector(spot))
            self.normals[u] = np.array(near[1])
            if w in self.rim:
                ends = self.rim.pop(w) - {u}
                self.rim[u] = (self.rim.get(u, set()) - {w}) | ends
                for v in ends:
                    self.rim[v] = (self.rim[v] - {w}) | {u}
            if w in self.fixed:
                self.fixed.add(u)
            self.clock[u] += 1
            for v in self.around(u):
                self.offer(u, v)
        return count

    def pieces(self):
        for role in dict.fromkeys(r for f, r in zip(self.faces, self.roles) if f):
            faces = [f for f, r in zip(self.faces, self.roles) if f and r == role]
            used = {v: i for i, v in enumerate(dict.fromkeys(v for f in faces for v in f))}
            edges = Counter((a, b) for f in faces for a, b in zip(f, f[1:] + f[:1]))
            rim = [(used[a], used[b]) for a, b in edges if (b, a) not in edges]
            yield role, [Vector(self.points[v]) for v in used], [self.normal(v) for v in used], [[used[v] for v in f] for f in faces], rim

    def normal(self, v):
        n = Vector(self.normals[v])
        if self.middle(v):
            n.x = 0
        return n.normalized()


class Parked:
    def __init__(self, folder, key):
        fresh()
        import mesh
        import surface
        import trim
        plain = trim.pane

        def pane(name, frame, poly, border=.014, pillars=(), split=.045, look="gloss"):
            made = plain(name, frame, poly, border, pillars, split, look)
            made.look.update(pillars=pillars, split=split)
            return made

        trim.pane = pane
        design = importlib.import_module("designs." + key)
        self.kit, self.key, self.spokes = mesh, key, MODELS[key][1]
        self.source = Source(Path(folder) / f"Smooth{MODELS[key][0]}.usdz")
        self.skin, self.arches = surface.Skin(design.BODY), design.BODY["arches"]
        regions, roles = drawn(design, trim, self.source)
        panels = trim.Panels(self.skin, regions, 3.0, .004)
        self.slim = Slim(panels, painted(panels, roles), self.skin)

    def build(self, budget, near):
        self.shells, self.near = {}, near
        self.wheels()
        self.mirrors()
        if self.key == "pickup":
            self.bumpers()
        self.slim.reduce((budget - self.triangles() - (190 if near else 60)) // 2)
        self.body()
        return self

    def triangles(self):
        return sum(shell.triangles() for shell in self.shells.values())

    def shell(self, role):
        return self.shells.setdefault(role, self.kit.Shell())

    def turned(self, role, profile, count, middle, angle=35):
        self.shell(role).solid(*self.kit.outward_lathe(profile, count, Matrix.Translation(middle)), angle, mirror=True)

    def body(self):
        for role, points, normals, faces, rim in self.slim.pieces():
            if role is None:
                self.wells([(points[a], points[b]) for a, b in rim])
            elif role == "bed":
                self.bed(points, faces, [(points[a], points[b]) for a, b in rim if points[a].x + points[b].x > 1e-5])
            else:
                self.shell(role).add(points, normals, faces, mirror=True)

    def wells(self, rim):
        for arch in self.arches:
            y, z = arch.hub
            edges = [(a, b) for a, b in rim if abs(a.y - y) < arch.radius + .15 and max(a.z - self.skin.hem(a.y)[1], b.z - self.skin.hem(b.y)[1]) > .006]
            deep = min(q.x for e in edges for q in e) - (.30 if self.near else .16)
            verts, normals, faces = [], [], []
            centre = Vector((deep, y, z))
            for a, b in edges:
                spots = [a, b, Vector((deep, b.y, b.z)), Vector((deep, a.y, a.z)), centre] if self.near else [a, b, centre]
                k = len(verts)
                verts += spots
                normals += [(Vector((0, y - q.y, z - q.z)).normalized() + Vector((.6, 0, 0))).normalized() if q != centre else Vector((1, 0, 0)) for q in spots]
                faces += [[k, k + 1, k + 2, k + 3], [k + 3, k + 2, k + 4]] if self.near else [[k, k + 1, k + 2]]
            self.shell("dark").add(verts, normals, faces, mirror=True)

    def bed(self, points, faces, rim):
        drop = Vector((0, 0, -.318))
        self.shell("dark").add([p + drop for p in points], [Vector((0, 0, 1))] * len(points), faces, mirror=True)
        middle = Vector((0, sum(p.y for p in points) / len(points), 0))
        verts, normals, sides = [], [], []
        for a, b in rim:
            n = Vector((b.y - a.y, a.x - b.x, 0)).normalized()
            n = n if n.dot(middle - (a + b) / 2) > 0 else -n
            k = len(verts)
            verts += [a, b, b + drop, a + drop]
            normals += [n] * 4
            sides.append([k, k + 1, k + 2, k + 3])
        self.shell("dark").add(verts, normals, sides, mirror=True)

    def wheels(self):
        for name in ("WheelFrontR", "WheelRearR"):
            low, high = self.source.span(lambda k: k == name + "_tyre")
            inner, outer = self.source.span(lambda k: k.startswith(name) and k.endswith(("_machined", "_spokes", "_rim")))
            middle, radius = Vector((0, (low[1] + high[1]) / 2, (low[2] + high[2]) / 2)), (high[2] - low[2]) / 2
            rim, x0, x1 = min(radius - .045, (outer[2] - inner[2]) / 2), low[0], high[0]
            if not self.near:
                self.turned("rubber", [(x1, rim), (x1 - .010, radius), (x0, radius)], 12, middle)
                self.turned("alloy", [(x1 - .004, rim), (x1 - .016, 0)], 8, middle, 60)
                continue
            self.turned("rubber", [(x1 - .004, rim), (x1, (rim + radius) / 2), (x1 - .022, radius), (x0, radius), (x0 + .02, 0)], 16, middle, 30)
            self.turned("alloy", [(x1 - .002, rim + .002), (x1 - .008, rim - .020), (x1 - .040, rim - .026)], 16, middle, 30)
            self.turned("dark", [(x1 - .040, rim - .026), (x1 - .060, 0)], 14, middle, 60)
            wide = min(.62 * math.tau * .075 / self.spokes, .030)
            for i in range(self.spokes):
                turn = Matrix.Translation(middle) @ Matrix.Rotation(math.tau * i / self.spokes, 4, "X")
                verts = [turn @ Vector(q) for q in ((x1 - .030, -wide, .045), (x1 - .030, wide, .045), (x1 - .012, wide * 1.5, rim - .012), (x1 - .012, -wide * 1.5, rim - .012))]
                self.shell("alloy").add(verts, [Vector((1, 0, 0))] * 4, [[0, 1, 2, 3]], mirror=True)
            self.turned("alloy", [(x1 - .030, .062), (x1 - .022, .040), (x1 - .022, 0)], 8, middle, 40)

    def mirrors(self):
        points = np.concatenate([v for k, (v, _) in self.source.parts.items() if not k.startswith("Wheel")])
        points = points[(points[:, 1] > -.1) & (points[:, 1] < 1.1) & (points[:, 2] > .78) & (points[:, 2] < 1.45) & (points[:, 0] > .70)]
        beyond = []
        for q in points[::3]:
            hit = self.skin.cast((1.6, q[1], q[2]), (-1.2, 0, 0))
            if hit is None or q[0] > hit[0].x + .06:
                beyond.append(q)
        low, high = np.min(beyond, 0), np.max(beyond, 0)
        middle, size = (low + high) / 2, (high - low) * (.92, .9, .92)
        low, high = middle - size / 2, middle + size / 2
        ring = lambda y, s, corners: [Vector((middle[0] + a * size[0] / 2 * s, y, middle[2] + b * size[2] / 2 * s)) for a, b in corners]
        rear = ring(low[1], 1, ((-1, -1), (.86, -.92), (1, .8), (-1, 1)))
        cap = ((-1, -.75), (1, -.6), (1, .8), (-1, 1))
        verts, faces = self.kit.outward(*self.kit.sweep([rear, ring(high[1] - size[1] * .5, 1, cap), ring(high[1], .62, cap)]))
        self.shell("paint").solid(verts, [f for f in faces if max(f) > 3], 70, mirror=True)
        self.shell("glass").add(rear, [Vector((0, -1, 0))] * 4, [[0, 1, 2, 3]], mirror=True)
        base = Vector((low[0] + .02, middle[1], low[2] + size[2] * .2))
        hit = self.skin.cast((1.6, base.y, base.z - .05), (-1.2, 0, 0))
        if hit and hit[0].x < base.x:
            foot, arm = hit[0] - Vector((.02, 0, 0)), Vector((0, .030, 0))
            self.shell("dark").solid(*self.kit.outward([foot - arm, foot + arm, foot + Vector((0, 0, .045)), base - arm, base + arm, base + Vector((0, 0, .045))], [[0, 1, 4, 3], [1, 2, 5, 4], [2, 0, 3, 5], [0, 2, 1], [3, 4, 5]]), 30, mirror=True)

    def bumpers(self):
        for y, sign in ((2.300, 1), (-2.330, -1)):
            rows = [[Vector((x, y + sign * (a - back), z)) for a, z in ((-.10, .545), (.055, .545), (.075, .610), (.055, .680), (-.10, .680))] for x, back in ((0, 0), (.56, .015), (.90, .16))]
            verts, faces = self.kit.outward(*self.kit.sweep(rows))
            self.shell("dark").solid(verts, [f for f in faces if max(verts[i].x for i in f) > 1e-6], 40, mirror=True)

    def checked(self, budget):
        count = self.triangles()
        points = np.array([v for shell in self.shells.values() for v in shell.v])
        normals = np.array([n for shell in self.shells.values() for n in shell.n])
        low, high = points.min(0), points.max(0)
        first, last = self.source.span(lambda k: k == "Body_paint")
        problems = [text for bad, text in ((count > budget, f"{count} triangles, at most {budget}"), (abs(low[2]) > .004, f"tyres at {low[2]:.4f} m"),
                                           (abs(np.linalg.norm(normals, axis=1) - 1).max() > .001, "normals are not unit length"),
                                           (max(abs(low[1] - first[1]), abs(high[1] - last[1])) > .12, f"length {low[1]:.2f} to {high[1]:.2f}, model {first[1]:.2f} to {last[1]:.2f}")) if bad]
        print("CAR", self.key, "near" if self.near else "far", count, "triangles", {k: s.triangles() for k, s in self.shells.items()}, "size", (high - low).round(2))
        if problems:
            raise SystemExit(f"REJECTED {self.key}: " + "; ".join(problems))
        return self


def write(path, root, models):
    from pxr import Gf, Sdf, Usd, UsdGeom, UsdUtils, Vt
    path = Path(path).resolve()
    folder = tempfile.mkdtemp(prefix=".parked-", dir=path.parent)
    crate = os.path.join(folder, path.stem + ".usdc")
    stage = Usd.Stage.CreateNew(crate)
    UsdGeom.SetStageUpAxis(stage, UsdGeom.Tokens.y)
    UsdGeom.SetStageMetersPerUnit(stage, 1.0)
    stage.SetDefaultPrim(UsdGeom.Xform.Define(stage, root).GetPrim())
    turn = lambda p: Gf.Vec3f(-p[0], p[2], p[1])
    for name, shells in models:
        points, normals, codes, counts, ids = [], [], [], [], []
        for code, shell in shells:
            first = len(points)
            points += [turn(p) for p in shell.v]
            normals += [turn(p) for p in shell.n]
            codes += [Gf.Vec2f((code + .5) / 8, .5)] * len(shell.v)
            counts += [len(f) for f in shell.f]
            ids += [first + i for f in shell.f for i in f]
        shape = UsdGeom.Mesh.Define(stage, f"{root}/{name}")
        shape.CreateSubdivisionSchemeAttr("none")
        shape.CreatePointsAttr(Vt.Vec3fArray(points))
        shape.CreateNormalsAttr(Vt.Vec3fArray(normals))
        shape.SetNormalsInterpolation("vertex")
        UsdGeom.PrimvarsAPI(shape).CreatePrimvar("st", Sdf.ValueTypeNames.TexCoord2fArray, "vertex").Set(Vt.Vec2fArray(codes))
        shape.CreateFaceVertexCountsAttr(Vt.IntArray(counts))
        shape.CreateFaceVertexIndicesAttr(Vt.IntArray(ids))
        shape.CreateExtentAttr(UsdGeom.PointBased.ComputeExtent(shape.GetPointsAttr().Get()))
    stage.GetRootLayer().Save()
    bundle = os.path.join(folder, "bundle.usdz")
    if not UsdUtils.CreateNewUsdzPackage(Sdf.AssetPath(crate), bundle):
        raise RuntimeError("Packaging failed")
    os.replace(bundle, path)
    os.remove(crate)
    os.rmdir(folder)
    print("WROTE", path, path.stat().st_size, "bytes")


def main():
    folder, out = sys.argv[sys.argv.index("--") + 1:][:2]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    near, far = [], []
    for key, (name, _) in MODELS.items():
        car = Parked(folder, key)
        for budget, kept in ((NEAR, near), (FAR, far)):
            car.build(budget, budget == NEAR).checked(budget)
            kept.append((f"parked{name}", [(CODES[role], shell) for role, shell in car.shells.items()]))
    write(out, "/cars", near)
    write(out.replace(".usdz", "_far.usdz"), "/cars", far)


if __name__ == "__main__":
    main()
