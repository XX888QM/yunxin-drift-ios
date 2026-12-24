import math

from mathutils import Vector

import mesh
import surface
import trim
import wheels
from mesh import Shell

UP = Vector((0, 0, 1))


class Car:
    def __init__(self, design):
        self.design, self.body = design, design.BODY
        self.palette = {k: dict(v) for k, v in mesh.PALETTE.items()}
        for name, look in getattr(design, "LOOKS", {}).items():
            self.palette[name] = {**self.palette.get(name, {}), **look}
        self.shells = {}
        self.mirrors = None
        self.arches = self.body["arches"]
        self.skin = surface.Skin(self.body)
        self.cuts = design.cuts()
        names = [r.name for c in self.cuts for r in c.regions]
        if len(set(names)) != len(names):
            raise ValueError(f"Cut names repeat: {sorted(n for n in set(names) if names.count(n) > 1)}")
        wells = [trim.Region(f"arch{i}", trim.SIDE, trim.dense(a.outline(), .03)) for i, a in enumerate(self.arches)]
        self.panels = trim.Panels(self.skin, wells + [r for c in self.cuts for r in c.regions], angle=getattr(design, "DETAIL", .7))

    def shell(self, look):
        if look not in self.palette and look not in mesh.LOOKS:
            raise KeyError(f"Unknown look {look!r}: add it to LOOKS")
        return self.shells.setdefault(look, Shell())

    def put(self, look, verts, faces, angle=35, mirror=False):
        self.shell(look).solid(verts, faces, angle, mirror)

    def add(self, look, verts, normals, faces, mirror=False):
        self.shell(look).add(verts, normals, faces, mirror)

    def on(self, frame, q, lift=0.0):
        q = tuple(q[:2])
        twin = 1
        if isinstance(frame, trim.Radial):
            middle = self.skin.cast((0, frame.y, q[1]), (0, frame.sign * 3, 0))
            if middle and q[0] <= math.atan2(-frame.x, abs(middle[0].y - frame.y)) * frame.scale:
                p, n = middle
                p, n = Vector((0, p.y, p.z)), Vector((0, n.y, n.z)).normalized()
                return p + n * lift, n
        elif frame.u == 0:
            q, twin = (abs(q[0]), q[1]), 1 if q[0] >= 0 else -1
        hit = self.skin.on(frame, q)
        if hit is None:
            raise ValueError(f"No body surface at {tuple(round(k, 3) for k in q)} in this frame")
        p, n = Vector(hit[0]), Vector(hit[1])
        p.x, n.x = p.x * twin, n.x * twin
        return p + n * lift, n

    def under(self, x, y, z, margin=.014):
        hit = self.skin.cast((abs(x), y, 2.4), (0, 0, -2.4))
        return min(z, hit[0].z - margin) if hit else z

    def path(self, frame, points, lift=0.0):
        out = []
        for q in points:
            p, n = self.on(frame, q, lift)
            if not out or (p - out[-1][0]).length > 5e-4:
                out.append((p, n))
        return out

    def plan(self, z, front=True, count=24):
        arch = self.arches[0 if front else -1]
        sign = 1 if front else -1
        origin = Vector((0, arch.hub[0], z))
        hits = []
        for i in range(241):
            a = math.radians(i * .5)
            hit = self.skin.cast(origin, (2.5 * math.sin(a), 2.5 * sign * math.cos(a), 0))
            if hit is None or arch.gap(hit[0].y, z) < 0:
                break
            hits.append(hit)
        if len(hits) < 8:
            raise ValueError(f"The body has no wall at z={z}")
        run = [0.0]
        for a, b in zip(hits, hits[1:]):
            run.append(run[-1] + (a[0] - b[0]).length)
        out, k = [], 0
        for i in range(count):
            goal = run[-1] * i / (count - 1)
            while k < len(run) - 2 and run[k + 1] < goal:
                k += 1
            f = min(1, max(0, (goal - run[k]) / (run[k + 1] - run[k])))
            n = hits[k][1].lerp(hits[k + 1][1], f)
            out.append((hits[k][0].lerp(hits[k + 1][0], f), Vector((n.x, n.y, 0)).normalized()))
        out[0][0].x, out[0][1].x = 0, 0
        return out

    def region(self, name):
        for c in self.cuts:
            for r in c.regions:
                if r.name == name:
                    return r
        raise KeyError(f"No cut named {name}")

    def _skin(self):
        p = self.panels
        wells = [f"arch{i}" for i in range(len(self.arches))]
        lips = {r.name: c.look.get("lip", .0035) for c in self.cuts for r in c.regions}
        seams = {r.name for c in self.cuts if c.kind == "seam" for r in c.regions}
        by_arch = {f"arch{i}": a for i, a in enumerate(self.arches)}

        def edge(k):
            touch = p.touch[k]
            for name, a in by_arch.items():
                if name in touch and p.points[k].x > .5:
                    return [(.0020, .0010, 45), (.0030, .0045, 90), (.0030, a.lip, 90)]
            if touch <= seams:
                return [(.0010, .0030, 62)]
            depth = max((lips.get(n, .0035) for n in touch), default=.0035)
            return [(.0008, .0005, 45), (.0012, depth, 90)]

        sided = any(c.side for c in self.cuts)
        for side in ((1, -1) if sided else (0,)):
            order = wells + [r.name for c in self.cuts if c.side in (0, side) or not side for r in c.regions]
            p.assign(order)
            v, n, f = p.piece({"paint"}, profile=edge)
            if side < 0:
                flip = lambda q: Vector((-q.x, q.y, q.z))
                v, n, f = [flip(q) for q in v], [flip(q) for q in n], [k[::-1] for k in f]
            self.add("paint", v, n, f, mirror=not side)
            for c in self.cuts:
                if (c.side == side and side) or (c.side == 0 and side >= 0):
                    self._treat(c, mirror=c.side == 0, flip=side < 0)
        self._lining()

    def _treat(self, c, mirror, flip):
        p, look = self.panels, c.look
        names = [r.name for r in c.regions]

        def add(kind, v, n, f):
            if flip:
                turn = lambda q: Vector((-q.x, q.y, q.z))
                v, n, f = [turn(q) for q in v], [turn(q) for q in n], [k[::-1] for k in f]
            self.add(kind, v, n, f, mirror=mirror)

        if c.kind == "seam":
            add("dark", *p.piece({names[0]}, -look["depth"]))
        elif c.kind == "skin":
            lift = look["lift"]
            r = max(.0010, min(.005, lift * .35))

            def brim(k):
                deep = max([lift + self.arches[int(n[4:])].lip for n in p.touch[k] if n.startswith("arch") and n[4:].isdigit()] or [max(.004, lift + .004)])
                return [(r * .7, r * .3, 45), (r, deep, 90)]

            add(look["look"], *p.piece({names[0]}, lift, brim))
        elif c.kind == "pane":
            lip = [(.0010, .006, 75)]
            add(look["look"], *p.piece({names[-1]}, -.0012, lip))
            if len(names) > 1:
                add("glass", *p.piece(set(names[:-1]), -.0016))
        elif c.kind == "pocket":
            depth, along = look["depth"], Vector(look["along"]).normalized() if look["along"] else None
            if look["rim"]:
                add(look["rim"][0], *p.piece({names[1]}, -.0010, [(.0008, .0008, 45), (.0012, .012, 90)]))
            add(look["wall"], *p.tunnel({names[0]}, .0012, depth, look["taper"], along, look["joins"]))
            if look["floor"]:
                add(look["floor"], *p.piece({names[0]}, -depth, along=along))
            if look["cover"]:
                add("cover", *p.piece({names[0]}, -.0012))

    def _lining(self):
        front, rear = self.body["cabin"]
        belt = min(k[2] for k in self.body["top"][5] if rear < k[0] < front)
        panes = [c.regions[-1] for c in self.cuts if c.kind == "pane"]
        if not panes:
            return
        glass = [r for c in self.cuts if c.kind == "pane" for r in c.regions[:-1]]
        rough = trim.Panels(self.skin, glass, 6.0, .010)
        rough.assign([r.name for r in glass])
        v, n, f = rough.piece({"paint"}, -.022, keep=lambda q: q.z > belt - .04 and rear - .15 < q.y < front + .15)
        count = len(f)
        order = {}
        for i, owner in rough.owner.items():
            if owner == "paint" and rough.kept(i):
                for k in rough.faces[i]:
                    order.setdefault(k, len(order))
        inner = {i for k, i in order.items() if not rough.touch[k]}
        trim.flange(v, n, f, [(0, 0, 90), (0, -.0195, 90)], 1, skipped=inner)
        self.add("dark", v, [-k for k in n], [k[::-1] for k in f[:count]], mirror=True)
        self.add("dark", v, n, f[count:], mirror=True)

    def _underside(self):
        inner = self.body.get("well", .47)
        near = lambda y: any(a.gap(y, self.skin.hem(y)[1] + .004) < .010 for a in self.arches)
        ys = [self.skin.edge_y[-1] - .001]
        while ys[-1] > self.skin.edge_y[0] + .02:
            ys.append(ys[-1] - .04)
        ys[-1] = self.skin.edge_y[0] + .001
        for y0, y1 in zip(ys[:-1], ys[1:]):
            if near(y0) != near(y1):
                a, b = y0, y1
                for _ in range(12):
                    m = (a + b) / 2
                    a, b = (m, b) if near(m) == near(y0) else (a, m)
                ys += [a, b]
        rows = []
        for y in sorted(ys, reverse=True):
            x, z = self.skin.hem(y)
            rows.append((min(x - .004, inner) if near(y) else max(.01, x - .004), y, z + .003))
        lean = [rows[0]]
        for a, b, c in zip(rows, rows[1:], rows[2:]):
            if abs(a[0] - 2 * b[0] + c[0]) > .002 or b[1] - lean[-1][1] < -.35:
                lean.append(b)
        rows = lean + [rows[-1]]
        for (a, y0, z0), (b, y1, z1) in zip(rows, rows[1:]):
            self.put("dark", [(-a, y0, z0), (a, y0, z0), (b, y1, z1), (-b, y1, z1)], [[0, 1, 2, 3]])
            self.put("dark", [(-a, y0, z0 + .002), (a, y0, z0 + .002), (b, y1, z1 + .002), (-b, y1, z1 + .002)], [[3, 2, 1, 0]])
        for a in self.arches:
            floor = self.skin.hem(a.hub[0])[1]
            low = [q for q in (math.radians(k * .5) for k in range(-160, 60)) if a.at(q, .024)[1] > floor - .003][0]
            angles = [low + (math.pi - 2 * low) * i / 28 for i in range(29)]
            verts, faces = [], []
            for q in angles:
                y, z = a.at(q, .024)
                z = max(z, floor + .001)
                hit = self.skin.on(trim.SIDE, a.at(q, .012))
                x = (hit[0].x if hit else self.skin.hem(y)[0]) - a.lip + .001
                spots = [inner + (x - inner) * k / 5 for k in range(6)] if z > a.hub[1] + a.radius * .8 else [inner] * 5 + [x]
                verts += [(s, y, self.under(s, y, z)) for s in spots] + [(x, *a.at(q, .001))]
            for i in range(28):
                k = 7 * i
                faces += [[k + j, k + j + 1, k + j + 8, k + j + 7] for j in range(6)]
            self.put("dark", verts, [f for f in ([v for n, v in enumerate(q) if verts[v] != verts[q[n - 1]]] for q in faces) if len(f) > 2], 40, mirror=True)
            wall = [w for p in verts[::7] for w in (p, (inner, p[1], floor + .001))]
            self.put("dark", wall, [[2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1] for i in range(28)], mirror=True)

    def _wheels(self):
        out = {}
        spec = self.design.WHEELS
        for i, (name, side) in enumerate((("WheelFrontL", -1), ("WheelFrontR", 1), ("WheelRearL", -1), ("WheelRearR", 1))):
            axle = i // 2
            a = self.arches[axle]
            style = {**spec, **spec.get(("front", "rear")[axle], {})}
            lip = min(self.skin.on(trim.SIDE, a.at(math.radians(q), .004))[0].x for q in (70, 90, 110))
            half = style["width"] / 2
            x = lip - style.get("poke", .005) - half
            out[name] = ((side * x, a.hub[0], a.hub[1]), wheels.wheel(style, a.hub[1], half, side, axle == 0))
        return out

    def build(self):
        self._skin()
        self._underside()
        self.design.dress(self)
        nodes = {}
        for look, shell in self.shells.items():
            if shell.f:
                nodes[mesh.NODES.get(look, "Trim_" + look)] = (mesh.LOOKS.get(look, look), shell)
        return nodes, self._wheels()
