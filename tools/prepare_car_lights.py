import sys
from pathlib import Path

import numpy as np
from scipy.ndimage import gaussian_filter1d

racing = Path(sys.argv[1])
WIDTH, HEIGHT = 512, 256
SCENES = {
    "coast_sky": dict(road=0.050, tint=(1.0, 0.96, 0.92), wall=0.16, height=(3.0, 13.0), contrast=1.55, seed=3, lamps=0, gain=1.0),
    "alpine_morning": dict(road=0.055, tint=(0.97, 1.0, 1.04), wall=0.10, height=(4.0, 17.0), contrast=1.25, seed=8, lamps=0, gain=0.74),
    "desert_canyon": dict(road=0.055, tint=(1.04, 0.98, 0.92), wall=0.20, height=(3.0, 20.0), contrast=1.35, seed=5, lamps=0, gain=0.80),
    "harbor_dusk": dict(road=0.050, tint=(1.0, 0.97, 0.95), wall=0.08, height=(3.0, 15.0), contrast=1.15, seed=11, lamps=26, gain=0.92),
}


def read(path):
    data = path.read_bytes()
    start = data.index(b"\n\n") + 2
    end = data.index(b"\n", start)
    height, width = [int(value) for value in data[start:end].split()[1::2]]
    raw = np.frombuffer(data, np.uint8)
    at = end + 1
    pixels = np.zeros((height, width, 4), np.uint8)
    if raw[at] != 2 or raw[at + 1] != 2:
        pixels = raw[at:at + height * width * 4].reshape(height, width, 4)
    else:
        for row in range(height):
            at += 4
            for channel in range(4):
                column = 0
                while column < width:
                    count = int(raw[at])
                    at += 1
                    if count > 128:
                        pixels[row, column:column + count - 128, channel] = raw[at]
                        at += 1
                        column += count - 128
                    else:
                        pixels[row, column:column + count, channel] = raw[at:at + count]
                        at += count
                        column += count
    return pixels[..., :3] * np.ldexp(1.0, pixels[..., 3].astype(int) - 136)[..., None]


def write(path, image):
    peak = image.max(axis=2)
    fraction, exponent = np.frexp(np.maximum(peak, 1e-9))
    pixels = np.zeros((HEIGHT, WIDTH, 4), np.uint8)
    pixels[..., :3] = np.clip(image * (fraction * 256 / np.maximum(peak, 1e-9))[..., None], 0, 255)
    pixels[..., 3] = exponent + 128
    path.parent.mkdir(exist_ok=True)
    path.write_bytes(b"#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y %d +X %d\n" % (HEIGHT, WIDTH) + pixels.tobytes())


def shrink(image):
    rows, columns = image.shape[0] // HEIGHT, image.shape[1] // WIDTH
    return image.reshape(HEIGHT, rows, WIDTH, columns, 3).mean(axis=(1, 3))


def smooth(low, high, value):
    t = np.clip((value - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def skyline(rng, low, high):
    line = np.full(WIDTH, low)
    at = 0
    while at < WIDTH:
        span = int(rng.integers(5, 26))
        if rng.random() < 0.72:
            line[at:at + span] = rng.uniform(low, high) * (1 if rng.random() < 0.7 else 0.55)
        at += span
    ripple = np.interp(np.arange(WIDTH), np.linspace(0, WIDTH, 129), np.append(noise := rng.uniform(-1, 1, 128), noise[0]))
    return np.maximum(gaussian_filter1d(line, 0.8, mode="wrap") + ripple * 0.8, 0.4)


luma = np.array([0.2126, 0.7152, 0.0722])
elevation = (90 - (np.arange(HEIGHT) + 0.5) / HEIGHT * 180)[:, None]
for name, scene in SCENES.items():
    rng = np.random.default_rng(scene["seed"])
    sky = shrink(read(racing / f"{name}.skybox" / f"{name}.hdr"))
    upper = sky[:HEIGHT // 2]
    level = float(np.median((upper * luma).sum(axis=-1)))
    lit = (sky * luma).sum(axis=-1)
    curve = np.where(lit < level * 6, (np.maximum(lit, 1e-5) / level) ** (scene["contrast"] - 1), 6 ** (scene["contrast"] - 1))
    image = sky * curve[..., None]
    ground = np.array(scene["tint"]) * scene["road"] * max(level, 0.12) / 0.30
    haze = np.exp(elevation / 7.0)
    near = sky[HEIGHT // 2 - 6:HEIGHT // 2].mean(axis=(0, 1))
    road = ground[None, None] * (1 + 0.35 * np.cos(np.arange(WIDTH) / WIDTH * 4 * np.pi))[None, :, None] + near[None, None] * 0.10 * haze[..., None]
    image = np.where((elevation < 0)[..., None], road, image)
    if scene["wall"] is not None:
        top = skyline(rng, *scene["height"])[None]
        cover = smooth(0.5, -0.5, elevation - top) * (elevation > -0.6)
        facing = np.clip(np.roll(gaussian_filter1d(upper[-40:].max(axis=(0, 2)), 30, mode="wrap"), WIDTH // 2), 0, level * 5)
        shade = 0.7 + 0.6 * np.repeat(rng.random(WIDTH // 8), 8)[None]
        side = np.array(scene["tint"]) * scene["wall"] * (level + 0.25 * facing[None, :, None]) * shade[..., None]
        image = image * (1 - cover[..., None]) + side * cover[..., None]
    for _ in range(scene["lamps"]):
        x, y = rng.uniform(0, WIDTH), HEIGHT / 2 - rng.uniform(5, 46)
        across = (np.arange(WIDTH) - x + WIDTH / 2) % WIDTH - WIDTH / 2
        spot = np.exp(-(across / rng.uniform(3.0, 11.0)) ** 4)[None] * np.exp(-((np.arange(HEIGHT) - y) / 1.5) ** 4)[:, None]
        image += spot[..., None] * np.array([[1.0, 0.86, 0.66], [0.82, 0.92, 1.0]][rng.integers(0, 2)]) * rng.uniform(2.5, 5)
    write(racing / f"car_{name}.skybox" / f"car_{name}.hdr", np.clip(image * scene["gain"], 0, 60))
    print(name, "sky", round(level, 3), "mean", image.mean(axis=(0, 1)).round(3))
