import math
import os
import pathlib
import sys

import numpy as np

SUN_ELEVATION = 9.5
SUN_AZIMUTH = 130.0
LOW, HIGH = -0.8, 21.7
EARTH = 6_360_000.0


def field(shape, slope, stretch, low, seed, high=0.5):
    rows, columns = shape
    noise = np.fft.rfft2(np.random.default_rng(seed).normal(size=shape).astype(np.float32))
    fy, fx = np.fft.fftfreq(rows)[:, None], np.fft.rfftfreq(columns)[None]
    f = np.sqrt((fx * stretch) ** 2 + fy ** 2)
    out = np.fft.irfft2(noise * np.power(f * f + low * low, -slope / 2) * np.exp(-(f / high) ** 4), s=shape)
    return ((out - out.mean()) / out.std()).astype(np.float32)


def fetch(image, x, y):
    rows, columns = image.shape
    x, y = np.asarray(x) - 0.5, np.asarray(y) - 0.5
    fx, fy = np.floor(x), np.floor(y)
    tx, ty = (x - fx).astype(np.float32), (y - fy).astype(np.float32)
    x0, y0 = fx.astype(np.int64) % columns, fy.astype(np.int64) % rows
    x1, y1 = (x0 + 1) % columns, (y0 + 1) % rows
    low = image[y0, x0] * (1 - tx) + image[y0, x1] * tx
    return low * (1 - ty) + (image[y1, x0] * (1 - tx) + image[y1, x1] * tx) * ty


