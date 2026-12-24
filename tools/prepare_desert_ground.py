import math
import sys

import numpy as np
from PIL import Image

SIZE = 1024
SUN = np.array([-0.75, 0.42, 0.50])
SUN /= np.linalg.norm(SUN)
RNG = np.random.default_rng(14)


def cloud(power, low=1.0, high=400.0, stretch=(1.0, 1.0)):
    k = np.fft.fftfreq(SIZE) * SIZE
    kx, ky = np.meshgrid(k * stretch[0], k * stretch[1])
    r = np.hypot(kx, ky)
    r[0, 0] = 1
    shape = np.where((r >= low) & (r <= high), r ** -power, 0)
    field = np.fft.ifft2(np.fft.fft2(RNG.normal(size=(SIZE, SIZE))) * shape).real
    return field / field.std()


def pebbles(count, radius, soft=0.75):
    y, x = np.mgrid[0:SIZE, 0:SIZE]
    height, tone = np.zeros((SIZE, SIZE)), np.zeros((SIZE, SIZE))
    for _ in range(count):
        r = radius[0] + (radius[1] - radius[0]) * RNG.random() ** 2.6
        cx, cy, turn, flat = RNG.uniform(0, SIZE), RNG.uniform(0, SIZE), RNG.uniform(0, math.pi), RNG.uniform(0.62, 1)
        reach = int(r * 1.8) + 2
        ys, xs = np.arange(int(cy) - reach, int(cy) + reach + 1), np.arange(int(cx) - reach, int(cx) + reach + 1)
        dx, dy = np.meshgrid(xs - cx, ys - cy)
        u, v = dx * math.cos(turn) + dy * math.sin(turn), (-dx * math.sin(turn) + dy * math.cos(turn)) / flat
        lift = np.clip(1 - (np.abs(u) ** 2.4 + np.abs(v) ** 2.4) / r ** 2.4, 0, 1) ** soft * r * 0.62
        grid = np.ix_(ys % SIZE, xs % SIZE)
        above = lift > height[grid]
        height[grid] = np.where(above, lift, height[grid])
        tone[grid] = np.where(above & (lift > 0), RNG.uniform(-1, 1) + 2.5, tone[grid])
    return height, tone


def slopes(height):
    return (np.roll(height, -1, 1) - np.roll(height, 1, 1)) / 2, (np.roll(height, -1, 0) - np.roll(height, 1, 0)) / 2


