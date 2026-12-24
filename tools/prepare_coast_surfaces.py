import os
import sys

import numpy as np
from PIL import Image

SIZE = 1024


def surface(rng, wind, low, high, spread):
    freq = np.fft.fftfreq(SIZE) * SIZE
    kx, ky = np.meshgrid(freq, freq)
    k = np.hypot(kx, ky)
    k[0, 0] = 1
    along = (kx * np.cos(wind) + ky * np.sin(wind)) / k
    energy = np.exp(-(low / k) ** 2) * np.exp(-(k / high) ** 2) / k ** 1.65 * np.abs(along) ** spread
    energy[0, 0] = 0
    turn = np.exp(2j * np.pi * rng.random((SIZE, SIZE)))
    field = np.fft.ifft2(energy * turn).real
    return field / field.std()


def lace(rng, cells):
    seeds = rng.random((cells, cells, 2))
    axis = (np.arange(SIZE) + 0.5) / SIZE * cells
    gx, gy = np.meshgrid(axis, axis)
    ix, iy = gx.astype(int), gy.astype(int)
    first, second = np.full(gx.shape, 9.0), np.full(gx.shape, 9.0)
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            s = seeds[(iy + dy) % cells, (ix + dx) % cells]
            gap = np.hypot(ix + dx + s[..., 0] - gx, iy + dy + s[..., 1] - gy)
            second = np.where(gap < first, first, np.minimum(second, gap))
            first = np.minimum(first, gap)
    return second - first


def noise(rng, slope, stretch=1.0, low=2.0):
    fy, fx = np.fft.fftfreq(SIZE)[:, None] * SIZE, np.fft.rfftfreq(SIZE)[None] * SIZE
    f = np.sqrt((fx * stretch) ** 2 + fy ** 2)
    out = np.fft.irfft2(np.fft.rfft2(rng.normal(size=(SIZE, SIZE))) * (f * f + low * low) ** (-slope / 2), s=(SIZE, SIZE))
    return (out - out.mean()) / out.std()


def slabs(rng, across, down, warp):
    seeds, tilt, level = rng.random((down, across, 2)), rng.normal(size=(down, across, 2)), rng.normal(size=(down, across))
    axis = (np.arange(SIZE) + 0.5) / SIZE
    gx, gy = np.meshgrid(axis, axis)
    gx, gy = (gx + warp[0]) * across, (gy + warp[1]) * down
    ix, iy = np.floor(gx).astype(int), np.floor(gy).astype(int)
    first, second = np.full(gx.shape, 9.0), np.full(gx.shape, 9.0)
    plane = np.zeros(gx.shape)
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            r, c = (iy + dy) % down, (ix + dx) % across
            px, py = ix + dx + seeds[r, c, 0] - gx, iy + dy + seeds[r, c, 1] - gy
            gap = np.hypot(px, py)
            near = gap < first
            second = np.where(near, first, np.minimum(second, gap))
            plane = np.where(near, level[r, c] + tilt[r, c, 0] * px + tilt[r, c, 1] * py, plane)
            first = np.where(near, gap, first)
    return plane, second - first


