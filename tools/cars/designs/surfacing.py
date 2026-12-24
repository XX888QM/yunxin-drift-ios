import math

import numpy as np

import surface
import trim
from car import Car

CELLS = [(a, a + n) for n in (16, 8, 4, 2) for a in range(0, 16, n)]
SHIFT, COARSE = .006, math.radians(5)


def unit(v):
    return v / np.linalg.norm(v, axis=-1, keepdims=True)


def allowed(span, size, fine):
    return np.clip(span / np.maximum(size, 1e-6) * SHIFT, fine, max(COARSE, fine * 2))


def splits(co, no, fine, sag):
    marks = np.zeros(co.shape[:3], bool)
    marks[:, 0] = marks[:, -1] = True
    live = {(0, 16): np.ones((len(co), co.shape[2]), bool)}
    for a, b in CELLS:
        t = (np.arange(a + 1, b) - a)[None, :, None, None] / (b - a)
        limit = allowed(np.linalg.norm(no[:, b] - no[:, a], axis=-1), np.linalg.norm(co[:, b] - co[:, a], axis=-1), fine)[:, None]
        n = unit(no[:, a:a + 1] * (1 - t) + no[:, b:b + 1] * t)
        p = co[:, a:a + 1] * (1 - t) + co[:, b:b + 1] * t
        bad = ((np.linalg.norm(n - no[:, a + 1:b], axis=-1) > limit) | (np.linalg.norm(p - co[:, a + 1:b], axis=-1) > sag)).any(axis=1)
        on = live[(a, b)] & bad
        m = (a + b) // 2
        marks[:, m] |= on
        live[(a, m)] = live[(m, b)] = on
    return marks


def mesh(self, angle=.3, sag=.002):
    grids, k = self.grids, self.size
    fine = math.radians(angle)
    co, no = self.raw_co[grids], unit(self.raw_no[grids])
    marks = [splits(co, no, fine, sag), splits(co.swapaxes(1, 2), no.swapaxes(1, 2), fine, sag)]
    faces = []
    for g, grid in enumerate(grids):
        lines, snaps = [], {}
        for axis in (0, 1):
            for line in (0, k):
                snaps[(axis, line)] = np.flatnonzero(marks[axis][g][:, line])
            lines.append(np.flatnonzero(marks[axis][g].any(axis=1)).tolist())
        for _ in range(3):
            pick = np.ix_(*lines)
            n, p = no[g][pick], co[g][pick]
            twist = np.linalg.norm(n[:-1, :-1] + n[1:, 1:] - n[1:, :-1] - n[:-1, 1:], axis=-1) / 4
            limit = allowed(np.linalg.norm(n[1:, 1:] - n[:-1, :-1], axis=-1), np.linalg.norm(p[1:, 1:] - p[:-1, :-1], axis=-1), fine)
            rough = twist > limit
            if not rough.any():
                break
            for axis, hit in ((0, rough.any(axis=1)), (1, rough.any(axis=0))):
                old = lines[axis]
                lines[axis] = sorted(set(old) | {(a + b) // 2 for a, b, h in zip(old, old[1:], hit) if h})

        def at(i, j):
            if j in (0, k):
                s = snaps[(0, j)]
                i = int(s[np.abs(s - i).argmin()])
            if i in (0, k):
                s = snaps[(1, i)]
                j = int(s[np.abs(s - j).argmin()])
            return int(grid[i, j])

        for a, b in zip(lines[0], lines[0][1:]):
            for c, d in zip(lines[1], lines[1][1:]):
                ids = [at(a, c), at(a, d), at(b, d), at(b, c)]
                ids = [v for q, v in enumerate(ids) if v != ids[q - 1]]
                if len(set(ids)) > 2:
                    faces.append(ids)
    return faces


surface.Skin.mesh = mesh


def glazing(name, frame, poly, border=.014, pillars=(), split=.045, look="gloss", sink=.009, lift=.0025):
    cut = trim.pane(name, frame, poly, border, pillars, split, look)
    cut.look.update(sink=sink, lift=lift)
    return cut


plain = Car._treat


def treat(self, c, mirror, flip):
    if "sink" not in c.look:
        return plain(self, c, mirror, flip)
    p, names, lift, sink = self.panels, [r.name for r in c.regions], c.look["lift"], c.look["sink"]
    self.add(c.look["look"], *p.piece({names[-1]}, lift, [(.0012, .0008, 45), (.0018, lift + .006, 90)]), mirror=mirror)
    self.add("dark", *p.tunnel(set(names[:-1]), -lift, sink), mirror=mirror)
    self.add("glass", *p.piece(set(names[:-1]), -sink), mirror=mirror)


Car._treat = treat
