import hashlib
import math
import os
import re
import struct
import sys
import time
import zlib

import bpy
import numpy as np
import openvdb

SUN = np.array([-0.75, 0.42, 0.50])
SUN /= np.linalg.norm(SUN)


def fade(t):
    return t * t * t * (t * (t * 6 - 15) + 10)


def smooth(low, high, value):
    t = np.clip((value - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def scramble(x, y, z, seed):
    with np.errstate(over="ignore"):
        h = (x.astype(np.uint32) * np.uint32(374761393) + y.astype(np.uint32) * np.uint32(668265263)
             + z.astype(np.uint32) * np.uint32(2147483647 - 58317) + np.uint32(seed * 1274126177 & 0xFFFFFFFF))
        h = (h ^ (h >> np.uint32(13))) * np.uint32(1274126177)
        h = (h ^ (h >> np.uint32(16))) * np.uint32(2246822519)
        return ((h ^ (h >> np.uint32(13))) & np.uint32(0xFFFF)).astype(np.float32) / 65535


def lattice(axes, scale, seed):
    parts = []
    for axis, size in zip(axes, scale):
        place = np.asarray(axis, np.float64) / size
        base = np.floor(place).astype(np.int64)
        first = base.min()
        parts.append((base - first, fade((place - base)).astype(np.float32), np.arange(first, base.max() + 2)))
    gx, gy, gz = np.meshgrid(*[p[2] for p in parts], indexing="ij")
    value = scramble(gx, gy, gz, seed) * 2 - 1
    for index, (base, t, _) in enumerate(parts):
        shape = [1, 1, 1]
        shape[index] = -1
        t = t.reshape(shape)
        value = np.take(value, base, index) * (1 - t) + np.take(value, base + 1, index) * t
    return value


def noise2(x, z, scale, seed, octaves=3):
    total, weight = 0, 0.5
    for octave in range(octaves):
        px, pz = x / scale, z / scale
        fx, fz = np.floor(px), np.floor(pz)
        ix, iz = fx.astype(np.int64), fz.astype(np.int64)
        tx, tz = fade(px - fx), fade(pz - fz)
        still = np.zeros_like(ix)
        a, b = scramble(ix, still, iz, seed + octave), scramble(ix + 1, still, iz, seed + octave)
        c, d = scramble(ix, still, iz + 1, seed + octave), scramble(ix + 1, still, iz + 1, seed + octave)
        total = total + ((a + (b - a) * tx) * (1 - tz) + (c + (d - c) * tx) * tz) * 2 * weight - weight
        scale, weight = scale / 2.03, weight / 2
    return total


def cells(x, z, size, seed):
    ix, iz = np.floor(x / size).astype(np.int64), np.floor(z / size).astype(np.int64)
    near, far = np.full(x.shape, 1e9), np.full(x.shape, 1e9)
    tone, tilt = np.zeros(x.shape), np.zeros(x.shape)
    for dx in range(-1, 2):
        for dz in range(-1, 2):
            cx, cz = ix + dx, iz + dz
            still = np.zeros_like(cx)
            px = (cx + 0.12 + 0.76 * scramble(cx, still, cz, seed)) * size
            pz = (cz + 0.12 + 0.76 * scramble(cx, still, cz, seed + 1)) * size
            gap = np.hypot(px - x, pz - z)
            closer = gap < near
            far = np.where(closer, near, np.minimum(far, gap))
            tone = np.where(closer, scramble(cx, still, cz, seed + 2), tone)
            turn = scramble(cx, still, cz, seed + 3) * 2 * math.pi
            tilt = np.where(closer, (x - px) * np.cos(turn) + (z - pz) * np.sin(turn), tilt)
            near = np.where(closer, gap, near)
    return tone * 2 - 1, (far - near) / 2, tilt / size


def noise3(x, y, z, scale, seed):
    px, py, pz = x / scale, y / scale, z / scale
    ix, iy, iz = (np.floor(v).astype(np.int64) for v in (px, py, pz))
    tx, ty, tz = fade(px - ix), fade(py - iy), fade(pz - iz)
    total = 0
    for a in (0, 1):
        for b in (0, 1):
            for c in (0, 1):
                corner = scramble(*np.broadcast_arrays(ix + a, iy + b, iz + c), seed)
                total = total + corner * (tx if a else 1 - tx) * (ty if b else 1 - ty) * (tz if c else 1 - tz)
    return total * 2 - 1


class Lane:
    def __init__(self, path, name="Desert canyon"):
        text = open(path, encoding="utf8").read()
        body = text[text.index('name: "%s"' % name):]
        body = body[body.index("controls: [") + 11:body.index("\n        ])")]
        c = np.array([[float(v) for v in row] for row in re.findall(r"\[(-?[\d.]+), (-?[\d.]+), (-?[\d.]+)\]", body)])
        n = len(c)
        after, before = np.roll(c, -1, 0), np.roll(c, 1, 0)
        span = np.linalg.norm((after - c)[:, :2], axis=1)
        last = np.roll(span, 1)
        tangent = ((c - before) / last[:, None] * span[:, None] + (after - c) / span[:, None] * last[:, None]) / (last + span)[:, None]
        points = []
        for i in range(n):
            j = (i + 1) % n
            t = np.arange(40)[:, None] / 40
            p1, p2, m1, m2 = c[i], c[j], tangent[i] * span[i], tangent[j] * span[i]
            points.append(p1 * (2 * t**3 - 3 * t**2 + 1) + m1 * (t**3 - 2 * t**2 + t) + p2 * (3 * t**2 - 2 * t**3) + m2 * (t**3 - t**2))
        p = np.vstack(points + [points[0][:1]])
        d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p[:, :2], axis=0), axis=1))])
        self.length = d[-1]
        self.count = int(round(self.length))
        s = np.arange(self.count) * self.length / self.count
        self.along = s
        self.x, self.z, self.height = (np.interp(s, d, p[:, k]) for k in range(3))
        fx, fz = np.roll(self.x, -2) - np.roll(self.x, 2), np.roll(self.z, -2) - np.roll(self.z, 2)
        size = np.hypot(fx, fz)
        self.fx, self.fz = fx / size, fz / size

    def locate(self, x, z):
        shape = np.shape(x)
        x, z = np.ravel(x), np.ravel(z)
        best = np.empty(len(x), np.int64)
        for start in range(0, len(x), 40000):
            part = slice(start, start + 40000)
            best[part] = np.argmin((x[part, None] - self.x[None]) ** 2 + (z[part, None] - self.z[None]) ** 2, axis=1)
        dx, dz = x - self.x[best], z - self.z[best]
        travel = dx * self.fx[best] + dz * self.fz[best]
        lateral = dx * self.fz[best] - dz * self.fx[best]
        gap = np.hypot(dx, dz)
        near = np.abs(travel) < 1.5
        distance = np.where(near, np.abs(lateral), gap)
        lateral = np.where(lateral < 0, -distance, distance)
        return (self.along[best] + np.where(near, travel, 0)).reshape(shape), lateral.reshape(shape), distance.reshape(shape), self.height[best].reshape(shape)

    def point(self, along, lateral=0.0):
        i = int(round((along % self.length) / self.length * self.count)) % self.count
        return np.array([self.x[i] + self.fz[i] * lateral, self.z[i] - self.fx[i] * lateral])

    def yaw(self, along):
        i = int(round((along % self.length) / self.length * self.count)) % self.count
        return math.atan2(self.fx[i], self.fz[i])


BEDS = []
SETBACK = None
BED_LOW, BED_STEP = -30.0, 0.05


def lay_beds():
    global SETBACK
    rng = np.random.default_rng(20)
    y, total = BED_LOW, 0.0
    level = np.arange(BED_LOW, 130, BED_STEP)
    SETBACK = {"back": np.zeros(len(level)), "total": np.zeros(len(level)), "group": np.zeros(len(level), np.int64), "tone": np.zeros(len(level))}
    group = 0
    while y < 130:
        massive = len(BEDS) % 2 == 0
        thick = rng.uniform(3.2, 8.5) if massive else rng.uniform(0.7, 2.4)
        BEDS.append((y, thick, massive))
        inside = (level >= y) & (level < y + thick)
        t = (level[inside] - y) / thick
        if massive:
            SETBACK["back"][inside] = 0.55 * np.clip((t - 0.72) / 0.28, 0, 1) ** 2.2 + 0.18 * np.clip((0.12 - t) / 0.12, 0, 1)
            SETBACK["total"][inside] = total + 0.04 * thick * t
            total += 0.04 * thick
            group += 1
        else:
            SETBACK["back"][inside] = rng.uniform(0.35, 1.15) * np.sin(math.pi * np.clip(t * 1.05, 0, 1)) ** 0.7
            SETBACK["total"][inside] = total + 0.45 * thick * t
            total += 0.45 * thick
        SETBACK["group"][inside] = group
        SETBACK["tone"][inside] = rng.uniform(-1, 1)
        y += thick


