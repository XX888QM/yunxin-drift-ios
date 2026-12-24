import os
import sys

import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage
from scipy.spatial import cKDTree

SIZE = 1024
rng = np.random.default_rng(20261223)


def spectrum(size, low, high, slope=1.0, stretch=(1.0, 1.0)):
    fx = np.fft.fftfreq(size)[None, :] * size * stretch[0]
    fy = np.fft.fftfreq(size)[:, None] * size * stretch[1]
    radius = np.sqrt(fx * fx + fy * fy)
    band = np.where((radius >= low) & (radius <= high), 1 / np.maximum(radius, 1) ** slope, 0)
    field = np.fft.ifft2(np.fft.fft2(rng.standard_normal((size, size))) * band).real
    return field / field.std()


def unit(field, spread=2.2):
    return np.clip(field / (2 * spread) + 0.5, 0, 1)


def cells(size, count, jitter=1.0):
    side = int(np.sqrt(count))
    grid = np.stack(np.meshgrid(np.arange(side), np.arange(side)), -1).reshape(-1, 2) + 0.5
    points = ((grid + (rng.random(grid.shape) - 0.5) * jitter) / side * size) % size
    tree = cKDTree(points, boxsize=size)
    y, x = np.mgrid[0:size, 0:size]
    distance, index = tree.query(np.stack([x.ravel() + 0.5, y.ravel() + 0.5], -1) % size, k=2, workers=-1)
    return distance.reshape(size, size, 2), index[:, 0].reshape(size, size), len(points), size / side


def normals(height, strength):
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    length = np.sqrt(dx * dx + dy * dy + 1)
    return -dx / length, dy / length


def srgb(linear):
    linear = np.clip(linear, 0, 1)
    return np.where(linear <= 0.0031308, linear * 12.92, 1.055 * linear ** (1 / 2.4) - 0.055)