def ramp(low, high, value):
    t = np.clip((value - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def blend(stops, value):
    keys = np.array([key for key, _ in stops], np.float32)
    colors = np.array([color for _, color in stops], np.float32)
    return np.stack([np.interp(value, keys, colors[:, c]) for c in range(3)], -1).astype(np.float32)


SUNWARD = ((0, (1.62, 0.70, 0.25)), (2.5, (1.55, 0.74, 0.28)), (6, (1.24, 0.68, 0.33)), (12, (0.80, 0.56, 0.41)), (20, (0.44, 0.43, 0.45)), (34, (0.21, 0.28, 0.40)), (55, (0.12, 0.18, 0.32)), (90, (0.08, 0.13, 0.26)))
ASIDE = ((0, (0.98, 0.56, 0.42)), (3, (1.00, 0.60, 0.45)), (6, (0.82, 0.56, 0.47)), (11, (0.50, 0.46, 0.50)), (18, (0.27, 0.33, 0.46)), (32, (0.14, 0.21, 0.36)), (90, (0.08, 0.13, 0.26)))
OPPOSITE = ((0, (0.40, 0.32, 0.40)), (2.2, (0.46, 0.34, 0.41)), (5.0, (0.70, 0.42, 0.43)), (8.5, (0.64, 0.44, 0.46)), (14, (0.38, 0.36, 0.47)), (22, (0.22, 0.27, 0.42)), (36, (0.13, 0.19, 0.34)), (90, (0.08, 0.13, 0.26)))


DECKS = ((0.25, 1.05, 0.10, 0.62), (0.95, 2.1, 0.33, 0.30), (2.5, 3.1, 0.61, -0.10), (5.2, 2.2, 0.17, -0.42))


class Clouds:
    def __init__(self):
        self.lumps = field((1024, 8192), 2.7, 0.40, 0.0032, 11)
        self.fluff = field((1024, 8192), 1.9, 0.62, 0.020, 23)
        self.weather = field((8, 8192), 3.0, 1.0, 0.0011, 5)
        self.sheet = field((4096, 4096), 2.45, 0.42, 0.0046, 31)
        self.region = field((1024, 1024), 3.4, 0.55, 0.0050, 47)
        self.veil = field((4096, 4096), 2.75, 0.13, 0.0028, 59)

    def bank(self, az, el):
        x, y = (180 - az) / 360 * 8192, (el + 4) / 360 * 8192
        body = fetch(self.lumps, x, y) * 0.62 + fetch(self.fluff, x, y) * 0.26
        total = np.zeros_like(body)
        for floor, tall, seed, share in DECKS:
            mask = fetch(self.weather, x + seed * 8192, np.full_like(x, seed * 8)) + share
            reach = tall * (0.35 + 0.65 * ramp(-0.4, 1.6, mask))
            q = (el - floor - 0.10 * body) / reach
            hull = np.where(q > 0, 0.55 - q * 1.55, 0.55 + q * 9.0) + np.clip(mask, -1.6, 0.9) * 0.62
            total = np.maximum(total, ramp(0.02, 0.62, hull + body * 0.60))
        return total

    def plane(self, way, height):
        up = np.maximum(way[..., 1], 0.012)
        b = EARTH * up
        reach = -b + np.sqrt(b * b + height * (2 * EARTH + height))
        return way[..., 0] * reach, way[..., 2] * reach, reach

    def streaks(self, x, z):
        u, v = x * 0.86 + z * 0.51, z * 0.86 - x * 0.51
        spots = fetch(self.region, u / 260_000 * 1024 + 300, v / 260_000 * 1024 + 90)
        lines = fetch(self.sheet, u / 135_000 * 4096, v / 135_000 * 4096)
        return ramp(0.55, 2.3, spots * 1.05 + lines * 0.62)

    def hair(self, x, z):
        u, v = x * 0.95 - z * 0.31, z * 0.95 + x * 0.31
        spots = fetch(self.region, u / 420_000 * 1024 + 700, v / 420_000 * 1024 + 500)
        return ramp(0.55, 3.1, spots * 0.9 + fetch(self.veil, u / 300_000 * 4096, v / 300_000 * 4096) * 0.75)


def paint(clouds, rises, width):
    around, lift = math.radians(SUN_AZIMUTH), math.radians(SUN_ELEVATION)
    sun = np.array([math.sin(around) * math.cos(lift), math.sin(lift), math.cos(around) * math.cos(lift)], np.float32)
    out = np.zeros((len(rises), width, 3), np.float32)
    az = (180 - 360 * ((np.arange(width) + 0.5) / width - 0.5)).astype(np.float32)
    side = (az - SUN_AZIMUTH + 180) % 360 - 180
    for start in range(0, len(rises), 32):
        rows = np.asarray(rises[start:start + 32], np.float32)
        shape = (len(rows), width)
        el = np.broadcast_to(np.degrees(rows)[:, None], shape)
        way = np.stack([np.sin(np.radians(az))[None] * np.cos(rows)[:, None], np.broadcast_to(np.sin(rows)[:, None], shape), np.cos(np.radians(az))[None] * np.cos(rows)[:, None]], -1)
        facing = np.clip((way * sun).sum(-1), -1, 1)
        gap = np.degrees(np.arccos(facing))[..., None]
        turn = np.broadcast_to(np.abs(side)[None], shape)
        near, far = ramp(0, 78, turn)[..., None], ramp(66, 158, turn)[..., None]
        height = np.maximum(el, 0)
        base = blend(SUNWARD, height) * (1 - near) + (blend(ASIDE, height) * (1 - far) + blend(OPPOSITE, height) * far) * near
        base = base + np.array([1.0, 0.62, 0.30], np.float32) * (np.exp(-gap / 11) * 0.55 + np.exp(-gap / 3.0) * 0.85)
        pink = np.array([1.0, 0.50, 0.38], np.float32) * (1 - far) + np.array([0.92, 0.46, 0.49], np.float32) * far
        gold = np.array([1.0, 0.64, 0.33], np.float32)
        open_ = ramp(2.0, 9.0, gap[..., 0])
        fire = 1 + 1.9 * np.exp(-gap / 13)
        shaded = base * 0.42 + np.array([0.150, 0.130, 0.205], np.float32)

        x, z, reach = clouds.plane(way, 10_000.0)
        thin = (clouds.hair(x, z) * ramp(2.5, 8, el) * (1 - ramp(24, 42, el)))[..., None]
        base = base * (1 - thin * 0.40) + (pink * 0.55 + gold * 0.45) * fire * thin * 0.42

        x, z, reach = clouds.plane(way, 4_800.0)
        body = clouds.streaks(x, z) * open_
        ahead = sum(clouds.streaks(x + sun[0] * step, z + sun[2] * step) for step in (350.0, 900.0, 1_900.0)) / 3
        light = np.exp(-ahead * 1.7)[..., None]
        haze = np.exp(-reach / 95_000)[..., None]
        color = shaded * 0.9 + (pink * 0.72 + gold * 0.28) * fire * (0.18 + 0.95 * light)
        solid = (body * 0.86 * ramp(1.5, 5, el) * (1 - ramp(24, 34, el)))[..., None]
        base = base * (1 - solid * haze) + color * solid * haze

        body = clouds.bank(np.broadcast_to(az[None], shape), el) * (0.12 + 0.88 * open_)
        dx, dy = -side[None], SUN_ELEVATION - el
        long = np.maximum(np.hypot(dx, dy), 1e-3)
        dx, dy = -dx / long, dy / long
        shadow = np.zeros(shape, np.float32)
        for step, weight in ((0.08, 0.30), (0.2, 0.50), (0.45, 0.65), (0.9, 0.55), (1.7, 0.35)):
            shadow += clouds.bank(az[None] - dx * step * -1, el + dy * step) * weight
        light = np.exp(-shadow * 0.95)[..., None]
        rim = (body * (1 - body) * 4)[..., None]
        color = shaded * (0.92 - 0.22 * body[..., None]) + (gold * 0.56 + pink * 0.44) * fire * (0.08 + 1.45 * light) + gold * rim * np.exp(-gap / 16) * 1.3
        haze = (1 - ramp(3.2, -0.4, el) * 0.52)[..., None]
        solid = body[..., None]
        base = base * (1 - solid * haze) + color * solid * haze
        out[start:start + len(rows)] = base
    return out


def encode(target, data):
    from prepare_studio_light import channel

    height, width, _ = data.shape
    peak = np.maximum(data.max(-1), 1e-9)
    power = np.ceil(np.log2(peak * 1.0001)).astype(int)
    scale = np.exp2(8.0 - power)[..., None]
    bytes_ = np.concatenate([np.clip(data * scale, 0, 255).astype(np.uint8), np.clip(power + 128, 0, 255).astype(np.uint8)[..., None]], -1)
    with open(target, "wb") as out:
        out.write(f"#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y {height} +X {width}\n".encode())
        for row in range(height):
            out.write(bytes([2, 2, width >> 8, width & 255]))
            for offset in range(4):
                out.writelines(channel(bytes_[row, :, offset].tobytes()))


def disc(rises, width):
    lon = np.radians(180 - 360 * ((np.arange(width) + 0.5) / width - 0.5))
    lift = math.radians(SUN_ELEVATION)
    cosine = np.sin(rises)[:, None] * math.sin(lift) + np.cos(rises)[:, None] * math.cos(lift) * np.cos(lon - math.radians(SUN_AZIMUTH))[None]
    return np.degrees(np.arccos(np.clip(cosine, -1, 1)))


def pack(data):
    squeezed = data / (1 + 0.16 * data.max(-1, keepdims=True))
    squeezed = np.clip(squeezed * 0.32, 0, 1) ** (1 / 2.2)
    noise = np.random.default_rng(7).random(squeezed.shape[:2] + (1,), dtype=np.float32) - 0.5
    return np.clip(squeezed * 255 + noise + 0.5, 0, 255).astype(np.uint8)


def main(folder, width):
    from PIL import Image

    folder = pathlib.Path(folder)
    wide, tall = width * 2, width // 8
    whole = width // 2
    fine = np.radians(HIGH - (np.arange(tall) + 0.5) / tall * (HIGH - LOW))
    limit = int(whole // 2 * 0.545)
    coarse = math.pi / 2 - (np.arange(limit) + 0.5) / (whole // 2) * math.pi
    clouds = Clouds()
    near, far = paint(clouds, fine, wide), paint(clouds, coarse, whole)
    part = wide // 4
    Image.fromarray(pack(np.concatenate([near[:, k * part:(k + 1) * part] for k in range(4)]))).save(folder / "coast_sky_near.jpg", quality=90, subsampling=0)
    Image.fromarray(pack(far[:whole // 4 + whole // 64])).save(folder / "coast_sky.jpg", quality=92, subsampling=0)
    height = whole // 2
    full = np.zeros((height, whole, 3), np.float32)
    full[:limit] = far
    level = height // 2
    edge = far[level - 6:level - 1].mean(0)[None]
    down = np.clip((np.arange(height - level) / (height - level)), 0, 1)[:, None, None]
    full[level:] = edge * 0.45 * (1 - down) ** 3 + np.array([0.30, 0.235, 0.185], np.float32) * (1 - (1 - down) ** 3)
    rises = math.pi / 2 - (np.arange(height) + 0.5) / height * math.pi
    gap = disc(rises, whole)
    core = (1 - ramp(0.50, 0.80, gap)) * 46 + np.exp(-gap / 0.5) * 7 + np.exp(-gap / 2.2) * 2.0
    full += (core * (np.arange(height) < level)[:, None])[..., None] * np.array([1.0, 0.66, 0.34], np.float32)
    small = full.reshape(512, height // 512, 1024, whole // 1024, 3).mean((1, 3)) if whole >= 1024 else full
    (folder / "coast_sky.skybox").mkdir(parents=True, exist_ok=True)
    encode(str(folder / "coast_sky.skybox" / "coast_sky.hdr"), np.minimum(small, 40))


if __name__ == "__main__":
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    main(sys.argv[1], int(sys.argv[2]) if len(sys.argv) > 2 else 4096)