def beds(kind, y):
    index = np.clip(((y - BED_LOW) / BED_STEP).astype(np.int64), 0, len(SETBACK[kind]) - 1)
    return SETBACK[kind][index]


def warp(x, z):
    return x * 0.006 - z * 0.004 + noise2(x, z, 130, 7, 2) * 5.0


class Terrain:
    step = 2.5

    def __init__(self, lane):
        self.lane = lane
        reach = 285
        self.low = np.array([lane.x.min() - reach, lane.z.min() - reach])
        size = np.array([lane.x.max() + reach, lane.z.max() + reach]) - self.low
        self.nx, self.nz = (int(v) for v in np.ceil(size / self.step) + 1)
        x = self.low[0] + np.arange(self.nx) * self.step
        z = self.low[1] + np.arange(self.nz) * self.step
        self.x, self.z = np.meshgrid(x, z, indexing="ij")
        self.along, self.lateral, self.distance, _ = lane.locate(self.x, self.z)
        level = np.zeros(self.x.shape)
        px, pz, ph = lane.x[::5], lane.z[::5], lane.height[::5]
        flat_x, flat_z = self.x.ravel(), self.z.ravel()
        out = np.empty(len(flat_x))
        for start in range(0, len(flat_x), 60000):
            part = slice(start, start + 60000)
            near = 1 / ((flat_x[part, None] - px) ** 2 + (flat_z[part, None] - pz) ** 2 + 9)
            weight = near ** 3
            out[part] = (weight * ph).sum(1) / weight.sum(1)
        self.level = out.reshape(self.x.shape) - 0.3
        self.height = self.level.copy()

    def sample(self, grid, x, z):
        px, pz = (x - self.low[0]) / self.step, (z - self.low[1]) / self.step
        ix, iz = np.clip(px.astype(np.int64), 0, self.nx - 2), np.clip(pz.astype(np.int64), 0, self.nz - 2)
        tx, tz = np.clip(px - ix, 0, 1), np.clip(pz - iz, 0, 1)
        return (grid[ix, iz] * (1 - tx) + grid[ix + 1, iz] * tx) * (1 - tz) + (grid[ix, iz + 1] * (1 - tx) + grid[ix + 1, iz + 1] * tx) * tz

    def at(self, x, z):
        x, z = np.asarray(x, float), np.asarray(z, float)
        inside = (x > self.low[0]) & (z > self.low[1]) & (x < self.low[0] + (self.nx - 1) * self.step) & (z < self.low[1] + (self.nz - 1) * self.step)
        return np.where(inside, self.sample(self.height, x, z), -0.3)


def window(s, start, end, ramp):
    return smooth(start, start + ramp, s) * (1 - smooth(end - ramp, end, s))


def curve(s, keys):
    keys = np.array(keys, float)
    at = np.interp(s, keys[:, 0], np.arange(len(keys)))
    base = np.clip(np.floor(at).astype(np.int64), 0, len(keys) - 2)
    t = at - base
    t = t * t * (3 - 2 * t)
    return keys[base, 1] * (1 - t) + keys[base + 1, 1] * t


class Body:
    voxel = 0.5
    faces = 5.0
    joint = 8.5
    rough = 1.0
    fine = 1.0
    ledge = 1.0
    shuffle = 0.45
    apron = 0.0
    deep = 5.0
    stout = 0.0

    def reach(self, height):
        return 7 + height * self.apron * 1.7

    def box(self):
        raise NotImplementedError

    def shape(self, x, z):
        raise NotImplementedError

    def carve(self, density, x, y, z):
        return density

    def budget(self):
        return 4000

    def bed(self, x, y, z):
        return y + warp(x, z)


class Wall(Body):
    stout = 2.4

    def __init__(self, lane, side, keys, **settings):
        self.lane, self.side, self.keys = lane, side, np.array(keys, float)
        self.start, self.end = self.keys[0, 0], self.keys[-1, 0]
        self.cuts = settings.pop("cuts", [])
        self.__dict__.update(settings)

    def box(self):
        s = np.arange(self.start, self.end + 1, 2)
        more = self.reach(self.keys[:, 2].max()) - 7
        near = curve(s, self.keys[:, [0, 1]]) - 3 - more
        far = near + curve(s, self.keys[:, [0, 3]]) + 5 + 2 * more
        p = np.array([self.lane.point(a, self.side * o) for a, o in zip(np.concatenate([s, s]), np.concatenate([near, far]))])
        return p.min(0) - 2, p.max(0) + 2

    def budget(self):
        s = np.arange(self.start, self.end)
        return self.faces * curve(s, self.keys[:, [0, 2]]).sum()

    def shape(self, x, z):
        s, lateral, _, road = self.lane.locate(x, z)
        half = self.lane.length / 2
        middle = (self.start + self.end) / 2
        s = middle + (s - middle + half) % self.lane.length - half
        u = lateral * self.side - curve(s, self.keys[:, [0, 1]])
        thick = curve(s, self.keys[:, [0, 3]])
        ends = np.minimum(s - self.start, self.end - s) * 1.0
        inside = np.minimum(np.minimum(u, thick - u), ends)
        inside = np.where(lateral * self.side > 0, inside, -50)
        return inside, road + curve(s, self.keys[:, [0, 2]])

    def carve(self, density, x, y, z):
        for cut in self.cuts:
            density = cut(self.lane, density, x, y, z)
        return density


class Butte(Body):
    def __init__(self, x, z, size, height, turn=0.0, base=0.0, **settings):
        self.x0, self.z0, self.size, self.height0, self.turn, self.base = x, z, size, height, turn, base
        self.power = 2.6
        self.__dict__.update(settings)

    def budget(self):
        return self.faces * math.pi * sum(self.size) * self.height0

    def box(self):
        reach = max(self.size) * 1.15 + self.reach(self.height0) - 3
        return np.array([self.x0 - reach, self.z0 - reach]), np.array([self.x0 + reach, self.z0 + reach])

    def shape(self, x, z):
        c, s = math.cos(self.turn), math.sin(self.turn)
        dx, dz = x - self.x0, z - self.z0
        u, v = (dx * c + dz * s) / self.size[0], (-dx * s + dz * c) / self.size[1]
        r = (np.abs(u) ** self.power + np.abs(v) ** self.power) ** (1 / self.power)
        lean = np.hypot(np.abs(u) ** (self.power - 1) / self.size[0], np.abs(v) ** (self.power - 1) / self.size[1]) * np.maximum(r, 0.05) ** (1 - self.power)
        top = np.full(x.shape, self.base + self.height0)
        if getattr(self, "window", False):
            top = top - 7 * np.clip(np.abs(u - 0.1), 0, 1.3) ** 2.2
        return (1 - r) / np.maximum(lean, 1 / max(self.size)), top

    def carve(self, density, x, y, z):
        if not getattr(self, "window", False):
            return density
        u = (x - self.x0) * math.cos(self.turn) + (z - self.z0) * math.sin(self.turn)
        rise = np.maximum(0, y - self.base + 2) / (self.height0 * 0.62 + 2)
        hole = (np.sqrt((np.abs(u - 1.2) / (self.size[0] * 0.40)) ** 2.2 + rise ** 2.2) - 1) * self.size[0] * 0.40
        chip = (noise3(x, y * 1.6, z, 3.4, 53) + 1) * 0.5 + (noise3(x, y * 2.2, z, 1.5, 54) + 1) * 0.2
        return np.minimum(density, hole - chip)


