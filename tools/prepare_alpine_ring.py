import os
import subprocess
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

WORK, OUT = sys.argv[1], sys.argv[2]
EXPOSURE = 1.12
LAYERS = {"near": (-9.0, 18.0, 640), "far": (-13.0, 32.0, 1024)}
SUN = np.array([-0.85, -0.53])


def encode(linear):
    linear = np.clip(linear, 0, 1)
    return np.where(linear <= 0.0031308, linear * 12.92, 1.055 * linear ** (1 / 2.4) - 0.055)


def build(layer):
    low, high, tall_out = LAYERS[layer]
    color, aside, measure = np.load(f"{WORK}/{layer}.npy").astype(np.float32), np.load(f"{WORK}/{layer}_side.npy").astype(np.float32), np.load(f"{WORK}/{layer}_depth.npy")
    tall, wide = color.shape[:2]
    bearing = ((np.arange(wide) + 0.5) / wide - 0.5) * 360
    share = np.clip((bearing + 55) / 35, 0, 1) * np.clip((172 - bearing) / 30, 0, 1)
    color += (aside - color) * share[None, :, None]
    alpha, far, level = color[..., 3], measure[..., 0], measure[..., 1]
    rise = high - (np.arange(tall) + 0.5) / tall * (high - low)
    turn = ((np.arange(wide) + 0.5) / wide - 0.5) * 2 * np.pi
    valid = (alpha > 0.5) & (far > 1)
    rgb = color[..., :3] / np.maximum(alpha, 0.05)[..., None] * EXPOSURE
    lit = np.clip((rgb.mean(-1, keepdims=True) - 0.10) / 0.42, 0, 1)
    rgb = rgb * (np.array([0.88, 0.95, 1.06]) * (1 - lit) + np.array([1.52, 1.24, 0.92]) * lit)
    rgb = rgb / (1 + rgb.max(-1, keepdims=True) * 0.30)
    ground = valid & ((level > -0.19) | (level < -0.26)) & (far < 900)
    lowest = np.where(ground.any(0), tall - 1 - ground[::-1].argmax(0), 0)
    raised = level[lowest, np.arange(wide)] > 3
    valid &= ~(raised[None] & (np.arange(tall)[:, None] > lowest[None]))
    index = ndimage.distance_transform_edt(~valid, return_distances=False, return_indices=True)
    rgb, far, level = rgb[index[0], index[1]], far[index[0], index[1]], level[index[0], index[1]]
    water = ((level < -0.19) & (level > -0.26) & valid)[..., None]
    rgb = np.where(water, rgb * 0.30 + np.array([0.10, 0.17, 0.24]), rgb)
    facing = np.clip(np.sin(turn) * SUN[0] + np.cos(turn) * SUN[1], 0, 1)[None, :, None] ** 2.2
    air = np.array([0.36, 0.52, 0.80]) * (1 - facing * 0.8) + np.array([1.55, 1.16, 0.80]) * facing * 0.8
    rgb = np.where((water[..., 0] & (far > 2400) | (far > 3500) & (level < 6))[..., None], air * 0.8, rgb)
    haze = (1 - np.exp(-np.maximum(far - 250, 0) / (7000 - 4900 * facing[..., 0])))[..., None]
    rgb = rgb * (1 - haze) + air * haze * 0.86
    drift = ndimage.gaussian_filter(np.random.default_rng(3).random((64, 512)), 2.2, mode="wrap")
    drift = (drift - drift.min()) / (drift.max() - drift.min())
    drift = ndimage.zoom(drift, (tall / 64, wide / 512), order=1)
    base = 40.0
    start, end = np.exp(-26 / base), np.exp(-np.clip(level, 0, 2000) / base)
    gap = np.where(np.abs(level - 26) < 1, 1, level - 26)
    sink = np.where(np.abs(level - 26) < 1, start, base * (start - end) / gap)
    mist = (1 - np.exp(-np.maximum(far - 330, 0) * sink * (0.40 + 2.2 * drift) / 1000))[..., None] * 0.80
    rgb = rgb * (1 - mist) + (air * 0.62 + np.array([0.24, 0.23, 0.22])) * mist
    rows = np.arange(tall)[:, None]
    any_row = valid.any(0)
    top = np.where(any_row, valid.argmax(0), tall - 1)
    under = np.where(any_row, tall - 1 - valid[::-1].argmax(0), tall - 1)
    under = ndimage.median_filter(under, 181, mode="wrap")
    under = np.minimum(under, ndimage.minimum_filter1d(under, 9, mode="wrap")) - 3
    beyond = rows > under[None]
    fill = rgb[np.clip(under - 14, 0, tall - 1), np.arange(wide)] * 0.6 + rgb[np.clip(under - 30, 0, tall - 1), np.arange(wide)] * 0.4
    fill = ndimage.gaussian_filter1d(fill, wide / 90, axis=0, mode="wrap")
    grain = ndimage.gaussian_filter(np.random.default_rng(8).random((tall, wide)), (3.2, 1.1), mode="wrap") - 0.5
    lower = np.clip((rows - under[None]) / 220, 0, 1)[..., None]
    rgb = np.where(beyond[..., None], fill[None] * (0.96 - lower * 0.35 + grain[..., None] * 1.6), rgb)
    cover = np.maximum(np.where(rows > top[None] + 3, 1.0, 0.0), np.clip(alpha, 0, 1))
    if layer == "near":
        cover = np.where(beyond, 1.0, np.where(rows > top[None] + 46, 1.0, np.clip(alpha, 0, 1)))
        names, _ = ndimage.label(cover > 0.5)
        sizes = np.bincount(names.ravel())
        cover = np.where((sizes[names] < 1500) & (names > 0), 0, cover)
    sheet = np.dstack([encode(rgb), np.maximum(cover, 1 / 255)])
    for quarter in range(4):
        part = sheet[:, quarter * wide // 4:(quarter + 1) * wide // 4]
        picture = Image.fromarray((np.clip(part, 0, 1) * 255 + 0.5).astype(np.uint8))
        if picture.size != (2048, tall_out):
            picture = picture.resize((2048, tall_out), Image.LANCZOS)
        picture.save(f"{WORK}/{layer}_{quarter}.png")
        subprocess.run(["sips", "-s", "format", "heic", "-s", "formatOptions", "74", f"{WORK}/{layer}_{quarter}.png", "--out", f"{OUT}/alpine_{layer}_{quarter}.heic"], check=True, stdout=subprocess.DEVNULL)
        print(layer, quarter, os.path.getsize(f"{OUT}/alpine_{layer}_{quarter}.heic") // 1024, "KB")
    return rgb, cover


def mirror(far, cover):
    sky = np.load(f"{WORK}/sky_small.npy")[: 256]
    strip = sky.copy()
    tall, wide = far.shape[:2]
    for row in range(256):
        lift = 45 - (row + 0.5) / 256 * 45
        line = int((32.0 - lift) / 45 * tall)
        if 0 <= line < tall:
            part = far[line].reshape(1024 * 2, wide // 2048, 3).mean(1)
            share = cover[line].reshape(1024 * 2, wide // 2048).mean(1)[:, None]
            strip[row] = strip[row] * (1 - share) + part * share
    strip = ndimage.gaussian_filter(strip, (1.2, 1.2, 0), mode=("nearest", "wrap", "nearest"))
    Image.fromarray((encode(strip / 1.6) * 255 + 0.5).astype(np.uint8)).save(f"{OUT}/alpine_mirror.jpg", quality=86)


if __name__ == "__main__":
    build("near")
    mirror(*build("far"))
