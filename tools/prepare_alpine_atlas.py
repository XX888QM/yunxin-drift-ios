import os
import subprocess
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

WORK, OUT = sys.argv[1], sys.argv[2]
PLACES = {"spruce1": (0, 0, 384, 1024), "spruce2": (384, 0, 320, 1024), "spruce3": (704, 0, 448, 1024), "larch1": (1152, 0, 416, 1024), "spruce4": (1568, 0, 272, 1024), "snag": (1840, 0, 208, 1024),
          "bough1": (0, 1024, 512, 512), "bough2": (512, 1024, 512, 512), "bough3": (1024, 1024, 512, 512), "rose": (1536, 1024, 512, 512),
          "grass": (0, 1536, 512, 512), "meadow": (512, 1536, 512, 512), "fern": (1024, 1536, 512, 512), "mugo": (1536, 1536, 512, 512)}


def encode(linear):
    linear = np.clip(linear, 0, 1)
    return np.where(linear <= 0.0031308, linear * 12.92, 1.055 * linear ** (1 / 2.4) - 0.055)


def bleed(color, solid):
    index = ndimage.distance_transform_edt(~solid, return_distances=False, return_indices=True)
    return color[index[0], index[1]]


def shape(name, alpha):
    spot = np.load(f"{WORK}/{name}_place.npy")[::-1]
    solid = spot[..., 3] > 0.5
    x, y, z = (bleed(spot[..., k], solid) for k in range(3))
    reach = np.array([np.percentile(np.abs(x[r][solid[r]]), 88) if solid[r].sum() > 3 else 0.2 for r in range(x.shape[0])])
    reach = ndimage.gaussian_filter1d(np.maximum(reach, 0.25), 24)[:, None]
    weight = ndimage.gaussian_filter(solid.astype(np.float32), 2.6) + 1e-3
    depth = ndimage.gaussian_filter(np.where(solid, y, 0), 2.6) / weight
    step = 16.4 / 1024
    gx, gz = np.gradient(depth, step, axis=1), -np.gradient(depth, step, axis=0)
    size = np.sqrt(gx * gx + gz * gz + 1)
    fine = np.dstack([gx / size, gz / size, 1 / size])
    round_ = np.dstack([x / reach, np.full_like(x, 0.42), np.clip(-y / reach, 0.05, 1)])
    round_ /= np.linalg.norm(round_, axis=2, keepdims=True)
    normal = round_ * 0.62 + fine * 0.62
    return normal / np.linalg.norm(normal, axis=2, keepdims=True)


sheet, relief = np.zeros((2048, 2048, 4), np.float32), np.zeros((2048, 2048, 3), np.float32) + [0, 0.7, 0.7]
for name, (x, y, w, h) in PLACES.items():
    data = np.load(f"{WORK}/{name}.npy")[::-1]
    alpha = data[..., 3]
    color = data[..., :3] / np.maximum(alpha, 1e-3)[..., None]
    color = bleed(color, alpha > 0.6)
    if name in ("larch1", "bough3"):
        color = color * [0.70, 0.90, 0.92]
    smooth = ndimage.gaussian_filter(color, (12, 12, 0))
    fade = np.clip(alpha * 3, 0, 1)[..., None]
    color = color * fade + smooth * (1 - fade)
    alpha = np.clip(alpha * 1.25, 0, 1)
    alpha[:3], alpha[:, :3], alpha[:, -3:] = 0, 0, 0
    if h == 1024:
        relief[y:y + h, x:x + w] = shape(name, alpha)
    sheet[y:y + h, x:x + w, :3], sheet[y:y + h, x:x + w, 3] = color, alpha
pixels = np.dstack([encode(sheet[..., :3]), np.maximum(sheet[..., 3], 1 / 255)])
Image.fromarray((pixels * 255 + 0.5).astype(np.uint8)).save(f"{WORK}/atlas.png")
subprocess.run(["sips", "-s", "format", "heic", "-s", "formatOptions", "82", f"{WORK}/atlas.png", "--out", f"{OUT}/alpine_plants.heic"], check=True, stdout=subprocess.DEVNULL)
print(os.path.getsize(f"{WORK}/atlas.png"), os.path.getsize(f"{OUT}/alpine_plants.heic"))
bumps = ndimage.gaussian_filter(relief, (0.8, 0.8, 0))[:1024].reshape(512, 2, 1024, 2, 3).mean((1, 3))
Image.fromarray(((np.clip(bumps, -1, 1) * 0.5 + 0.5) * 255 + 0.5).astype(np.uint8)).save(f"{OUT}/alpine_plants_shape.jpg", quality=90)