SHAPES = [
    (1.0, [(0.0, 1.95), (0.06, 1.50), (0.15, 1.12), (0.33, 0.88), (0.50, 0.66), (0.62, 0.56), (0.69, 0.96), (0.74, 1.26), (0.86, 1.22), (0.96, 0.82), (1.04, 0.30)]),
    (0.9, [(0.0, 2.00), (0.07, 1.46), (0.19, 1.08), (0.31, 0.98), (0.36, 0.80), (0.49, 0.76), (0.55, 0.90), (0.62, 0.60), (0.76, 0.53), (0.80, 0.70), (0.89, 0.55), (1.04, 0.14)]),
    (0.95, [(0.0, 1.90), (0.07, 1.40), (0.18, 1.06), (0.29, 1.12), (0.36, 0.74), (0.44, 1.02), (0.55, 1.04), (0.62, 0.62), (0.70, 0.94), (0.83, 0.90), (0.94, 0.60), (1.04, 0.22)]),
    (0.5, [(0.0, 2.05), (0.08, 1.62), (0.24, 1.38), (0.48, 1.30), (0.57, 1.08), (0.65, 1.34), (0.84, 1.28), (0.97, 1.0), (1.04, 0.62)]),
    (0.9, [(0.0, 2.45), (0.10, 1.90), (0.29, 1.34), (0.53, 0.86), (0.70, 0.50), (0.75, 0.68), (0.87, 0.62), (0.96, 0.42), (1.04, 0.12)]),
]


class Hoodoo(Body):
    voxel = 0.32
    joint = 3.4
    rough = 0.30
    fine = 1.0
    ledge = 1.7
    deep = 2.5

    def __init__(self, x, z, radius, height, seed, base):
        self.x0, self.z0, self.radius, self.height0, self.base = x, z, radius, height, base
        rng = np.random.default_rng(seed)
        squash, shape = SHAPES[seed * 3 % len(SHAPES)]
        self.keys = [(-0.6, 3.6)] + [(t, r * (1 if t == 0 else rng.uniform(0.90, 1.12))) for t, r in shape] + [(1.08, -1.0)]
        self.lean = rng.uniform(-0.8, 0.8, 2)
        self.squash = squash * rng.uniform(0.85, 1.05)
        self.turn = rng.uniform(0, 3)
        self.packed = rng.uniform(1.7, 2.6)
        self.start = rng.uniform(4, 60)
        self.tilt = rng.uniform(-0.22, 0.22, 2)

    def bed(self, x, y, z):
        return (y - self.base) * self.packed + self.start + (x - self.x0) * self.tilt[0] + (z - self.z0) * self.tilt[1] + noise2(x, z, 2.6, 19, 2) * 1.5

    def budget(self):
        return 480 + self.radius * self.height0 * 30

    def box(self):
        reach = self.radius * 2.9 + 2
        return np.array([self.x0 - reach, self.z0 - reach]), np.array([self.x0 + reach, self.z0 + reach])

    def shape(self, x, z):
        return np.zeros(x.shape), np.full(x.shape, self.base + self.height0)

    def carve(self, density, x, y, z):
        t = (y - self.base) / self.height0
        dx, dz = x - self.x0 - self.lean[0] * t, z - self.z0 - self.lean[1] * t
        c, s = math.cos(self.turn), math.sin(self.turn)
        u, v = np.abs(dx * c + dz * s), np.abs((-dx * s + dz * c) / self.squash)
        gap = (u ** 2.5 + v ** 2.5) ** (1 / 2.5) + noise3(x, y * 1.5, z, self.radius * 0.8, 61) * self.radius * 0.19
        return density + curve(t, self.keys) * self.radius - gap


def tunnel(along, half, wide, tall, bend=0.0):
    def cut(lane, density, x, y, z):
        s, lateral, _, road = lane.locate(x[:, 0], z[:, 0])
        s, lateral, road = s[:, None], lateral[:, None], road[:, None]
        lift = tall * (1 + 0.16 * np.sin(lateral * 0.16 + 0.9))
        rise = np.maximum(0, y - road + 3) / (lift + 3)
        across = np.abs(lateral + bend) / (wide + 0.13 * (s - along))
        hole = ((across ** 2.3 + rise ** 2.0) ** 0.5 - 1) * min(wide, tall)
        chip = (noise3(x, y * 1.7, z, 4.2, 51) + 1) * 0.75 + (noise3(x, y * 2.2, z, 1.7, 52) + 1) * 0.28
        return np.minimum(density, hole - chip)
    return cut


def cave(along, lateral, rise, size):
    def cut(lane, density, x, y, z):
        px, pz = lane.point(along, lateral)
        i = int(round(along))
        yaw = lane.yaw(along)
        c, s = math.cos(yaw), math.sin(yaw)
        dx, dz = x - px, z - pz
        f, r = dx * s + dz * c, dx * c - dz * s
        level = lane.height[i % lane.count] + rise
        gap = np.sqrt((f / size[0]) ** 2 + (r / size[2]) ** 2 + ((y - level) / size[1]) ** 2)
        return np.minimum(density, (gap - 1) * min(size))
    return cut


LANE = None


def flood(seed, room, steps):
    seed = seed & room
    for _ in range(steps):
        grown = seed.copy()
        for axis in range(3):
            front, back = [slice(None)] * 3, [slice(None)] * 3
            front[axis], back[axis] = slice(1, None), slice(None, -1)
            grown[tuple(front)] |= seed[tuple(back)]
            grown[tuple(back)] |= seed[tuple(front)]
        grown &= room
        if np.array_equal(grown, seed):
            break
        seed = grown
    return seed


def tidy(density):
    solid = density > 0
    deep = np.zeros_like(solid)
    level = density > min(3.0, density.max() * 0.55)
    deep[:, 1:-1] = level[:, 1:-1]
    kept_rock = flood(deep, solid, 26)
    density = np.where(solid & ~kept_rock, -0.35, density)
    air = density <= 0
    shell = np.zeros_like(air)
    shell[0], shell[-1], shell[:, -1], shell[:, :, 0], shell[:, :, -1] = True, True, True, True, True
    shell |= density < -2.5
    open_air = flood(shell, air, 40)
    return np.where(air & ~open_air, 0.35, density)


def fill(body, xs, ys, zs, x, z, inside, top, floor):
    axes = (xs, ys, zs)
    bed = body.bed(x[:, None, :], ys[None, :, None], z[:, None, :])
    scale = body.rough
    start = beds("total", body.bed(x, floor, z))
    vary = np.clip(lattice(axes, (15, 5.5, 15), 17) * 0.75 + 0.5, 0, 1)
    offset = beds("back", bed) * min(1.0, scale * 1.1) * (0.12 + 0.95 * vary) * body.ledge + np.clip(beds("total", bed) - start[:, None, :], 0, None) * min(1.0, scale * 1.2)
    offset = offset + ((lattice(axes, (27, 90, 27), 11) + 1) * 2.6 + (lattice(axes, (12, 44, 12), 12) + 1) * 1.1) * scale
    group = beds("group", bed)
    height = np.maximum(4, top - floor)
    if body.apron > 0:
        up = (ys[None, :, None] - floor[:, None, :]) / (height[:, None, :] * body.apron)
        gully = 0.78 + 0.34 * noise2(x, z, body.joint * 1.7, 57, 3)
        offset = offset - np.clip(1 - up, 0, 1.4) ** 1.25 * (height * body.apron * 1.35 * gully)[:, None, :]
        step_in = smooth(0.60, 0.70, (ys[None, :, None] - floor[:, None, :]) / height[:, None, :] + (noise2(x, z, 40, 58, 2) * 0.16)[:, None, :])
        offset = offset + step_in * (height * 0.09)[:, None, :]
    layers = [cells(x + 1.3 * noise2(x, z, 5, 90 + k, 2), z + 1.3 * noise2(x, z, 5, 95 + k, 2), body.joint * (1 + 0.35 * k), 31 + 7 * k) for k in range(3)]
    pick = group % 3
    for k, (tone, edge, tilt) in enumerate(layers):
        step = (tone + 1) * 0.95 * scale + (tilt + 0.5) * 2.6 * scale + 1.3 * scale * np.clip(1 - edge / (0.7 * max(1, scale)), 0, 1) ** 1.2
        if k == 0:
            offset = offset + step[:, None, :] * (1 - body.shuffle)
        offset = np.where(pick == k, offset + step[:, None, :] * body.shuffle, offset)
    offset = offset + ((lattice(axes, (4.6, 1.15, 4.6), 13) + 1) * 0.42 + (lattice(axes, (2.1, 0.9, 2.1), 14) + 1) * 0.15) * body.fine
    density = inside[:, None, :] + 4.0 * scale - offset
    crown = top + noise2(x, z, 26, 41, 2) * 6.0 * scale + layers[1][0] * 1.4 * scale + noise2(x, z, 5, 43, 2) * 1.0 * scale
    cap = (crown[:, None, :] - ys[None, :, None]) * 0.9
    k = 1.6 * min(1, scale + 0.2)
    h = np.clip(0.5 + 0.5 * (cap - density) / k, 0, 1)
    density = cap + (density - cap) * h - k * h * (1 - h)
    flat = density.transpose(0, 2, 1).reshape(-1, len(ys))
    flat = body.carve(flat, x.ravel()[:, None], ys[None, :], z.ravel()[:, None])
    density = flat.reshape(len(xs), len(zs), len(ys)).transpose(0, 2, 1).astype(np.float32)
    clear = LANE.locate(x, z)[2]
    guard = np.where(clear < 40, clear - 10.6, 99.0)
    if not isinstance(body, Span):
        density = np.minimum(density, guard[:, None, :])
    return density