def save(folder, name, channels, quality=90):
    data = np.stack([np.broadcast_to(c, channels[0].shape) for c in channels], -1)
    Image.fromarray((np.clip(data, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(folder, name), quality=quality, subsampling=0)


def pack(folder, name, height, strength, roughness):
    nx, ny = normals(height, strength)
    save(folder, name, [nx * 0.5 + 0.5, ny * 0.5 + 0.5, roughness], 92)


def aggregate(count, coverage, dome):
    distance, index, total, pitch = cells(SIZE, count)
    size = rng.random(total)
    edge = (distance[..., 1] - distance[..., 0]) / pitch
    kept = size[index] < coverage
    body = np.clip(edge / dome, 0, 1) ** 0.6 * kept
    return body, index, total


def asphalt(folder):
    coarse, first, total = aggregate(34_000, 0.78, 0.42)
    fine, second, small = aggregate(120_000, 0.7, 0.5)
    lift = rng.random(total)[first]
    height = coarse * (0.55 + 0.45 * lift) + fine * 0.28 * (1 - coarse) + spectrum(SIZE, 60, 400, 0.4) * 0.035
    height = ndimage.gaussian_filter(height, 0.55, mode="wrap")
    shade = 0.105 + 0.23 * rng.random(total)[first] ** 1.9
    tiny = 0.10 + 0.15 * rng.random(small)[second] ** 1.5
    binder = 0.072 + 0.012 * spectrum(SIZE, 8, 200, 0.5)
    tone = binder * (1 - fine) + tiny * fine
    tone = tone * (1 - coarse) + shade * coarse
    tone *= 1 + 0.035 * spectrum(SIZE, 2, 12, 1.0)
    warm = (rng.random(total)[first] - 0.5) * 0.10 * coarse
    base = tone * 0.98
    save(folder, "road_asphalt_diff.jpg", [srgb(base * (1.02 + warm)), srgb(base), srgb(base * (0.985 - warm))])
    rough = 0.90 - 0.17 * coarse * lift + 0.02 * spectrum(SIZE, 6, 60, 0.6)
    pack(folder, "road_asphalt_norm.jpg", height, 2.1, rough)


def cracks(size, count, width):
    distance, _, _, pitch = cells(size, count)
    warp = spectrum(size, 3, 60, 0.9) * 0.10
    edge = (distance[..., 1] - distance[..., 0]) / pitch + warp * 0.35
    return np.clip(1 - np.abs(edge) / width, 0, 1)


def macro(folder):
    blotch = unit(0.8 * spectrum(SIZE, 1, 9, 1.1) + 0.35 * spectrum(SIZE, 9, 80, 0.9))
    gate = np.clip(spectrum(SIZE, 1, 5, 0.8) - 0.75, 0, 1)
    vein = np.maximum(cracks(SIZE, 81, 0.018), 0.6 * cracks(SIZE, 400, 0.02)) * np.clip(gate * 2.2, 0, 1)
    vein = ndimage.gaussian_filter(vein, 0.7, mode="wrap")
    streak = unit(spectrum(SIZE, 4, 300, 0.75, stretch=(1.0, 14.0)), 2.0)
    save(folder, "road_macro.jpg", [blotch, np.clip(vein * 1.35, 0, 1), streak], 88)


def gravel(folder):
    coarse, first, total = aggregate(16_000, 0.46, 0.62)
    fine, second, small = aggregate(60_000, 0.8, 0.45)
    height = coarse * (0.5 + 0.5 * rng.random(total)[first]) + 0.3 * fine * (1 - coarse) + 0.05 * spectrum(SIZE, 2, 40, 1)
    height = ndimage.gaussian_filter(height, 0.8, mode="wrap")
    sand = 0.165 + 0.018 * spectrum(SIZE, 2, 90, 0.7)
    grit = 0.13 + 0.17 * rng.random(small)[second]
    stone = 0.14 + 0.30 * rng.random(total)[first] ** 1.4
    tone = (sand * (1 - fine * 0.7) + grit * fine * 0.7) * (1 - coarse) + stone * coarse
    crease = np.clip(1.15 - 1.3 * np.clip(ndimage.gaussian_filter(height, 5, mode="wrap") - height, 0, 1), 0.45, 1.1)
    tone = tone * crease
    hue = (rng.random(total)[first] - 0.4) * 0.16 * coarse
    save(folder, "ground_gravel_diff.jpg", [srgb(tone * (1.08 + hue)), srgb(tone), srgb(tone * (0.86 - hue * 0.6))])
    pack(folder, "ground_gravel_norm.jpg", height, 3.0, np.clip(0.93 - 0.12 * coarse, 0, 1))


def turf(folder):
    canvas = Image.new("RGB", (SIZE, SIZE), (46, 44, 28))
    from PIL import ImageDraw
    relief = Image.new("L", (SIZE, SIZE), 30)
    paint, bump = ImageDraw.Draw(canvas), ImageDraw.Draw(relief)
    clump = unit(spectrum(SIZE, 2, 16, 1.0))
    dry = unit(spectrum(SIZE, 1, 10, 0.9))
    layers = 7
    for layer in range(layers):
        light = 0.42 + 0.58 * layer / (layers - 1)
        for _ in range(9_000):
            x, y = rng.integers(0, SIZE, 2)
            if clump[y, x] < 0.02 + 0.06 * layer * rng.random():
                continue
            angle = rng.normal(np.pi / 2, 1.1)
            reach = rng.uniform(10, 25)
            dx, dy = np.cos(angle) * reach, np.sin(angle) * reach
            bend = rng.normal(0, 5)
            straw = np.clip(dry[y, x] * 0.75 + rng.normal(0, 0.16) - 0.08, 0, 1)
            green = np.array([66, 92, 34]) * (1 - straw) + np.array([139, 126, 72]) * straw
            color = tuple(int(np.clip(v * light * rng.uniform(0.82, 1.16), 0, 255)) for v in green)
            level = int(40 + 200 * light * rng.uniform(0.8, 1))
            path = [(x, y), (x + dx * 0.5 + bend, y + dy * 0.5), (x + dx, y + dy)]
            for ox in (-SIZE, 0, SIZE):
                for oy in (-SIZE, 0, SIZE):
                    moved = [(px + ox, py + oy) for px, py in path]
                    if max(p[0] for p in moved) < -4 or min(p[0] for p in moved) > SIZE + 4:
                        continue
                    if max(p[1] for p in moved) < -4 or min(p[1] for p in moved) > SIZE + 4:
                        continue
                    paint.line(moved, fill=color, width=2)
                    bump.line(moved, fill=level, width=2)
    color = np.asarray(canvas.filter(ImageFilter.GaussianBlur(0.5)), dtype=float) / 255
    height = ndimage.gaussian_filter(np.asarray(relief, dtype=float) / 255, 1.0, mode="wrap")
    save(folder, "ground_turf_diff.jpg", [color[..., 0], color[..., 1], color[..., 2]], 88)
    pack(folder, "ground_turf_norm.jpg", height, 2.2, np.full((SIZE, SIZE), 0.93))


def relief_from(folder, source, target, strength, roughness):
    image = np.asarray(Image.open(os.path.join(folder, source)).convert("L").resize((SIZE, SIZE)), dtype=float) / 255
    height = ndimage.gaussian_filter(image, 1.0, mode="wrap") + 1.6 * ndimage.gaussian_filter(image, 6, mode="wrap")
    pack(folder, target, height, strength, np.full((SIZE, SIZE), roughness))


def level(folder, source, target, keep, contrast):
    image = np.asarray(Image.open(os.path.join(folder, source)).convert("RGB").resize((SIZE, SIZE)), dtype=float) / 255
    linear = np.where(image <= 0.04045, image / 12.92, ((image + 0.055) / 1.055) ** 2.4)
    slow = np.stack([ndimage.gaussian_filter(linear[..., c], 46, mode="wrap") for c in range(3)], -1)
    mean = linear.mean((0, 1))
    even = mean * (1 + (linear / slow - 1) * contrast) * (slow / mean) ** keep
    half = SIZE // 2
    ramp = np.clip((np.abs(np.arange(SIZE) - half) / half - 0.72) / 0.28, 0, 1)
    ramp = ramp * ramp * (3 - 2 * ramp)
    for axis in (0, 1):
        weight = ramp[:, None, None] if axis == 0 else ramp[None, :, None]
        even = even * (1 - weight) + np.roll(even, half, axis) * weight
    save(folder, target, [srgb(even[..., 0]), srgb(even[..., 1]), srgb(even[..., 2])], 88)


def hardware(folder):
    brushed = spectrum(SIZE, 2, 400, 0.8, stretch=(0.05, 1.0))
    stain = np.clip(spectrum(SIZE, 2, 60, 1.0, stretch=(1.0, 0.25)) - 0.9, 0, 1)
    spangle = rng.random(4_096)[cells(SIZE, 4_096)[1]]
    tone = 0.46 + 0.02 * brushed + 0.035 * (spangle - 0.5) - 0.16 * stain
    save(folder, "kit_steel_diff.jpg", [srgb(tone * (1 + 0.10 * stain)), srgb(tone), srgb(tone * (1.03 - 0.12 * stain))], 86)
    x = np.arange(SIZE)[None, :] / SIZE
    ridge = np.clip(0.5 + 0.9 * np.cos(x * 2 * np.pi * 24), 0, 1) * np.ones((SIZE // 4, 1))
    grain = spectrum(SIZE, 60, 400, 0.4)[: SIZE // 4] * 0.05
    height = ndimage.gaussian_filter(ridge * 1.1 + grain, 2.0, mode="wrap")
    pack(folder, "road_kerb_norm.jpg", height, 1.0, np.full_like(height, 0.62))
    wave = (x * 8) % 1
    rib = np.interp(wave, [0, 0.10, 0.18, 0.52, 0.60, 1.0], [0, 0, 1, 1, 0, 0]) * np.ones((SIZE, 1))
    dents = ndimage.gaussian_filter(spectrum(SIZE, 1, 8, 1.0), 6, mode="wrap") * 0.25
    pack(folder, "kit_container_norm.jpg", ndimage.gaussian_filter(rib * 9 + dents, 1.4, mode="wrap"), 1.0, np.full((SIZE, SIZE), 0.55))
    drip = np.clip(spectrum(SIZE, 3, 300, 0.7, stretch=(1.0, 9.0)) - 1.1, 0, 1)
    rust = np.clip(spectrum(SIZE, 3, 120, 0.9) - 1.5, 0, 1)
    shade = 0.86 - 0.12 * rib + 0.03 * spectrum(SIZE, 2, 40, 1.0)
    save(folder, "kit_container_diff.jpg", [srgb(shade * (1 - 0.35 * drip - 0.35 * rust)), srgb(shade * (1 - 0.45 * drip - 0.60 * rust)), srgb(shade * (1 - 0.5 * drip - 0.72 * rust))], 86)


if __name__ == "__main__":
    out = sys.argv[1]
    chosen = sys.argv[2:] or ["asphalt", "macro", "gravel", "turf", "level", "relief", "hardware"]
    if "asphalt" in chosen: asphalt(out)
    if "macro" in chosen: macro(out)
    if "gravel" in chosen: gravel(out)
    if "turf" in chosen: turf(out)
    if "hardware" in chosen: hardware(out)
    if "level" in chosen:
        level(out, os.path.join(os.path.dirname(os.path.abspath(__file__)), "sand_diff.jpg"), "ground_sand_diff.jpg", 0.05, 1.5)
        level(out, "concrete_diff.jpg", "ground_concrete_diff.jpg", 0.1, 1.25)
    if "relief" in chosen:
        relief_from(out, "rock_diff.jpg", "ground_rock_norm.jpg", 5.0, 0.9)
        relief_from(out, "ground_sand_diff.jpg", "ground_sand_norm.jpg", 4.0, 0.94)
        relief_from(out, "ground_concrete_diff.jpg", "ground_concrete_norm.jpg", 3.0, 0.8)
