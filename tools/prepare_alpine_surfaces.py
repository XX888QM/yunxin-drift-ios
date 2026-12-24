import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

WORK, OUT = sys.argv[1], sys.argv[2]
SIDE = 1024
V, U = np.mgrid[0:SIDE, 0:SIDE] / SIDE


def noise(u, v, cells, seed, tall=None):
    tall = tall or cells
    table = np.random.default_rng(seed).random((tall, cells))
    x, y = np.mod(u, 1) * cells, np.mod(v, 1) * tall
    c, r = np.floor(x).astype(int), np.floor(y).astype(int)
    s, t = x - c, y - r
    s, t = s * s * s * (s * (s * 6 - 15) + 10), t * t * t * (t * (t * 6 - 15) + 10)
    c, r = c % cells, r % tall
    d, b = (c + 1) % cells, (r + 1) % tall
    return (table[r, c] * (1 - s) * (1 - t) + table[r, d] * s * (1 - t) + table[b, c] * (1 - s) * t + table[b, d] * s * t) * 2 - 1


def layered(u, v, cells, octaves, seed, tall=None, fall=0.5):
    total, weight = 0, 1.0
    for octave in range(octaves):
        total = total + noise(u, v, cells * 2 ** octave, seed + octave, (tall or cells) * 2 ** octave) * weight
        weight *= fall
    return total


def cells(u, v, count, seed, tall=None):
    tall = tall or count
    rng = np.random.default_rng(seed)
    px, py = rng.random((tall, count)), rng.random((tall, count))
    x, y = np.mod(u, 1) * count, np.mod(v, 1) * tall
    c, r = np.floor(x).astype(int), np.floor(y).astype(int)
    first, second, name = np.full(x.shape, 9.0), np.full(x.shape, 9.0), np.zeros(x.shape, int)
    for dy in range(-1, 2):
        for dx in range(-1, 2):
            a, b = (c + dx) % count, (r + dy) % tall
            gap = np.hypot(c + dx + px[b, a] - x, r + dy + py[b, a] - y)
            closer = gap < first
            second = np.where(closer, first, np.minimum(second, gap))
            name = np.where(closer, b * count + a, name)
            first = np.where(closer, gap, first)
    return first, second, name