def spread(mask, steps):
    for step in range(steps):
        grown = mask.copy()
        for axis in range(3):
            source = grown if step % 2 else mask
            front, back = [slice(None)] * 3, [slice(None)] * 3
            front[axis], back[axis] = slice(1, None), slice(None, -1)
            wider = source.copy()
            wider[tuple(front)] |= source[tuple(back)]
            wider[tuple(back)] |= source[tuple(front)]
            grown |= wider
        mask = grown
    return mask


def stout(density, size, thickness):
    steps = max(1, int(round(thickness / 2 / size)))
    solid = density > 0
    core = ~spread(~solid, steps)
    lost = solid & ~spread(core, steps + 1)
    if not lost.any():
        return density
    softened = np.where(lost, -0.5, density)
    for axis in range(3):
        padded = np.concatenate([softened.take([0], axis), softened, softened.take([-1], axis)], axis)
        count = softened.shape[axis]
        softened = (padded.take(range(count), axis) + 2 * padded.take(range(1, count + 1), axis) + padded.take(range(2, count + 2), axis)) / 4
    return np.where(spread(lost, 2), np.minimum(softened, np.where(lost, -0.05, 4)), density)


def build(body, ground):
    low, high = body.box()
    size = body.voxel
    xs = np.arange(math.floor(low[0] / size), math.ceil(high[0] / size) + 1) * size
    zs = np.arange(math.floor(low[1] / size), math.ceil(high[1] / size) + 1) * size
    x, z = np.meshgrid(xs, zs, indexing="ij")
    inside, top = body.shape(x, z)
    floor = ground.at(x, z)
    edge_reach = body.reach(max(4.0, float((top - floor).max())))
    wanted = inside > -edge_reach
    if not wanted.any():
        return None
    y0 = floor[wanted].min() - body.deep
    y1 = top[inside > -1].max() + 7 if (inside > -1).any() else top.max() + 7
    ys = np.arange(math.floor(y0 / size), math.ceil(y1 / size) + 1) * size
    density = np.full((len(xs), len(ys), len(zs)), -4.0, np.float32)
    for i in range(0, len(xs), 72):
        for j in range(0, len(zs), 72):
            part = (slice(i, i + 72), slice(j, j + 72))
            if (inside[part] > -edge_reach).any():
                density[i:i + 72, :, j:j + 72] = np.clip(fill(body, xs[part[0]], ys, zs[part[1]], x[part], z[part], inside[part], top[part], floor[part]), -4, 4)
    density = tidy(density)
    if body.stout:
        density = tidy(stout(density, size, body.stout))
    for axis in range(3):
        edge = [slice(None)] * 3
        for end in (0, -1):
            edge[axis] = end
            density[tuple(edge)] = np.minimum(density[tuple(edge)], -0.3)
    grid = openvdb.FloatGrid(4.0)
    grid.copyFromArray(np.clip(-density, -4, 4))
    grid.transform = openvdb.createLinearTransform([[size, 0, 0, 0], [0, size, 0, 0], [0, 0, size, 0], [xs[0], ys[0], zs[0], 1]])
    points, quads = grid.convertToQuads(isovalue=0.0)
    if len(quads) == 0:
        return None
    return simplify(points, quads, min(0.6, body.budget() / (len(quads) * 2)), ground)


def kept(body, ground, store):
    if not store:
        return build(body, ground)
    values = {k: v.tolist() if isinstance(v, np.ndarray) else v for k, v in body.__dict__.items() if k not in ("lane", "cuts")}
    cuts = [[c.cell_contents for c in cut.__closure__] for cut in getattr(body, "cuts", [])]
    code = open(__file__).read().split("def program(")[0]
    name = hashlib.sha1((type(body).__name__ + repr(sorted(values.items())) + repr(cuts) + code).encode()).hexdigest()[:16]
    path = "%s/%s.npz" % (store, name)
    if os.path.exists(path):
        found = np.load(path)
        return (found["p"], found["t"]) if len(found["t"]) else None
    start = time.time()
    made = build(body, ground)
    p, t = made if made is not None else (np.zeros((0, 3)), np.zeros((0, 3), int))
    np.savez(path + ".tmp.npz", p=p, t=t)
    os.replace(path + ".tmp.npz", path)
    print(type(body).__name__, getattr(body, "start", ""), len(t), round(time.time() - start, 1), flush=True)
    return made


def simplify(points, quads, ratio, ground=None):
    mesh = bpy.data.meshes.new("raw")
    mesh.vertices.add(len(points))
    mesh.vertices.foreach_set("co", np.asarray(points, np.float32).ravel())
    count = len(quads)
    mesh.loops.add(count * 4)
    mesh.loops.foreach_set("vertex_index", np.asarray(quads, np.int32).ravel())
    mesh.polygons.add(count)
    mesh.polygons.foreach_set("loop_start", np.arange(count, dtype=np.int32) * 4)
    mesh.update(calc_edges=True)
    node = bpy.data.objects.new("raw", mesh)
    bpy.context.collection.objects.link(node)
    reduce = node.modifiers.new("reduce", "DECIMATE")
    reduce.ratio = ratio
    reduce.use_collapse_triangulate = True
    done = node.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    p = np.empty(len(done.vertices) * 3, np.float32)
    done.vertices.foreach_get("co", p)
    done.calc_loop_triangles()
    t = np.empty(len(done.loop_triangles) * 3, np.int32)
    done.loop_triangles.foreach_get("vertices", t)
    bpy.data.objects.remove(node)
    bpy.data.meshes.remove(mesh)
    p, t = p.reshape(-1, 3), t.reshape(-1, 3)
    t = outward(p, t)
    if ground is not None:
        level = ground.at(p[:, 0], p[:, 2])
        t = whole(p, t[~(p[:, 1] < level - 1.6)[t].all(1)], level)
    return compact(p, t)


def whole(p, t, level):
    label = np.arange(len(p))
    while True:
        low = label[t].min(1)
        fresh = label.copy()
        for k in range(3):
            np.minimum.at(fresh, t[:, k], low)
        fresh = fresh[fresh]
        if np.array_equal(fresh, label):
            break
        label = fresh
    owner = label[t[:, 0]]
    names, counts = np.unique(owner, return_counts=True)
    low = np.full(len(p), np.inf)
    np.minimum.at(low, label, p[:, 1] - level)
    return t[np.isin(owner, names[(counts >= max(40, counts.max() * 0.12)) & (low[names] < 0.4)])]


def outward(p, t):
    a, b, c = (p[t[:, k]].astype(np.float64) - p.mean(0) for k in range(3))
    return t if (a * np.cross(b, c)).sum() > 0 else t[:, ::-1]


def compact(p, t):
    used = np.unique(t)
    slot = np.zeros(len(p), np.int64)
    slot[used] = np.arange(len(used))
    return p[used], slot[t]


def normals(p, t):
    a, b, c = p[t[:, 0]], p[t[:, 1]], p[t[:, 2]]
    n = np.cross(b - a, c - a)
    out = np.zeros_like(p)
    for k in range(3):
        np.add.at(out, t[:, k], n)
    return out / np.maximum(1e-9, np.linalg.norm(out, axis=1))[:, None]


