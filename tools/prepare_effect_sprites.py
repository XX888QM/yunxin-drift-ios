import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates

out = Path(sys.argv[1])
out.mkdir(parents=True, exist_ok=True)
rng = np.random.default_rng(271828)


def value_noise(size, cells, dims):
    grid = rng.random((cells,) * dims)
    axes = np.meshgrid(*[np.arange(size) * cells / size] * dims, indexing="ij")
    return map_coordinates(grid, axes, order=3, mode="grid-wrap")


def fractal(size, base, octaves, dims, gain=0.52):
    total, weight, norm = 0.0, 1.0, 0.0
    for octave in range(octaves):
        layer = value_noise(size, base * 2 ** octave, dims)
        total = total + layer * weight
        norm += weight
        weight *= gain
    total = total / norm
    low, high = np.percentile(total, [1, 99])
    return np.clip((total - low) / (high - low), 0, 1)


def smooth(low, high, value):
    t = np.clip((value - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def encode(linear):
    linear = np.clip(linear, 0, 1)
    return np.where(linear <= 0.0031308, linear * 12.92, 1.055 * linear ** (1 / 2.4) - 0.055)


def save(name, rgb, alpha=None):
    data = np.round(np.clip(rgb, 0, 1) * 255).astype(np.uint8)
    if alpha is None:
        Image.fromarray(data).save(out / name, optimize=True)
    else:
        a = np.round(np.clip(alpha, 0, 1) * 255).astype(np.uint8)
        Image.fromarray(np.dstack([data, a])).save(out / name, optimize=True)
    print(name, (out / name).stat().st_size)


def smoke_atlas(cell=256, variants=4, levels=16, depth=160, faint=32):
    atlas_rgb = np.full((cell * 8, cell * 8), 0.8)
    atlas_alpha = np.zeros((cell * 8, cell * 8))
    axis = (np.arange(depth) + 0.5) / depth * 2 - 1
    y, x, z = np.meshgrid(axis, axis, axis, indexing="ij")
    for variant in range(variants):
        noise = fractal(depth, 3, 5, 3, 0.60)
        billow = 1 - np.abs(2 * fractal(depth, 5, 4, 3, 0.58) - 1)
        warp = (fractal(depth, 2, 2, 3) - 0.5) * 0.42
        lobes = np.zeros_like(x)
        for _ in range(9):
            centre = rng.normal(0, 0.30, 3)
            radius = rng.uniform(0.28, 0.46)
            lobes = np.maximum(lobes, 1 - np.sqrt((x - centre[0]) ** 2 + (y - centre[1]) ** 2 + (z - centre[2]) ** 2) / radius)
        ball = np.sqrt(x * x + y * y + z * z)
        half = levels // 2
        for level in range(half + faint):
            age = level / (levels - 1) if level < half else 1 - half / (levels - 1) * (half + faint - level) / (faint + 1)
            shape = lobes + warp + (noise - 0.5) * (0.66 + 0.70 * age) + (billow - 0.5) * 0.34 + 0.18 * age
            density = smooth(0.02 + 0.10 * age, 0.72 + 0.12 * age, shape) * smooth(0.93, 0.60, ball + (noise - 0.5) * 0.16)
            density = density * (1 - age) ** 1.15
            lit = np.zeros_like(density)
            shade = np.zeros((depth, depth))
            for row in range(depth):
                shade = np.roll(shade, 1, axis=0) * 0.6 + shade * 0.4 if row % 2 else shade
                lit[row] = np.exp(-shade * 0.052 * 112 / depth)
                shade = shade + density[row]
            step = density * 0.062 * 112 / depth
            through = np.exp(-np.cumsum(step, axis=2) + step)
            weight = through * (1 - np.exp(-step))
            alpha = weight.sum(axis=2)
            tone = 0.42 + 0.58 * lit
            colour = (weight * tone).sum(axis=2) / np.maximum(alpha, 1e-4)
            fill = gaussian_filter(np.where(alpha > 0.01, colour, 0), 4) / np.maximum(gaussian_filter((alpha > 0.01).astype(float), 4), 1e-3)
            colour = np.where(alpha > 0.01, colour, np.where(fill > 0, fill, 0.8))
            grid = np.meshgrid(np.linspace(0, depth - 1, cell), np.linspace(0, depth - 1, cell), indexing="ij")
            alpha = np.clip(map_coordinates(alpha, grid, order=3), 0, 1)
            colour = np.clip(map_coordinates(colour, grid, order=1), 0, 1)
            edge = np.minimum.reduce([*np.meshgrid(np.arange(cell), np.arange(cell), indexing="ij")])
            far = cell - 1 - np.maximum.reduce([*np.meshgrid(np.arange(cell), np.arange(cell), indexing="ij")])
            alpha *= smooth(2, 14, np.minimum(edge, far).astype(float))
            if level < half:
                window = (slice(variant * cell, (variant + 1) * cell), slice(level * cell, (level + 1) * cell))
            else:
                small, spot = cell // 2, variant * faint + level - half
                row, column = half + spot // 16, spot % 16
                window = (slice(row * small, (row + 1) * small), slice(column * small, (column + 1) * small))
                colour, alpha = [image.reshape(small, 2, small, 2).mean((1, 3)) for image in (colour, alpha)]
            atlas_rgb[window] = colour
            atlas_alpha[window] = alpha
    grey = encode(atlas_rgb)
    save("fx_smoke.png", np.dstack([grey] * 3), atlas_alpha)


def beam(width=512, height=256, margin=8, top=0.4):
    x = (np.arange(width) + 0.5) / width * 2 - 1
    across = sum(np.exp(-((x - side) / 0.46) ** 2 * 1.9) for side in [-0.17, 0.17]) * smooth(1.0, 0.70, np.abs(x))
    level = np.clip((np.arange(height) + 0.5 - margin) / (height - 2 * margin), 0, 1)
    return (level[:, None] * across[None, :] / across.max() * top)[..., None] * np.array([0.90, 0.95, 1.0])


def glow_atlas(cell=128, count=16):
    size = cell * count
    atlas = np.zeros((size, size, 3))
    axis = (np.arange(cell) + 0.5) / cell * 2 - 1
    y, x = np.meshgrid(axis, axis, indexing="ij")
    r = np.sqrt(x * x + y * y)
    rim = smooth(0.98, 0.72, r)
    frame = smooth(1.0, 0.86, np.abs(x)) * smooth(1.0, 0.86, np.abs(y))

    def blob(power, colour):
        return (np.exp(-(r * r) * power) * rim)[..., None] * np.array(colour)

    def lick(shift):
        noise = np.roll(fractal(cell, 4, 4, 2), shift, axis=0)
        fine = np.roll(fractal(cell, 9, 3, 2), shift * 2, axis=0)
        along = (y + 1) / 2
        sway = (noise - 0.5) * 0.50 * along ** 1.4
        width = 0.15 + 0.50 * np.sqrt(along) * (1 - 0.72 * along)
        edge = np.abs(x + sway) / width
        body = np.exp(-edge ** 2 * 1.5) * smooth(0.0, 0.04, along) * smooth(1.02, 0.42, along + (noise - 0.5) * 0.55)
        body = body * (0.70 + 0.55 * fine + 0.45 * (1 - along))
        core = np.exp(-(edge / (0.50 - 0.30 * along)) ** 2 * 1.6) * smooth(0.0, 0.03, along) * smooth(0.60, 0.08, along)
        ramp = along[..., None]
        blue, violet, orange = np.array([0.07, 0.30, 1.0]), np.array([0.36, 0.17, 0.86]), np.array([1.0, 0.33, 0.05])
        colour = blue * np.clip(1.25 - ramp * 1.9, 0, 1) + violet * np.clip(0.85 - np.abs(ramp - 0.50) * 2.9, 0, 1) + orange * np.clip((ramp - 0.46) * 2.1, 0, 1)
        return ((body * frame)[..., None] * colour * 1.15 + (core * frame)[..., None] * np.array([0.62, 0.86, 1.0]))

    along = (y + 1) / 2
    diamonds = np.zeros((cell, cell))
    for index, position in enumerate([0.13, 0.31, 0.48, 0.63, 0.76]):
        span = 0.075 * (1 - index * 0.10)
        across = 0.42 * (1 - index * 0.12)
        distance = np.abs(along - position) / span + np.abs(x) / across
        diamonds += np.exp(-distance ** 2 * 1.1) * (1 - index * 0.16)
    sheath = np.exp(-(x / (0.34 - 0.16 * along)) ** 2) * smooth(0.0, 0.04, along) * smooth(0.98, 0.35, along)
    shock = diamonds[..., None] * np.array([0.92, 0.97, 1.0]) + sheath[..., None] * np.array([0.10, 0.36, 1.0]) * 0.62
    shock *= frame[..., None]
    line = np.exp(-(x / 0.20) ** 2 * 2.2)
    head = smooth(-1.0, 0.72, y) * smooth(1.0, 0.80, y)
    spark = (line * head)[..., None] * np.array([1.0, 0.58, 0.18]) + (np.exp(-(x / 0.09) ** 2 * 2) * head ** 2)[..., None] * np.array([0.8, 0.8, 0.6])
    wind = (np.exp(-(x / 0.30) ** 2 * 3) * np.sin(np.clip(along, 0, 1) * np.pi) ** 1.6)[..., None] * np.array([0.78, 0.9, 1.0])
    ring = (smooth(0.36, 0.44, r) * smooth(0.90, 0.80, r))[..., None] * np.array([1.0, 0.20, 0.025]) * (0.72 + 0.28 * fractal(cell, 6, 2, 2))[..., None]
    flash_noise = fractal(cell, 5, 4, 2)
    angle = np.arctan2(y, x)
    rays = 0.55 + 0.45 * np.cos(angle * 7 + flash_noise * 5) * np.cos(angle * 4 - flash_noise * 3)
    flash = (np.exp(-r * r * 5.5) + 0.9 * np.exp(-(r / (0.32 + 0.38 * rays)) ** 2 * 2.6) * (0.5 + flash_noise)) * rim
    flash = np.clip(flash, 0, 1.4)[..., None] * np.array([1.0, 0.50, 0.14])
    flash += (np.exp(-r * r * 22) * 0.9)[..., None] * np.array([1.0, 0.92, 0.72])
    ignition = (np.exp(-((r - 0.40) / 0.24) ** 2) * 0.34 * (0.3 + flash_noise) + np.exp(-r * r * 9)) * rim
    ignition = ignition[..., None] * np.array([0.42, 0.72, 1.0])
    rows = [blob(5.2, [0.09, 0.34, 1.0]), blob(8.5, [0.80, 0.93, 1.0]), lick(7), lick(41), blob(4.6, [1.0, 0.34, 0.07]), shock,
            spark, blob(4.4, [1.0, 0.42, 0.12]), blob(4.8, [1.0, 0.035, 0.02]), blob(6.5, [0.86, 0.93, 1.0]), wind, ring, flash, ignition]
    for row, sprite in enumerate(rows):
        for level in range(count):
            strength = ((level + 1) / count) ** 1.6
            window = (slice(row * cell, (row + 1) * cell), slice(level * cell, (level + 1) * cell))
            atlas[window] = sprite * strength
    atlas[14 * cell:16 * cell, :4 * cell] = beam(4 * cell, 2 * cell)
    atlas = np.clip(atlas, 0, 1)
    peak = np.sqrt(atlas.max(axis=2))
    save("fx_glow.png", encode(atlas / np.maximum(peak, 1e-4)[..., None]), peak)


def detail_atlas(cell=128):
    rgb = np.full((cell * 8, cell * 8, 3), 0.5)
    alpha = np.zeros((cell * 8, cell * 8))
    axis = (np.arange(cell) + 0.5) / cell * 2 - 1
    y, x = np.meshgrid(axis, axis, indexing="ij")
    r = np.sqrt(x * x + y * y)
    angle = np.arctan2(y, x)
    tone = 0.055 + 0.30 * np.exp(-((r - 0.90) / 0.035) ** 2) + 0.17 * np.exp(-((r - 0.62) / 0.20) ** 2) + 0.10 * np.exp(-((r - 0.30) / 0.10) ** 2) + 0.22 * np.exp(-((r - 0.12) / 0.06) ** 2)
    rings = np.interp(r, np.linspace(0, 1, 96), gaussian_filter(rng.random(96), 0.8) - 0.5)
    sweep = 0.5 + 0.5 * np.cos(angle * 2 - 0.9)
    tone = np.clip(tone + rings * 0.05, 0.02, 1) * (0.62 + 0.62 * sweep ** 3) * 0.42
    metals = [[0.98, 1.0, 1.04], [1.55, 1.58, 1.62], [1.9, 1.22, 0.60], [3.1, 2.95, 2.55]]
    for row, metal in enumerate(metals):
        for level in range(8):
            window = (slice(row * cell, (row + 1) * cell), slice(level * cell, (level + 1) * cell))
            rgb[window] = np.clip(tone[..., None] * np.array(metal), 0, 1)
            alpha[window] = smooth(0.985, 0.94, r) * (level + 1) / 8 * 0.88
    for index in range(4):
        window = (slice(4 * cell, 5 * cell), slice(index * cell, (index + 1) * cell))
        corners = np.sort(rng.uniform(0, 2 * np.pi, 5))
        points = np.stack([np.cos(corners), np.sin(corners)], 1) * rng.uniform(0.45, 0.9, (5, 1))
        inside = np.ones((cell, cell), bool)
        for a, b in zip(points, np.roll(points, -1, 0)):
            inside &= (b[0] - a[0]) * (y - a[1]) - (b[1] - a[1]) * (x - a[0]) > 0
        rgb[window] = 0.10 + 0.10 * index
        alpha[window] = gaussian_filter(inside.astype(float), 1.5)
    save("fx_detail.png", encode(rgb), alpha)


def skid(width=128, height=256):
    grid = fractal(256, 8, 4, 2)
    across = (np.arange(width) + 0.5) / width * 2 - 1
    ribs = 0.80 + 0.20 * np.cos(across * np.pi * 5) + (np.interp(across, np.linspace(-1, 1, 24), rng.random(24)) - 0.5) * 0.24
    shape = smooth(1.0, 0.80, np.abs(across)) * np.clip(ribs, 0, 1) * (0.84 + 0.16 * np.abs(across) ** 2)
    strength = (np.arange(height) + 0.5) / height
    alpha = strength[:, None] * shape[None, :]
    del grid
    save("fx_skid.png", np.full((height, width, 3), encode(np.array(0.006))), alpha)


sheets = {"smoke": smoke_atlas, "glow": glow_atlas, "detail": detail_atlas, "skid": skid}
for sheet in sys.argv[2:] or sheets:
    sheets[sheet]()