def shaded(height, strength):
    gx, gy = slopes(height)
    n = np.stack([-gx * strength, np.ones_like(gx), -gy * strength], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return np.clip(n @ SUN, 0, 1) / SUN[1]


def blur(field, radius):
    k = np.fft.fftfreq(SIZE)
    kx, ky = np.meshgrid(k, k)
    return np.fft.ifft2(np.fft.fft2(field) * np.exp(-2 * (math.pi * radius) ** 2 * (kx ** 2 + ky ** 2))).real


def save(path, color, quality=90):
    color = np.clip(color, 0, 1)
    color = np.where(color <= 0.0031308, color * 12.92, 1.055 * np.maximum(color, 1e-6) ** (1 / 2.4) - 0.055)
    Image.fromarray((color * 255 + 0.5).astype(np.uint8)).save(path, quality=quality, subsampling=0)


def normal_map(path, height, strength, rough):
    gx, gy = slopes(height)
    n = np.stack([-gx * strength, gy * strength, np.ones_like(gx)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    out = np.stack([n[..., 0] * 0.5 + 0.5, n[..., 1] * 0.5 + 0.5, np.clip(rough, 0, 1)], -1)
    Image.fromarray((out * 255 + 0.5).astype(np.uint8)).save(path, quality=88, subsampling=0)


def crests(field, lean):
    t = field - np.floor(field)
    return np.where(t < lean, (t / lean) ** 1.35, ((1 - t) / (1 - lean)) ** 1.15)


def dune(folder):
    y, x = np.mgrid[0:SIZE, 0:SIZE] / SIZE
    bend = cloud(2.4, 1, 8) * 0.42 + cloud(2.2, 5, 22) * 0.13
    main = crests(14 * x + 5 * y + bend, 0.72)
    power = np.clip(0.78 + cloud(2.3, 1, 6) * 0.26, 0.25, 1.2)
    fine = crests(66 * x + 31 * y + bend * 3.4 + cloud(2.0, 10, 60) * 0.10, 0.66)
    height = blur(main, 0.9) * 12.5 * power + blur(fine, 0.8) * 1.5 * np.clip(1.15 - main, 0.15, 1) + cloud(1.4, 40, 500) * 0.14
    light = shaded(height, 0.95)
    shut = np.clip(1 - np.clip(blur(height, 7) - height, 0, 6) * 0.075, 0.6, 1)
    grain = cloud(0.4, 160, 512) * 0.030 + cloud(1.6, 3, 60) * 0.040
    color = np.array([0.56, 0.318, 0.158]) * ((0.46 + 0.54 * np.clip(light, 0, 1.75)) * (0.35 + 0.65 * shut) + grain)[..., None]
    dark = np.clip(cloud(1.0, 90, 512) - 2.5, 0, 1)[..., None]
    color = color * (1 - dark * 0.45)
    print("dune mean", color.mean((0, 1)))
    save(folder + "/desert_dune_diff.jpg", color)


def dust(folder):
    size = SIZE // 2
    def tile(field, low, high):
        field = field[::2, ::2]
        lows, highs = np.percentile(field, [low, high])
        return np.clip((field - lows) / (highs - lows), 0, 1)
    snakes = np.abs(cloud(1.2, 5, 90, (1.0, 5.5)))
    ribs = 1 - np.clip(snakes / 0.55, 0, 1)
    streams = blur(ribs * np.clip(0.55 + cloud(2.0, 1, 12, (1.0, 2.4)) * 0.6, 0, 1.2), 1.3)
    puffs = cloud(1.9, 1, 120) + 0.35 * cloud(1.2, 8, 200)
    specks = np.zeros((SIZE, SIZE))
    for _ in range(420):
        specks[RNG.integers(SIZE), RNG.integers(SIZE)] = RNG.uniform(0.3, 1)
    motes = blur(specks, 2.2)
    out = np.stack([tile(streams, 8, 99.6), tile(puffs, 3, 99), np.clip(motes / motes.max() * 1.5, 0, 1)[::2, ::2]], -1)
    Image.fromarray((out * 255 + 0.5).astype(np.uint8)).resize((size, size)).save(folder + "/desert_dust.jpg", quality=90, subsampling=0)


def soil(folder):
    big, tone = pebbles(420, (5, 26))
    small, tint = pebbles(5200, (1.6, 6))
    crust = cloud(1.9, 2, 300)
    height = np.maximum(big, small) + crust * 1.1 + cloud(0.8, 60, 512) * 0.28
    light = shaded(height, 0.55)
    shut = np.clip(1 - np.clip(blur(height, 5) - height, 0, 5) * 0.17, 0.55, 1)
    ground = np.array([0.42, 0.205, 0.110]) * (1 + 0.16 * cloud(2.0, 2, 60) + 0.07 * cloud(0.6, 100, 512))[..., None]
    pale = np.clip(cloud(2.2, 1, 24) * 0.5, 0, 1)[..., None]
    ground = ground * (1 - 0.55 * pale) + np.array([0.52, 0.325, 0.185]) * 0.55 * pale
    stone = np.where(tone > 0, tone - 2.5, tint - 2.5)[..., None]
    rock = np.array([0.40, 0.235, 0.155]) * (1 + 0.38 * stone) + np.array([0.05, 0.035, 0.03]) * np.clip(stone, 0, 1)
    solid = np.clip((np.maximum(big, small) - 0.8) / 1.2, 0, 1)[..., None]
    color = ground * (1 - solid) + rock * solid
    color = color * (0.62 + 0.38 * np.clip(light, 0, 1.8))[..., None] * shut[..., None]
    save(folder + "/desert_soil_diff.jpg", color)
    normal_map(folder + "/desert_soil_norm.jpg", height, 0.42, 0.90 - 0.10 * solid[..., 0] + 0.02 * crust)


dune(sys.argv[1])
dust(sys.argv[1])
soil(sys.argv[1])