def boulder(seed, faces_wanted):
    rng = np.random.default_rng(seed)
    size = 26 if faces_wanted > 60 else 14
    a = np.linspace(-1.35, 1.35, size)
    x, y, z = np.meshgrid(a, a, a, indexing="ij")
    p = np.stack([x, y * rng.uniform(1.15, 1.5), z * rng.uniform(0.95, 1.3)], -1)
    density = np.full(x.shape, 9.0)
    faces = [np.array([0, 1, 0.0]), np.array([0, -1, 0.0])] + [np.array([math.cos(k), rng.uniform(-0.25, 0.4), math.sin(k)]) for k in np.arange(6) * 1.05 + rng.uniform(-0.3, 0.3, 6)]
    faces += [rng.normal(size=3) for _ in range(4)]
    for n in faces:
        n = n / np.linalg.norm(n)
        gap = rng.uniform(0.72, 1.0) - p @ n
        k = 0.12
        h = np.clip(0.5 + 0.5 * (gap - density) / k, 0, 1)
        density = gap + (density - gap) * h - k * h * (1 - h)
    axes = (a * 1.0 + seed * 9, a * 1.0, a * 1.0)
    density = density - lattice(axes, (0.8, 0.5, 0.8), seed) * 0.10 - lattice(axes, (0.34, 0.13, 0.34), seed + 1) * 0.055
    grid = openvdb.FloatGrid(1.0)
    grid.copyFromArray((-density).astype(np.float32))
    step = a[1] - a[0]
    grid.transform = openvdb.createLinearTransform([[step, 0, 0, 0], [0, step, 0, 0], [0, 0, step, 0], [a[0], a[0], a[0], 1]])
    points, quads = grid.convertToQuads(isovalue=0.0)
    return simplify(points, quads, faces_wanted / (len(quads) * 2))


def turned(p, yaw, tilt, roll):
    cy, sy, ct, st, cr, sr = math.cos(yaw), math.sin(yaw), math.cos(tilt), math.sin(tilt), math.cos(roll), math.sin(roll)
    m = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]) @ np.array([[1, 0, 0], [0, ct, -st], [0, st, ct]]) @ np.array([[cr, -sr, 0], [sr, cr, 0], [0, 0, 1]])
    return p @ m.T


def program(lane, ground):
    bodies = []

    def wall(side, keys, **settings):
        bodies.append(Wall(lane, side, keys, **settings))

    def butte(along, lateral, size, height, turn=0.0, **settings):
        x, z = lane.point(along, lateral)
        base = float(ground.at(x, z))
        bodies.append(Butte(x, z, size, height, turn, base, **settings))

    def spires(points, seed):
        for index, (along, lateral, radius, height) in enumerate(points):
            x, z = lane.point(along, lateral)
            bodies.append(Hoodoo(x, z, radius, height, seed + index, float(ground.at(x, z))))

    far = dict(voxel=0.85, faces=1.7, joint=9.0, ledge=0.5, shuffle=0.2, apron=0.24)
    wall(1, [(-150, 62, 12, 30), (-90, 52, 19, 34), (-20, 46, 22, 36), (40, 50, 17, 34), (90, 40, 24, 36), (150, 44, 20, 34), (205, 58, 10, 26)], **far)
    butte(286, 46, (24, 19), 40, 0.5, voxel=0.7, faces=2.4, ledge=0.5, shuffle=0.2, apron=0.2)
    wall(1, [(322, 24, 6, 16), (350, 15.5, 16, 26), (395, 12.6, 25, 30), (440, 12.2, 24, 30), (478, 14.5, 19, 27), (512, 19, 26, 30), (560, 25, 30, 32), (610, 29, 34, 34), (650, 24, 27, 30), (690, 26, 14, 24), (712, 34, 5, 14)],
         cuts=[cave(604, 30, 6.5, (26, 9.5, 11))])
    wall(-1, [(336, 22, 5, 14), (362, 13.2, 15, 22), (400, 11.9, 22, 24), (430, 12.4, 18, 24), (458, 15, 13, 20), (482, 24, 5, 12)])
    bodies.append(Span(lane, 414, 11, 27, 13.2, 11.5))
    wall(1, [(706, 96, 8, 12), (740, 86, 22, 20), (790, 82, 30, 28), (840, 88, 26, 24), (878, 98, 9, 12)], **far)
    butte(884, 62, (30, 22), 33, 0.9, voxel=0.7, faces=2.0, ledge=0.5, shuffle=0.2, apron=0.2)
    butte(938, 58, (17, 23), 25, 0.3, voxel=0.7, faces=2.4, ledge=0.5, shuffle=0.2, apron=0.2)
    wall(-1, [(978, 26, 3, 10), (1004, 16, 8, 16), (1040, 14, 12, 20), (1078, 15.5, 9, 18), (1108, 24, 3, 10)], fine=1.25)
    spires([(1132, 17.5, 2.4, 6.5), (1141, 21, 2.9, 9.5), (1150, 28, 3.6, 12), (1160, 18, 2.1, 5.5), (1166, 24, 3.1, 8.5), (1178, 19, 2.6, 8), (1184, 32, 3.8, 13), (1192, 22, 2.3, 6), (1152, 42, 3.4, 11), (1170, 40, 3.9, 10),
            (1202, -18, 2.6, 8.5), (1209, -26, 3.4, 11), (1219, -18.5, 2.2, 6), (1226, -31, 4.0, 13.5), (1234, -20, 2.8, 9), (1243, -27, 3.3, 10.5), (1251, -18, 2.3, 6.5), (1258, -34, 3.9, 12), (1268, -21, 2.9, 9), (1278, -17.5, 2.2, 7), (1238, -46, 3.8, 12),
            (1262, 17.5, 2.4, 7), (1272, 24, 3.2, 10), (1285, 19, 2.6, 8), (1290, 31, 3.5, 11)], 400)
    wall(1, [(1312, 24, 4, 14), (1338, 14, 13, 22), (1392, 12.2, 17, 26), (1430, 13.5, 15, 24), (1462, 20, 6, 16), (1482, 28, 2, 10)])
    wall(-1, [(1322, 26, 4, 14), (1350, 14.5, 14, 22), (1392, 12.0, 19, 28), (1426, 13.4, 22, 28), (1462, 17, 15, 24), (1492, 28, 5, 14)])
    butte(1592, -40, (23, 8), 24, -lane.yaw(1592) + 0.35, voxel=0.45, faces=4.0, rough=0.62, shuffle=0.5, ledge=1.3, power=2.0, window=True)
    butte(1600, -92, (17, 14), 21, 0.2, **far)
    wall(1, [(1638, 26, 3, 12), (1664, 15.5, 9, 18), (1690, 14, 13, 20), (1716, 15, 10, 18), (1746, 24, 3, 10)], fine=1.2)
    wall(-1, [(1752, 34, 4, 16), (1778, 19, 17, 26), (1815, 15.5, 29, 32), (1850, 17.5, 33, 34), (1884, 24, 22, 28), (1908, 34, 8, 18)],
         cuts=[cave(1822, -19, 4.5, (17, 7.5, 9))])
    butte(1932, 44, (12, 27), 37, 0.5, voxel=0.7, faces=2.4, ledge=0.5, shuffle=0.2, apron=0.2)
    butte(1968, 70, (19, 16), 24, 0.1, **far)
    for x, z, size, height, turn in [(70, 60, (62, 44), 52, 0.3), (-40, -60, (30, 22), 40, 0.8), (190, 120, (26, 34), 38, 0.2), (-190, -130, (28, 24), 33, 1.2), (150, -40, (20, 16), 30, 0.4), (-120, 0, (16, 20), 26, 0.1), (-250, -190, (13, 16), 21, 0.6)]:
        base = float(ground.at(x, z))
        bodies.append(Butte(x, z, size, height, turn, base, voxel=1.1, faces=0.7, joint=11.0, rough=1.15, ledge=0.4, shuffle=0.12, apron=0.30))
    return bodies


class Span(Body):
    joint = 5.5

    def __init__(self, lane, along, half, top, wide, tall):
        self.lane, self.along, self.half, self.top, self.wide, self.tall = lane, along, half, top, wide, tall

    def budget(self):
        return 9000

    def box(self):
        p = np.array([self.lane.point(self.along + a, b) for a in (-22, 22) for b in (-24, 24)])
        return p.min(0) - 2, p.max(0) + 2

    def shape(self, x, z):
        s, lateral, _, road = self.lane.locate(x, z)
        half = self.half + 5 * np.abs(lateral / 20) ** 2.0
        inside = np.minimum(half - np.abs(s - self.along - 2.5 * np.sin(lateral * 0.13)), 21 - np.abs(lateral))
        return inside, road + self.top - 0.012 * (lateral - 3) ** 2

    def carve(self, density, x, y, z):
        return tunnel(self.along, self.half, self.wide, self.tall, 0.8)(self.lane, density, x, y, z)


