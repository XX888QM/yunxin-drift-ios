import math

from mathutils import Vector

import trim


def _split(panels):
    P, N = panels.points, panels.normals
    tris, labels = [], []
    for f, l in zip(panels.faces, panels.labels):
        if len(f) == 4:
            a, b, c, d = f
            m = panels.skin.nearest((P[a] + P[b] + P[c] + P[d]) / 4)[1]
            pair = ((a, b, c), (a, c, d)), ((b, c, d), (b, d, a))
            first = (N[a] + N[c]).normalized().dot(m) >= (N[b] + N[d]).normalized().dot(m)
            good = lambda two: all((P[t[1]] - P[t[0]]).cross(P[t[2]] - P[t[0]]).dot(m) > 0 for t in two)
            two = pair[0 if first else 1]
            two = two if good(two) else pair[1 if first else 0]
        else:
            two = [(f[0], f[i], f[i + 1]) for i in range(1, len(f) - 1)]
        for t in two:
            if len(set(t)) == 3:
                tris.append(tuple(t))
                labels.append(l)
    return tris, labels


def lean(panels, limit, sag=.0004, line=.00010, passes=8):
    P, N, near = panels.points, panels.normals, panels.skin.nearest
    tris, labels = _split(panels)
    star, edge = {}, {}
    for i, t in enumerate(tris):
        for k in range(3):
            star.setdefault(t[k], set()).add(i)
            edge.setdefault((min(t[k], t[k - 1]), max(t[k], t[k - 1])), []).append(i)
    rim = {}
    for (a, b), ids in edge.items():
        if len(ids) != 2 or labels[ids[0]] != labels[ids[1]]:
            rim.setdefault(a, set()).add(b)
            rim.setdefault(b, set()).add(a)
    cosine, trail = {}, {}

    def allowed(v):
        if v not in cosine:
            cosine[v] = math.cos(math.radians(limit(*P[v])))
        return cosine[v]

    def fits(points, normals, bound):
        n = sum(normals, Vector())
        p = sum(points, Vector()) / len(points)
        q, m = near(p)
        return n.normalized().dot(m) >= bound and (q - p).length <= sag

    def attempt(a, b):
        around = {v for i in star[a] for v in tris[i]} - {a}
        shared = [i for i in star[a] if b in tris[i]]
        apex = {v for i in shared for v in tris[i]} - {a, b}
        if (around & ({v for i in star[b] for v in tris[i]} - {b, a})) != apex:
            return False
        c = None
        if a in rim:
            if len(rim[a]) != 2 or b not in rim[a]:
                return False
            c = next(v for v in rim[a] if v != b)
            if c in rim.get(b, ()):
                return False
            d = P[c] - P[b]
            gone = trail.get(frozenset((a, b)), []) + trail.get(frozenset((a, c)), []) + [P[a]]
            for q in gone:
                k = min(1, max(0, (q - P[b]).dot(d) / max(d.length_squared, 1e-12)))
                if (q - P[b] - d * k).length > line:
                    return False
            if (N[b] * (1 - k) + N[c] * k).normalized().dot(N[a]) < allowed(a):
                return False
        bound = allowed(a)
        fresh = []
        for i in star[a]:
            if i in shared:
                continue
            t = tuple(b if v == a else v for v in tris[i])
            u, w = P[t[1]] - P[t[0]], P[t[2]] - P[t[0]]
            x = u.cross(w)
            size = max(u.length_squared, w.length_squared, (P[t[2]] - P[t[1]]).length_squared)
            old = (P[tris[i][1]] - P[tris[i][0]]).cross(P[tris[i][2]] - P[tris[i][0]])
            if x.length < size * .035 or x.dot(old) <= 0 or x.normalized().dot(N[a]) < .85 * max(.2, old.normalized().dot(N[a]) if old.length > 1e-12 else .2):
                return False
            fresh.append((i, t))
        spokes = {v for _, t in fresh for v in t} - {b} - apex
        for v in spokes:
            if not fits((P[b], P[v]), (N[b], N[v]), bound):
                return False
        for _, t in fresh:
            if not fits([P[v] for v in t], [N[v] for v in t], bound):
                return False
        for i in shared:
            for v in tris[i]:
                star[v].discard(i)
            tris[i] = None
        for i, t in fresh:
            tris[i] = t
            star[b].add(i)
        del star[a]
        if a in rim:
            trail[frozenset((b, c))] = gone
            rim[b].discard(a)
            rim[b].add(c)
            rim[c].discard(a)
            rim[c].add(b)
            del rim[a]
        return True

    for turn in range(passes):
        locked, count = set(), 0
        todo = sorted(star, key=lambda v: (v * 7919) % 104729)
        for a in todo:
            if a not in star or a in locked:
                continue
            if a in rim and len(rim[a]) != 2:
                continue
            ring = {v for i in star[a] for v in tris[i]} - {a}
            options = sorted(rim[a] if a in rim else ring, key=lambda v: (P[v] - P[a]).length_squared)
            for b in options[:5]:
                if attempt(a, b):
                    locked |= ring
                    count += 1
                    break
        if count < len(star) * .01:
            break
    keep = [i for i, t in enumerate(tris) if t]
    pairs = {(min(tris[i][k], tris[i][k - 1]), max(tris[i][k], tris[i][k - 1])) for i in keep for k in range(3)}
    goal = {(a, b): near((P[a] + P[b]) / 2)[1] for a, b in pairs if N[a].dot(N[b]) > .97}
    for _ in range(3):
        push = {}
        for (a, b), m in goal.items():
            r = m - (N[a] + N[b]).normalized()
            for v in (a, b):
                total = push.setdefault(v, [Vector(), 0])
                total[0] += r
                total[1] += 1
        for v, (r, count) in push.items():
            n = N[v] + r * (.6 / count)
            if abs(P[v].x) < 1e-6:
                n.x = 0
            N[v] = n.normalized()
    panels.faces, panels.labels = [list(tris[i]) for i in keep], [labels[i] for i in keep]
    panels.touch = {}
    for f, names in zip(panels.faces, panels.labels):
        for v in f:
            panels.touch.setdefault(v, set()).update(names)


trim.tidy.__defaults__ = (True, .00005)
_init = trim.Panels.__init__


def _built(self, skin, regions, angle=.8, sag=.002):
    if callable(angle):
        _init(self, skin, regions, lambda x, y, z: angle(x, y, z) * .7, sag)
        lean(self, angle)
    else:
        _init(self, skin, regions, angle, sag)
        lean(self, lambda x, y, z: 14.0, .010, .0012, 4)


trim.Panels.__init__ = _built