def cliff(diff, relief):
    rng = np.random.default_rng(4117)
    warp = noise(rng, 2.6) * 0.020, noise(rng, 2.6) * 0.020
    fine = noise(rng, 1.7, low=6) * 0.008, noise(rng, 1.7, low=6) * 0.008
    big, gap = slabs(rng, 5, 4, (warp[0] + fine[0], warp[1] + fine[1]))
    small, chip = slabs(rng, 13, 11, (warp[0] * 1.4 + fine[0], warp[1] * 1.4 + fine[1]))
    grit, chalk = noise(rng, 1.35, low=10), noise(rng, 2.4, 0.35, 3)
    rough = noise(rng, 2.0, low=4)
    crack = np.exp(-gap / 0.036) * np.clip(0.55 + rough * 0.5, 0.1, 1) + np.exp(-chip / 0.045) * 0.36 * np.clip(rough + 0.4, 0, 1)
    height = big * 0.85 + small * 0.30 + rough * 0.22 + grit * 0.060 + chalk * 0.12 - crack * 1.5
    sx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) / 2 * 16
    sy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) / 2 * 16
    keep = 1 / np.sqrt(1 + sx * sx + sy * sy)
    def blur(image, size):
        f = np.sqrt(np.fft.fftfreq(SIZE)[:, None] ** 2 + np.fft.rfftfreq(SIZE)[None] ** 2) * SIZE
        return np.fft.irfft2(np.fft.rfft2(image) * np.exp(-(f / size) ** 2), s=(SIZE, SIZE))
    hollow = np.clip((blur(height, 14) - height) * 0.62, -0.6, 1.4) + np.clip((blur(height, 60) - height) * 1.0, -0.4, 1)
    cavity = np.clip(0.86 - hollow * 0.62, 0.10, 1)
    Image.fromarray((np.stack([0.5 - sx * keep * 0.5, 0.5 + sy * keep * 0.5, cavity], -1) * 255 + 0.5).clip(0, 255).astype(np.uint8)).save(relief, quality=92, subsampling=0)
    ochre = np.clip(noise(rng, 2.6, 0.6, 2) * 0.35 + big * 0.14 + 0.38, 0, 1)[..., None]
    stain = np.clip(noise(rng, 2.0, 5.0, 3) * 0.5 - 0.15, 0, 1)[..., None]
    grey = np.clip(noise(rng, 2.2, low=5) * 0.55 - 0.35, 0, 1)[..., None]
    stone = np.array([0.335, 0.285, 0.232]) * (1 - ochre) + np.array([0.385, 0.268, 0.168]) * ochre
    stone = stone * (1 - stain * 0.45) + np.array([0.150, 0.120, 0.098]) * stain * 0.45
    stone = stone * (1 - grey * 0.5) + np.array([0.330, 0.325, 0.300]) * grey * 0.5
    light = (0.34 + 0.72 * cavity ** 1.5)[..., None] * (1 + small * 0.045 + grit * 0.055 + big * 0.05)[..., None]
    Image.fromarray((np.clip(stone * light, 0, 1) ** 0.4545 * 255 + 0.5).astype(np.uint8)).save(diff, quality=90)


def waves(target):
    rng = np.random.default_rng(88)
    swell = surface(rng, 0.35, 3, 90, 1.2)
    chop = surface(rng, 1.1, 14, 240, 0.4)
    height = swell + chop * 0.35
    sx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) / 2
    sy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) / 2
    lean = np.stack([sx, sy], -1)
    lean = np.clip(lean / (lean.std() * 5.2) + 0.5, 0, 1)
    bend = (surface(rng, 0, 2, 26, 0) * 16).astype(int), (surface(rng, 0, 2, 26, 0) * 16).astype(int)
    rows, columns = np.indices((SIZE, SIZE))
    net = np.zeros((SIZE, SIZE))
    for cells, share in ((9, 0.42), (21, 0.33), (47, 0.25)):
        web = lace(rng, cells)[(rows + bend[0]) % SIZE, (columns + bend[1]) % SIZE]
        net += share * np.exp(-web * 7.5)
    patches = surface(rng, 0, 1.5, 12, 0)
    net = net * np.clip(0.75 + patches * 0.35, 0.15, 1.5)
    net = np.clip(net / np.percentile(net, 99.3), 0, 1) ** 0.8
    sheet = np.concatenate([lean, net[..., None]], -1)
    Image.fromarray((sheet * 255 + 0.5).astype(np.uint8)).save(target, quality=90, subsampling=0)


if __name__ == "__main__":
    folder = sys.argv[1]
    waves(os.path.join(folder, "coast_waves.jpg"))
    cliff(os.path.join(folder, "coast_rock.jpg"), os.path.join(folder, "coast_rock_norm.jpg"))