def horizon():
    rng = np.random.default_rng(8)
    out = []
    for index in range(17):
        angle = index / 17 * 2 * math.pi + rng.uniform(-0.12, 0.12)
        gap = rng.uniform(560, 1120)
        size = (rng.uniform(70, 190), rng.uniform(55, 110))
        out.append(Butte(math.cos(angle) * gap * 1.12, math.sin(angle) * gap, size, rng.uniform(70, 150), rng.uniform(0, 3), -0.3,
                         voxel=5.0, faces=0.034, joint=46.0, rough=4.2, fine=0.0, ledge=0.0, shuffle=0.0, apron=0.40, deep=6.0, power=2.2))
    for index in range(9):
        angle = index / 9 * 2 * math.pi + 0.3 + rng.uniform(-0.2, 0.2)
        gap = rng.uniform(480, 760)
        out.append(Butte(math.cos(angle) * gap * 1.15, math.sin(angle) * gap, (rng.uniform(16, 34), rng.uniform(14, 26)), rng.uniform(46, 92), rng.uniform(0, 3), -0.3,
                         voxel=3.4, faces=0.10, joint=24.0, rough=2.2, fine=0.0, ledge=0.0, shuffle=0.0, apron=0.34, deep=6.0, power=2.2))
    return [body for index, body in enumerate(out) if index not in (10, 22)]


def shape_ground(lane, ground):
    s, lateral, distance = ground.along, ground.lateral, ground.distance
    x, z = ground.x, ground.z
    away = smooth(14, 60, distance)
    roll = noise2(x, z, 95, 61, 3) * 4.0 * away + noise2(x, z, 24, 64, 2) * 0.9 * smooth(13, 30, distance)
    height = ground.level + roll
    outer = lateral > 0
    sand = window(s, 930, 1150, 40) * outer * smooth(13, 34, distance) * (1 - smooth(170, 235, distance))
    a, b = x * 0.94 + z * 0.34, -x * 0.34 + z * 0.94
    phase = a / 31 + noise2(x, z, 46, 71, 2) * 1.5 + 0.12 * np.sin(b / 17)
    t = phase - np.floor(phase)
    crest = np.where(t < 0.68, smooth(0, 0.68, t), 1 - smooth(0.68, 1.0, t))
    height = height + sand * (crest * (5.6 + 3.4 * noise2(x, z, 70, 73, 2)) + 1.6)
    basin = np.maximum(window(s, 500, 900, 60) * smooth(20, 80, distance) * 4.5, window(s, 1470, 1660, 40) * smooth(24, 80, distance) * 4.0) * ~outer
    valley = window(s, 1735, 1905, 40) * outer * smooth(16, 52, distance) * 5.0
    height = height - basin - valley
    edge = smooth(200, 262, distance)
    ground.height = height * (1 - edge) - 0.3 * edge
    ground.sand = sand


PADS = [(742, 27, 21), (806, 30, 25), (1040, 25, 9)]


def level_pads(lane, ground):
    for along, lateral, radius in PADS:
        x, z = lane.point(along, lateral)
        gap = np.hypot(ground.x - x, ground.z - z)
        target = lane.height[int(round(along))] - 0.16
        share = 1 - smooth(radius, radius + 12, gap)
        ground.height = ground.height * (1 - share) + target * share


def lean_against(ground, bodies):
    for body in bodies:
        if isinstance(body, Span):
            continue
        if isinstance(body, Hoodoo):
            gap = np.hypot(ground.x - body.x0, ground.z - body.z0) / (body.radius * 3.4)
            ground.height += (1 - smooth(0.25, 1, gap)) * body.radius * 0.30 * smooth(11.5, 16, ground.distance)
            continue
        low, high = body.box()
        near = (ground.x > low[0] - 12) & (ground.x < high[0] + 12) & (ground.z > low[1] - 12) & (ground.z < high[1] + 12)
        if not near.any():
            continue
        inside, _ = body.shape(ground.x[near], ground.z[near])
        rise = np.clip((inside + 9) / 9, 0, 1) ** 1.6 * 2.6 * smooth(11, 16, ground.distance[near])
        ground.height[near] = ground.height[near] + rise * (1 - smooth(200, 262, ground.distance[near]))


def surface(lane, ground, x, z):
    x, z = np.atleast_1d(np.asarray(x, float)), np.atleast_1d(np.asarray(z, float))
    _, _, distance, road = lane.locate(x, z)
    level = ground.sample(ground.level, x, z)
    height = level + (ground.at(x, z) - level) * smooth(11, 17, distance)
    drop = 0.3 - 0.17 * smooth(9.5, 12.5, distance)
    return height + (road - drop - height) * (1 - smooth(11, 20, distance))