def smooth(low, high, value):
    t = np.clip((value - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def ramp(value, stops):
    places = [s[0] for s in stops]
    return np.stack([np.interp(value, places, [s[1][k] for s in stops]) for k in range(3)], -1)


def blur(image, size):
    return ndimage.gaussian_filter(image, size, mode="wrap")


def save(name, color, height, metres, strength=1.0, size=1024, quality=84):
    height = height - height.mean()
    cavity = np.clip(1 + (height - blur(height, 7)) * 9 / metres * 2 + (height - blur(height, 32)) * 3.2 / metres * 2, 0.32, 1.35)
    color = np.clip(color * cavity[..., None], 0, 1)
    pitch = metres / SIDE
    gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) / (2 * pitch) * strength
    gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) / (2 * pitch) * strength
    normal = np.stack([-gx, gy, np.ones_like(gx)], -1)
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
    encoded = np.where(color <= 0.0031308, color * 12.92, 1.055 * color ** (1 / 2.4) - 0.055)
    for suffix, data in [("diff", encoded), ("norm", normal * 0.5 + 0.5)]:
        picture = Image.fromarray((np.clip(data, 0, 1) * 255 + 0.5).astype(np.uint8))
        if size != SIDE:
            picture = picture.resize((size, size), Image.LANCZOS)
        picture.save(f"{OUT}/alpine_{name}_{suffix}.jpg", quality=quality, subsampling=0 if suffix == "norm" else 2)
        picture.save(f"{WORK}/{name}_{suffix}.png")
    print(name, os.path.getsize(f"{OUT}/alpine_{name}_diff.jpg") // 1024, os.path.getsize(f"{OUT}/alpine_{name}_norm.jpg") // 1024)


def rock():
    warp = layered(U, V, 3, 6, 1) * 0.034
    v = V + warp
    u = U + layered(U, V, 4, 6, 11) * 0.035
    height = np.zeros((SIDE, SIDE))
    tone = np.zeros((SIDE, SIDE))
    for beds, share, seed in [(9, 0.34, 3), (23, 0.13, 5), (57, 0.045, 7)]:
        level = v * beds + 0.35 * layered(U, V, 6, 3, seed * 13)
        band = np.floor(level).astype(int)
        hard = np.random.default_rng(seed).random(beds)
        part = level - band
        ledge = hard[band % beds] + (hard[(band + 1) % beds] - hard[band % beds]) * smooth(0.72, 1.0, part)
        height += ledge * share
        tone += (hard[band % beds] - 0.5) * share
    first, second, name = cells(u, v, 6, 5, 9)
    facet = np.random.default_rng(8).random(54)[name]
    slant = np.random.default_rng(18).uniform(-1, 1, (54, 2))[name]
    du, dv = np.mod(u * 6, 1) - 0.5, np.mod(v * 9, 1) - 0.5
    height += facet * 0.16 + (slant[..., 0] * du + slant[..., 1] * dv) * 0.10
    f2, s2, n2 = cells(u + 0.012 * layered(U, V, 16, 3, 71), v, 15, 6, 24)
    chip = np.random.default_rng(9).random(15 * 24)[n2]
    height += chip * 0.05 - np.exp(-((second - first) / 0.035) ** 2) * 0.05
    rough = layered(U, V, 9, 7, 21, fall=0.66)
    ridged = 1 - np.abs(layered(U, V, 12, 5, 27, fall=0.6))
    height += rough * 0.045 + ridged * 0.05
    rows = v * 9 + 0.35 * layered(U, V, 6, 3, 39)
    band = np.floor(rows).astype(int)
    kinds = np.array([0.66, 0.40, 0.55, 0.78, 0.46, 0.62, 0.30, 0.72, 0.52])[band % 9]
    warm = np.array([0.2, 0.0, 0.9, 0.35, 0.1, 0.8, 0.0, 0.3, 0.6])[band % 9]
    seam = np.exp(-(np.minimum(rows - band, 1 - rows + band) / 0.05) ** 2)
    thin = np.random.default_rng(77).random(57)[np.floor(v * 57 + 0.4 * layered(U, V, 8, 3, 83)).astype(int) % 57]
    value = 0.12 + kinds * 0.62 + (thin - 0.5) * 0.20 + (facet - 0.5) * 0.12 + (chip - 0.5) * 0.14 + rough * 0.11 - seam * 0.18
    color = ramp(value, [(0.1, (0.070, 0.068, 0.068)), (0.42, (0.185, 0.178, 0.170)), (0.68, (0.330, 0.318, 0.300)), (1.0, (0.53, 0.51, 0.475))])
    color = color * (1 + (warm - 0.35)[..., None] * np.array([0.22, 0.03, -0.18]))
    stain = smooth(0.25, 1.0, layered(U + warp, V, 5, 5, 41))[..., None] * 0.45
    color = color * (1 - stain) + color * np.array([1.20, 0.95, 0.70]) * stain
    moss = smooth(0.62, 1.1, layered(U, V, 6, 6, 51))[..., None] * 0.40
    color = color * (1 - moss) + np.array([0.105, 0.115, 0.055]) * (0.8 + 0.4 * chip[..., None]) * moss
    save("rock", color, height, 8.0, 0.75)


def snow():
    warp = layered(U, V, 3, 4, 101) * 0.05
    drift = layered(U + warp, V + warp * 0.6, 3, 5, 103, tall=5, fall=0.55)
    crust = 1 - np.abs(layered(U + warp * 1.6, V, 5, 5, 107, tall=22, fall=0.6))
    grain = layered(U, V, 90, 3, 111, fall=0.7)
    height = drift * 0.055 + crust ** 2 * 0.045 + grain * 0.0025
    pits = smooth(0.35, 0.95, layered(U, V, 11, 4, 113))
    height -= pits * 0.03
    color = np.array([0.80, 0.82, 0.86]) * (1 + drift[..., None] * 0.07 + grain[..., None] * 0.035)
    dirt = smooth(0.0, 1.2, layered(U + warp * 2, V + warp, 5, 7, 117, fall=0.72)) * 0.24 + pits * 0.10
    color = color * (1 - dirt[..., None]) + np.array([0.34, 0.30, 0.25]) * dirt[..., None]
    twigs = np.zeros((SIDE, SIDE))
    rng = np.random.default_rng(119)
    for _ in range(420):
        x, y = rng.integers(0, SIDE, 2)
        length, turn = rng.integers(2, 9), rng.random() * 6.28
        for step in range(length):
            twigs[int(y + np.sin(turn) * step) % SIDE, int(x + np.cos(turn) * step) % SIDE] = 1
    color = color * (1 - blur(twigs, 0.7)[..., None] * 0.7)
    save("snow", color, height, 6.0, 1.0)


def masonry():
    rng = np.random.default_rng(12)
    height, tone, tint = np.zeros((SIDE, SIDE)), np.full((SIDE, SIDE), 0.2), np.zeros((SIDE, SIDE))
    edges = np.cumsum(rng.uniform(0.75, 1.35, 11))
    edges = np.concatenate([[0], edges / edges[-1]])
    wobble = layered(U, V, 9, 3, 2) * 0.004
    for row in range(11):
        widths = np.cumsum(rng.uniform(0.6, 1.9, 8))
        starts = np.concatenate([[0], widths / widths[-1]]) + rng.random()
        for stone in range(8):
            middle_u, half_u = (starts[stone] + starts[stone + 1]) / 2, (starts[stone + 1] - starts[stone]) / 2
            middle_v, half_v = (edges[row] + edges[row + 1]) / 2, (edges[row + 1] - edges[row]) / 2
            du = np.mod(U + wobble - middle_u + 0.5, 1) - 0.5
            dv = np.mod(V + wobble * 1.3 - middle_v + 0.5, 1) - 0.5
            tilt = rng.uniform(-0.06, 0.06)
            dv = dv + du * tilt
            gap, corner = 0.0026, 0.009
            q = np.hypot(np.maximum(np.abs(du) - half_u + gap + corner, 0), np.maximum(np.abs(dv) - half_v + gap + corner, 0)) - corner
            body = 1 - smooth(-0.007, 0.001, q)
            dome = np.clip(-q / 0.03, 0, 1) ** 0.5
            lift = body * (0.045 + 0.030 * dome + rng.uniform(-0.012, 0.022) + du * rng.uniform(-0.3, 0.3) + dv * rng.uniform(-0.3, 0.3))
            height = np.maximum(height, lift)
            tone = np.where(body > 0.5, rng.uniform(0.32, 0.86), tone)
            tint = np.where(body > 0.5, rng.random(), tint)
    fine = layered(U, V, 28, 5, 31, fall=0.62)
    chips = layered(U, V, 9, 4, 33)
    height = height + (fine * 0.0055 + chips * 0.006)
    solid = height > 0.034
    color = ramp(tone + fine * 0.10 + chips * 0.08, [(0.15, (0.115, 0.108, 0.10)), (0.5, (0.235, 0.222, 0.205)), (0.95, (0.40, 0.375, 0.335))])
    color = color * (1 + (tint[..., None] - 0.5) * np.array([0.17, 0.02, -0.15]))
    mortar = np.array([0.20, 0.19, 0.175]) * (0.85 + fine[..., None] * 0.25)
    color = np.where(solid[..., None], color, mortar)
    moss = smooth(0.25, 0.85, layered(U, V, 5, 5, 35) + (~solid) * 0.25)[..., None] * 0.6
    save("masonry", color * (1 - moss) + np.array([0.075, 0.095, 0.03]) * moss, height, 4.0, 1.0)


def timber():
    rng = np.random.default_rng(4)
    rows = 11
    level = V * rows
    row = np.floor(level).astype(int)
    part = level - row
    shift, value, warmth = rng.random(rows), rng.uniform(0.7, 1.22, rows), rng.random(rows)
    seam = np.zeros((SIDE, SIDE))
    joint = np.minimum(np.mod(U - shift[row], 1), 1 - np.mod(U - shift[row], 1))
    u = U + shift[row]
    grain = layered(u, V, 3, 4, 14, tall=110, fall=0.7) * 0.5 + layered(u, V, 6, 3, 18, tall=230, fall=0.7) * 0.4
    swirl = layered(u, V, 4, 3, 24, tall=22)
    round_ = 1 - (np.abs(part - 0.5) * 2) ** 4
    gap = smooth(0.0, 0.055, np.minimum(part, 1 - part)) * smooth(0.0005, 0.002, joint + seam)
    height = round_ * 0.026 * gap + gap * 0.012 + grain * 0.0016
    color = ramp(0.5 + grain * 0.42 + swirl * 0.20, [(0.0, (0.050, 0.027, 0.014)), (0.45, (0.135, 0.075, 0.037)), (0.75, (0.215, 0.125, 0.063)), (1.0, (0.30, 0.19, 0.105))])
    color = color * value[row][..., None] * (1 + (warmth[row][..., None] - 0.5) * np.array([0.2, 0.0, -0.18]))
    knots = np.zeros((SIDE, SIDE))
    for _ in range(26):
        x, y = rng.random(), (rng.integers(rows) + rng.uniform(0.3, 0.7)) / rows
        d = np.hypot((np.mod(U - x + 0.5, 1) - 0.5) * 1.0, (np.mod(V - y + 0.5, 1) - 0.5) * 1.6)
        knots = np.maximum(knots, np.exp(-(d / 0.007) ** 2))
    weather = smooth(0.0, 0.9, layered(U, V, 4, 4, 44))[..., None] * 0.35
    color = color * (1 - knots[..., None] * 0.75)
    color = color * (1 - weather) + np.array([0.19, 0.165, 0.14]) * (0.7 + grain[..., None] * 0.4) * weather
    save("timber", color * (0.25 + 0.75 * gap[..., None]), height, 2.4, 1.0)


def shingle():
    rng = np.random.default_rng(6)
    rows, wide = 12, 16
    height, tone, tint = np.zeros((SIDE, SIDE)), np.zeros((SIDE, SIDE)), np.zeros((SIDE, SIDE))
    grain = layered(U, V, 130, 2, 14, tall=6, fall=0.6)
    for row in range(rows):
        edges = np.cumsum(rng.uniform(0.7, 1.3, wide))
        edges = np.concatenate([[0], edges / edges[-1]]) + rng.random()
        for piece in range(wide):
            middle, half = (edges[piece] + edges[piece + 1]) / 2, (edges[piece + 1] - edges[piece]) / 2
            du = np.mod(U - middle + 0.5, 1) - 0.5
            end = (row + 1) / rows + rng.uniform(-0.010, 0.006)
            dv = np.mod(end - V + 0.02, 1) - 0.02
            inside = (np.abs(du) < half - 0.0016) & (dv > 0) & (dv < 1.7 / rows)
            lift = 0.034 - dv * 0.30 + rng.uniform(-0.004, 0.004) + du * rng.uniform(-0.05, 0.05)
            better = inside & (lift > height)
            height = np.where(better, lift, height)
            tone = np.where(better, rng.uniform(0.28, 0.92), tone)
            tint = np.where(better, rng.random(), tint)
    color = ramp(tone + grain * 0.16, [(0.1, (0.070, 0.062, 0.056)), (0.5, (0.150, 0.132, 0.118)), (1.0, (0.265, 0.238, 0.212))])
    color = color * (1 + (tint[..., None] - 0.5) * np.array([0.32, 0.04, -0.22]))
    moss = smooth(0.35, 0.95, layered(U, V, 6, 5, 25))[..., None] * 0.5
    save("shingle", color * (1 - moss) + np.array([0.09, 0.105, 0.035]) * moss, height + grain * 0.0012, 3.0, 1.0)


def turf():
    shelf = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../iOS/Resources/Racing")
    color = np.asarray(Image.open(f"{shelf}/ground_turf_diff.jpg").convert("RGB")).astype(np.float32) / 255
    relief = np.asarray(Image.open(f"{shelf}/ground_turf_norm.jpg").convert("RGB")).astype(np.float32) / 255
    calm = ndimage.gaussian_filter(color, (22, 22, 0), mode="wrap")
    color = color * (color.mean((0, 1)) / np.maximum(calm, 0.02)) ** 0.92
    for channel in (0, 1):
        relief[..., channel] -= (ndimage.gaussian_filter(relief[..., channel], 14, mode="wrap") - 0.5) * 0.95
    relief[..., 2] += relief[..., 2].mean() - ndimage.gaussian_filter(relief[..., 2], 22, mode="wrap")
    for suffix, data in [("diff", color), ("norm", relief)]:
        Image.fromarray((np.clip(data, 0, 1) * 255 + 0.5).astype(np.uint8)).save(f"{OUT}/alpine_turf_{suffix}.jpg", quality=86)


if __name__ == "__main__":
    for make in (rock, snow, turf, masonry, timber, shingle):
        if len(sys.argv) < 4 or make.__name__ in sys.argv[3:]:
            make()