def strata(path):
    wide, tall = 256, 2048
    rng = np.random.default_rng(5)
    level = 130 - (np.arange(tall) + 0.5) / tall * 160
    massive = np.array([(188, 110, 78), (202, 126, 92), (174, 94, 66), (210, 148, 114), (194, 116, 84), (226, 180, 146), (182, 102, 74)], float)
    soft = np.array([(140, 74, 58), (148, 90, 74), (158, 80, 58), (166, 110, 86)], float)
    colour = np.zeros((tall, wide, 3))
    x = np.arange(wide) / wide
    ripple = np.zeros((tall, wide))
    for k, amount in [(1, 0.8), (2, 0.6), (5, 0.40), (11, 0.24), (23, 0.13), (47, 0.07)]:
        phase = rng.uniform(0, 6.3, tall // 64 + 2)
        turn = np.interp(np.arange(tall) / 64, np.arange(len(phase)), phase)
        ripple += amount * np.sin(2 * math.pi * k * x[None] + turn[:, None])
    for index, (low, thick, firm) in enumerate(BEDS):
        rows = (level >= low) & (level < low + thick)
        colour[rows] = massive[index // 2 * 3 % len(massive)] if firm else soft[index // 2 % len(soft)]
    fine = rng.normal(0, 1, tall)
    wide_bands = np.convolve(rng.normal(0, 1, tall + 40), np.hanning(41) / np.sqrt((np.hanning(41) ** 2).sum()), "valid")[:tall]
    rows = np.clip((np.arange(tall)[:, None] + ripple * 5).round().astype(int), 0, tall - 1)
    tone = 1 + 0.018 * np.convolve(fine, [0.25, 0.5, 0.25], "same")[rows] + 0.045 * wide_bands[rows]
    colour = np.take_along_axis(colour, rows[..., None], 0) * tone[..., None]
    pixels = np.ones((tall, wide, 4), np.float32)
    pixels[..., :3] = np.clip(colour / 255, 0, 1)[::-1]
    image = bpy.data.images.new("strata", wide, tall)
    image.pixels.foreach_set(pixels.ravel())
    image.filepath_raw = path
    image.file_format = "JPEG"
    image.save(quality=93)


def stones(lane, ground, rocks):
    rng = np.random.default_rng(77)
    big, middle, small = [boulder(k, 230) for k in range(9)], [boulder(k, 66) for k in range(9)], [boulder(k + 40, 26) for k in range(6)]

    def kind(size):
        family = big if size > 1.0 else middle if size > 0.38 else small
        return family[rng.integers(len(family))]
    parts, shifts = [], []
    taken = []
    pads = [(*lane.point(along, lateral), radius) for along, lateral, radius in PADS]

    def put(x, z, size, kind, sink, tilt=0.35):
        _, _, distance, _ = lane.locate(np.array([x]), np.array([z]))
        if distance[0] - size * 1.6 < 10.4:
            return
        if any(math.hypot(px - x, pz - z) < reach * 0.86 for px, pz, reach in pads):
            return
        if float(ground.sample(ground.sand, x, z)) > 0.25:
            if rng.random() < 0.72:
                return
            sink = 0.62 + 0.28 * sink
        for tx, tz, r in taken[-60:]:
            if math.hypot(tx - x, tz - z) < (r + size) * 0.55:
                return
        taken.append((x, z, size))
        p, t = kind
        q = turned(p * size, rng.uniform(0, 6.3), rng.uniform(-tilt, tilt), rng.uniform(-tilt, tilt))
        level = float(surface(lane, ground, x, z)[0])
        low, thick, _ = BEDS[int(rng.choice([4, 5, 6, 8, 11, 12])) * 2]
        shifts.append(np.full(len(p), low + thick / 2 - level))
        parts.append((q + np.array([x, level + size * (1.0 - sink) * 0.86, z]), t))

    for body in rocks:
        if isinstance(body, Hoodoo):
            for k in range(7):
                turn, reach = rng.uniform(0, 6.3), body.radius * rng.uniform(1.7, 2.9)
                size = 0.16 + 0.75 * rng.random() ** 2.4
                put(body.x0 + math.cos(turn) * reach, body.z0 + math.sin(turn) * reach, size, kind(size), rng.uniform(0.4, 0.7))
            continue
        if isinstance(body, Span) or getattr(body, "voxel", 1) > 0.85:
            continue
        low, high = body.box()
        count = int((high[0] - low[0] + high[1] - low[1]) * (0.38 if isinstance(body, Wall) else 0.24))
        for _ in range(count * 4):
            x, z = rng.uniform(low[0] - 5, high[0] + 5), rng.uniform(low[1] - 5, high[1] + 5)
            inside, _ = body.shape(np.array([x]), np.array([z]))
            if not -7.0 < inside[0] < -0.4:
                continue
            size = 0.35 + 1.9 * rng.random() ** 3.2
            put(x, z, size, kind(size), rng.uniform(0.35, 0.75))
    for _ in range(420):
        s = rng.uniform(0, lane.length)
        lateral = rng.choice([-1, 1]) * (11.6 + 60 * rng.random() ** 1.8)
        if s < 90 or s > lane.length - 50:
            continue
        x, z = lane.point(s, lateral)
        size = 0.3 + 1.5 * rng.random() ** 4
        put(x, z, size, kind(size), rng.uniform(0.4, 0.8))
    for _ in range(1100):
        s = rng.uniform(0, lane.length)
        lateral = rng.choice([-1, 1]) * (11.2 + 14 * rng.random() ** 1.4)
        if s < 75 or s > lane.length - 46:
            continue
        x, z = lane.point(s, lateral)
        put(x, z, rng.uniform(0.09, 0.34), small[rng.integers(len(small))], rng.uniform(0.2, 0.7), 0.8)
    return parts, shifts


def attach(name, p, t):
    mesh = bpy.data.meshes.new(name)
    mesh.vertices.add(len(p))
    mesh.vertices.foreach_set("co", np.asarray(p, np.float32).ravel())
    mesh.loops.add(len(t) * 3)
    mesh.loops.foreach_set("vertex_index", np.asarray(t, np.int32).ravel())
    mesh.polygons.add(len(t))
    mesh.polygons.foreach_set("loop_start", np.arange(len(t), dtype=np.int32) * 3)
    mesh.update(calc_edges=True)
    mesh.shade_smooth()
    node = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(node)
    return node


class Light:
    def __init__(self, solid, soil):
        from mathutils.bvhtree import BVHTree
        self.edge = len(solid[1])
        points = np.vstack([solid[0], soil[0]])
        faces = np.vstack([solid[1], soil[1] + len(solid[0])])
        self.tree = BVHTree.FromPolygons(points.tolist(), faces.tolist())
        a, b, c = points[faces[:, 0]], points[faces[:, 1]], points[faces[:, 2]]
        n = np.cross(b - a, c - a)
        n /= np.maximum(1e-9, np.linalg.norm(n, axis=1))[:, None]
        n[self.edge:] *= np.sign(n[self.edge:, 1:2])
        facing = np.clip(n @ SUN, 0, 1)
        lit = np.flatnonzero(facing > 0.02)
        self.facing = facing
        self.face_light = np.zeros(len(faces))
        self.face_light[lit] = facing[lit] * self.sunlit((a[lit] + b[lit] + c[lit]) / 3 + n[lit] * 0.06, 1)

    def sunlit(self, points, count):
        u = np.cross(SUN, [0, 1, 0])
        u /= np.linalg.norm(u)
        v = np.cross(SUN, u)
        fan = [SUN] if count == 1 else [SUN + (u * math.cos(k * 2.4) + v * math.sin(k * 2.4)) * 0.016 * math.sqrt((k + 0.5) / count) for k in range(count)]
        fan = [tuple(d / np.linalg.norm(d)) for d in fan]
        cast = self.tree.ray_cast
        out = np.empty(len(points))
        for index, spot in enumerate(points.tolist()):
            seen = 0
            for way in fan:
                if cast(spot, way)[2] is None:
                    seen += 1
            out[index] = seen / count
        return out

    def gather(self, points, normal, count):
        k = np.arange(count) + 0.5
        r, turn = np.sqrt(k / count), k * 2.39996
        base = np.stack([r * np.cos(turn), r * np.sin(turn), np.sqrt(1 - k / count)], 1)
        rng = np.random.default_rng(4)
        cast, edge, glow = self.tree.ray_cast, self.edge, self.face_light.tolist()
        sky, bounce = np.empty(len(points)), np.empty(len(points))
        for start in range(0, len(points), 4000):
            part = slice(start, start + 4000)
            n = normal[part]
            hint = np.where(np.abs(n[:, 1:2]) < 0.9, [[0.0, 1.0, 0.0]], [[1.0, 0.0, 0.0]])
            u = np.cross(hint, n)
            u /= np.linalg.norm(u, axis=1)[:, None]
            v = np.cross(n, u)
            spin = rng.uniform(0, 6.283, len(n))[:, None]
            c, s = np.cos(spin), np.sin(spin)
            x, y = base[None, :, 0] * c - base[None, :, 1] * s, base[None, :, 0] * s + base[None, :, 1] * c
            ways = (u[:, None] * x[..., None] + v[:, None] * y[..., None] + n[:, None] * base[None, :, 2:3]).tolist()
            for offset, (spot, fan) in enumerate(zip(points[part].tolist(), ways)):
                open_sky = light = 0.0
                for way in fan:
                    _, _, index, gap = cast(spot, way)
                    if index is None:
                        open_sky += 1
                    else:
                        light += glow[index]
                        if index >= edge:
                            open_sky += 0.35 + 0.6 * min(1.0, gap / 7)
                sky[start + offset], bounce[start + offset] = open_sky / count, light / count
        return sky, bounce


def squeeze(data):
    packer = zlib.compressobj(9, zlib.DEFLATED, -15)
    return packer.compress(data) + packer.flush()


def write(path, raw):
    with open(path, "wb") as out:
        out.write(struct.pack("<4sI", b"DZRT", len(raw)))
        out.write(squeeze(raw))
    print(os.path.basename(path), len(raw), "->", os.path.getsize(path))


def bytes_of(value):
    return np.clip(np.round(value * 255), 0, 255).astype(np.uint8)


def order(t, count):
    first = np.full(count, -1, np.int64)
    flat = t.ravel()
    seen, where = np.unique(flat, return_index=True)
    rank = np.argsort(where)
    first[seen[rank]] = np.arange(len(seen))
    return first, seen[rank]


def main():
    catalog, folder = sys.argv[sys.argv.index("--") + 1:][:2]
    quick = "quick" in sys.argv
    bpy.ops.wm.read_factory_settings(use_empty=True)
    global LANE
    lane = LANE = Lane(catalog)
    lay_beds()
    strata(os.path.abspath(folder) + "/desert_strata.jpg")
    ground = Terrain(lane)
    shape_ground(lane, ground)
    bodies = program(lane, ground)
    lean_against(ground, bodies)
    level_pads(lane, ground)
    bodies = program(lane, ground)
    print("bodies", len(bodies), "length", lane.length, flush=True)
    store = os.environ.get("CANYON_CACHE")
    if "part" in sys.argv:
        index, count = (int(v) for v in sys.argv[sys.argv.index("part") + 1].split("/"))
        for body in (bodies + horizon())[index::count]:
            kept(body, ground, store)
        return
    made = [(body, found) for body, found in ((body, kept(body, ground, store)) for body in bodies) if found is not None]
    parts = [found for _, found in made]
    rock_count = sum(len(t) for _, t in parts)
    pebbles, shifts = stones(lane, ground, bodies)
    shift = np.concatenate([body.bed(*q.T.astype(float)) - q[:, 1] for body, (q, _) in made] + shifts)
    parts += pebbles
    distant = [kept(body, ground, store) for body in horizon()]
    distant = [d for d in distant if d is not None]
    print("rock", rock_count, "stones", sum(len(t) for _, t in pebbles), "horizon", sum(len(t) for _, t in distant), flush=True)

    def joined(items):
        offsets = np.cumsum([0] + [len(p) for p, _ in items])
        return np.vstack([p for p, _ in items]), np.vstack([t + o for (_, t), o in zip(items, offsets)])

    p, t = joined(parts)
    hp, ht = joined(distant)
    gx, gz = np.meshgrid(np.arange(ground.nx), np.arange(ground.nz), indexing="ij")
    index = (gx * ground.nz + gz)
    q = np.stack([index[:-1, :-1], index[:-1, 1:], index[1:, 1:], index[1:, :-1]], -1).reshape(-1, 4)
    soil_p = np.stack([ground.x.ravel(), ground.height.ravel(), ground.z.ravel()], 1)
    road = 1 - smooth(9, 12, ground.distance.ravel())
    _, _, _, level = lane.locate(ground.x, ground.z)
    soil_p[:, 1] = soil_p[:, 1] * (1 - road) + (level.ravel() - 0.1) * road
    soil_t = np.vstack([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])
    plan_sun = SUN[[0, 2]]
    away = -plan_sun / np.linalg.norm(plan_sun)
    side = np.array([-away[1], away[0]])
    span, cells_wide = 57.6, 96
    corridor = np.stack([lane.x, lane.z], 1)
    lattice_uv = np.stack([corridor @ side, corridor @ away], 1)
    keys = set()
    for reach in range(-48, 49, 24):
        for reach2 in range(-48, 49, 24):
            for u, v in np.unique(np.floor((lattice_uv + [reach, reach2]) / span).astype(int), axis=0):
                keys.add((int(u), int(v)))
    keys = sorted(keys)
    local = (np.arange(cells_wide) + 0.5) / cells_wide * span
    probe_p = []
    for u, v in keys:
        uu, vv = np.meshgrid(u * span + local, v * span + local, indexing="ij")
        x, z = uu * side[0] + vv * away[0], uu * side[1] + vv * away[1]
        _, _, distance, level = lane.locate(x, z)
        y = surface(lane, ground, x.ravel(), z.ravel()).reshape(x.shape) + 0.06
        y = np.where(distance < 9, level + 0.05, y)
        probe_p.append(np.stack([x.ravel(), y.ravel(), z.ravel()], 1))
    if normals(soil_p, soil_t)[:, 1].mean() < 0:
        soil_t = soil_t[:, ::-1]
    print("tiles", len(keys), flush=True)
    light = Light((np.vstack([p, hp]), np.vstack([t, ht + len(p)])), (soil_p, soil_t))
    print("lit faces", flush=True)
    rays = 14 if quick else 40

    def dressed(positions, triangles, first):
        n = normals(positions, triangles)
        facing = np.clip(n @ SUN, 0, 1)
        lifted = positions + n * 0.10
        seen = np.ones(len(positions))
        front = facing > 0.01
        seen[front] = light.sunlit(lifted[front], 2 if quick else 5)
        area = np.linalg.norm(np.cross(positions[triangles[:, 1]] - positions[triangles[:, 0]], positions[triangles[:, 2]] - positions[triangles[:, 0]]), axis=1)
        due, got = np.zeros(len(positions)), np.zeros(len(positions))
        for k in range(3):
            np.add.at(due, triangles[:, k], area * light.facing[first:first + len(triangles)])
            np.add.at(got, triangles[:, k], area * light.face_light[first:first + len(triangles)])
        seen = np.where(due > 1e-4, seen * 0.4 + 0.6 * got / np.maximum(due, 1e-4), seen)
        open_sky, bounce = light.gather(lifted, n, rays)
        ratio = 3.4
        gain = (seen * facing * ratio + 1) / (facing * ratio + 1)
        print("lit", len(positions), "sun", seen.mean(), "sky", open_sky.mean(), "bounce", bounce.mean(), flush=True)
        return n, bytes_of(gain), bytes_of(np.clip(open_sky, 0, 1)), bytes_of(np.clip(bounce, 0, 1))

    chunks = []

    def cut(kind, positions, triangles, owner, scale, moved):
        n, gain, open_sky, bounce = dressed(positions, triangles, 0 if kind == 0 else len(t))
        for key in np.unique(owner):
            part = triangles[owner == key]
            slot, used = order(part, len(positions))
            q = positions[used]
            centre = np.round((q.min(0) + q.max(0)) / 2 / scale) * scale
            packed = np.zeros(len(used), dtype=[("p", "<i2", 3), ("n", "i1", 3), ("c", "u1", 3), ("w", "<i2")])
            packed["p"] = np.round((q - centre) / scale)
            packed["n"] = np.round(n[used] * 127)
            packed["c"] = np.stack([gain[used], open_sky[used], bounce[used]], 1)
            packed["w"] = np.round(moved[used] * 100)
            faces = slot[part].astype(np.uint32)
            if len(used) >= 65536:
                raise SystemExit("chunk too large")
            chunks.append(struct.pack("<4f3I", *centre, scale, len(used), len(faces), kind) + packed.tobytes() + faces.astype("<u2").tobytes())

    centroid = p[t].mean(1)
    s, _, _, _ = lane.locate(centroid[:, 0], centroid[:, 2])
    sections = 18
    owner = np.minimum(sections - 1, (s / lane.length * sections).astype(int))
    cut(0, p, t, owner, 0.01, shift)
    centroid = hp[ht].mean(1)
    cut(1, hp, ht, ((np.arctan2(centroid[:, 2], centroid[:, 0]) / (2 * math.pi) % 1) * 6).astype(int), 0.05, warp(hp[:, 0].astype(float), hp[:, 2].astype(float)))
    write(folder + "/desert_canyon.bin", struct.pack("<I", len(chunks)) + b"".join(chunks))

    tiles = []
    up = np.tile([0.0, 1.0, 0.0], (cells_wide ** 2 // 16, 1))
    v = local / span
    for index, (u, w) in enumerate(keys):
        spots = probe_p[index]
        seen = light.sunlit(spots, 2 if quick else 5).reshape(cells_wide, cells_wide)
        coarse = spots.reshape(cells_wide, cells_wide, 3)[1::4, 1::4].reshape(-1, 3) + [0, 0.12, 0]
        sky = light.gather(coarse, up, rays)[0].reshape(cells_wide // 4, cells_wide // 4)
        at = np.clip((np.arange(cells_wide) - 1.0) / 4, 0, cells_wide // 4 - 1)
        low = np.minimum(at.astype(int), cells_wide // 4 - 2)
        t0 = at - low
        sky = sky[low] * (1 - t0)[:, None] + sky[low + 1] * t0[:, None]
        sky = sky[:, low] * (1 - t0) + sky[:, low + 1] * t0
        level = spots[:, 1].reshape(cells_wide, cells_wide)
        du, dv = np.gradient(level, span / cells_wide)
        tilt = np.stack([-(du * side[0] + dv * away[0]), np.ones_like(du), -(du * side[1] + dv * away[1])], -1)
        facing = np.clip(tilt @ SUN / np.linalg.norm(tilt, axis=-1), 0, 1)
        gain = (seen * facing * 3.4 + 1) / (facing * 3.4 + 1)
        lit = np.sqrt(np.clip((gain - 0.40) / 0.60, 0, 1)) * (0.45 + 0.55 * smooth(0.2, 0.92, sky))
        dark = np.clip((1 - lit) / (1 - 0.18 * v[None, :]), 0, 1)
        if dark.max() < 0.06:
            continue
        cover = bytes_of(dark).T[::-1]
        start = side * (u + 0.5) * span + away * w * span
        tiles.append(struct.pack("<2f", *start) + cover.tobytes())
    tree = light.tree
    mask = np.zeros(ground.x.shape, np.uint8)
    for i in range(ground.nx):
        for j in range(ground.nz):
            if ground.distance[i, j] < 200:
                hit = tree.ray_cast((ground.x[i, j], 200.0, ground.z[i, j]), (0, -1, 0))
                if hit[2] is not None and hit[2] < light.edge:
                    mask[i, j] = min(255, max(0, int((hit[0].y - ground.height[i, j]) * 8)))
    sand = bytes_of(np.clip(ground.sand, 0, 1))
    raw = struct.pack("<3f2I", ground.low[0], ground.low[1], ground.step, ground.nx, ground.nz)
    raw += np.round(ground.height.T * 100).astype("<i2").tobytes() + mask.T.tobytes() + sand.T.tobytes()
    raw += struct.pack("<2If", len(tiles), cells_wide, span) + b"".join(tiles)
    write(folder + "/desert_ground.bin", raw)
    if "keep" in sys.argv:
        attach("rock", p, t)
        attach("far", hp, ht)
        attach("soil", soil_p, soil_t)
        bpy.ops.wm.save_as_mainfile(filepath=sys.argv[sys.argv.index("keep") + 1])


main()
