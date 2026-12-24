import os
import sys

import numpy as np
from PIL import Image, ImageFilter

rng = np.random.default_rng(8)
PALETTE = [(1.00, 1.00, 1.00), (0.80, 0.74, 0.62), (0.62, 0.70, 0.74), (0.86, 0.56, 0.42), (0.55, 0.66, 0.56), (0.74, 0.60, 0.70), (0.50, 0.52, 0.56), (0.95, 0.83, 0.55),
           (0.46, 0.60, 0.72), (0.90, 0.66, 0.58), (0.68, 0.72, 0.60), (0.36, 0.37, 0.40), (0.78, 0.80, 0.84), (0.70, 0.52, 0.38), (0.44, 0.50, 0.46), (0.88, 0.88, 0.80)]


def pack(folder, out, name, quality=86, size=None, crop=None):
    image = Image.open(os.path.join(folder, name + ".png")).convert("RGB")
    if crop:
        image = image.crop(crop)
    if size:
        image = image.resize(size, Image.LANCZOS)
    target = os.path.join(out, "city_%s.jpg" % name)
    image.save(target, quality=quality, subsampling=0 if name in ("signs", "signs2", "screens") or "mask" in name else 2, optimize=True)
    print(target, os.path.getsize(target) // 1024, "KB")


def mirror(folder, out):
    px = 20
    walls, mask = Image.open(folder + "/walls.png").convert("RGB"), Image.open(folder + "/walls_mask.png").convert("RGB")
    shops, shop_mask = Image.open(folder + "/shops.png").convert("RGB"), Image.open(folder + "/shops_mask.png").convert("RGB")
    rooms, halls, signs = Image.open(folder + "/rooms.png").convert("RGB"), Image.open(folder + "/halls.png").convert("RGB"), Image.open(folder + "/signs.png").convert("RGB")
    wide, tall = 64 * px, 35 * px
    rise = np.linspace(1, 0, tall)[:, None, None]
    sky = np.array([26, 22, 46]) * (1 - rise * 0.2) + np.array([60, 26, 40]) * rise
    canvas = Image.fromarray(np.broadcast_to(sky, (tall, wide, 3)).astype(np.uint8).copy())

    def paste(sheet, glass, tile, room, x, y, size, dim, tint):
        s = tile[2] - tile[0]
        wall = np.asarray(sheet.crop(tile).resize((size, size)), np.float32) * np.array(tint) * dim
        hole = np.asarray(glass.crop(tile).resize((size, size)), np.float32)[..., :1] / 255
        inside = np.asarray(room.resize((size, size)), np.float32) * (1.0 if rng.random() < 0.55 else 0.12)
        canvas.paste(Image.fromarray(np.clip(wall * (1 - hole) + inside * hole, 0, 255).astype(np.uint8)), (x, y))

    x = 0
    while x < wide:
        bays, floors, style, tint = int(rng.integers(3, 6)), int(rng.integers(3, 9)), int(rng.integers(0, 7)), PALETTE[int(rng.integers(0, 16))]
        for column in range(bays):
            for floor in range(floors):
                k = int(rng.integers(0, 6))
                r = int(rng.integers(0, 16))
                paste(walls, mask, (k * 256, style * 256, k * 256 + 256, style * 256 + 256), rooms.crop((r % 8 * 256, r // 8 * 256, r % 8 * 256 + 256, r // 8 * 256 + 256)),
                      x + column * 64, tall - 92 - (floor + 1) * 64, 64, 0.30 / (1 + floor * 0.4), tint)
        for shop in range(bays * 64 // 92 + 1):
            k, r = int(rng.integers(0, 13)), int(rng.integers(0, 16))
            box = (r % 4 * 512, r // 4 * 512, r % 4 * 512 + 512, 512 + r // 4 * 512)
            paste(shops, shop_mask, (k % 4 * 512, k // 4 * 512, k % 4 * 512 + 512, k // 4 * 512 + 512), halls.crop(box), x + shop * 92, tall - 92, 92, 0.4, (1, 1, 1))
            f = int(rng.integers(0, 16))
            canvas.paste(signs.crop((f % 4 * 512, 1024 + f // 4 * 128, f % 4 * 512 + 512, 1152 + f // 4 * 128)).resize((88, 22)), (x + shop * 92 + 2, tall - 92))
        for _ in range(bays):
            b = int(rng.integers(0, 32))
            high = int(rng.integers(80, 130))
            canvas.paste(signs.crop((b % 16 * 128, b // 16 * 512, b % 16 * 128 + 128, b // 16 * 512 + 512)).resize((high // 4, high)), (x + int(rng.integers(0, bays * 64)), tall - 110 - high - int(rng.integers(0, 160))))
        x += bays * 64
    data = np.asarray(canvas, np.float32)
    turned = np.concatenate([data[:, -80:], data, data[:, :80]], 1)
    soft = Image.fromarray(turned.astype(np.uint8)).filter(ImageFilter.GaussianBlur(4.5)).crop((80, 0, 80 + wide, tall)).resize((512, 256), Image.LANCZOS)
    soft.save(out + "/city_mirror.jpg", quality=88)


def lights(out):
    size = 128
    warm, cool, amber = np.array([1.0, 0.72, 0.42]), np.array([0.70, 0.86, 1.0]), np.array([1.0, 0.52, 0.22])
    pick = rng.random((size, size, 1))
    tone = np.where(pick < 0.55, warm, np.where(pick < 0.86, cool, amber))
    level = rng.random((size, size, 1)) ** 1.6 * 0.85 + 0.15
    on = rng.random((size, size))
    for _ in range(26):
        row, start, long = int(rng.integers(0, size)), int(rng.integers(0, size)), int(rng.integers(4, 18))
        for i in range(long):
            on[row, (start + i) % size] = 1
            tone[row, (start + i) % size] = cool
    sheet = np.concatenate([np.clip(tone * level, 0, 1) ** (1 / 2.2), on[..., None]], 2)
    Image.fromarray((sheet * 255).astype(np.uint8), "RGBA").save(out + "/city_lights.png", optimize=True)


def palette(out):
    sheet = np.repeat(np.repeat(np.array(PALETTE)[None], 8, 0), 8, 1)
    Image.fromarray((np.clip(sheet, 0, 1) ** (1 / 2.2) * 255).astype(np.uint8)).save(out + "/city_palette.png")


def dome(folder, out):
    raw = open(folder + "/sky.hdr", "rb").read()
    begin = raw.index(b"\n\n") + 2
    end = raw.index(b"\n", begin)
    height, width = (int(v) for v in raw[begin:end].split()[1::2])
    data, at = np.frombuffer(raw, np.uint8), end + 1
    rows = np.zeros((height, 4, width), np.uint8)
    for y in range(height):
        at += 4
        for channel in range(4):
            x = 0
            while x < width:
                n = int(data[at])
                if n > 128:
                    rows[y, channel, x:x + n - 128] = data[at + 1]
                    at, x = at + 2, x + n - 128
                else:
                    rows[y, channel, x:x + n] = data[at + 1:at + 1 + n]
                    at, x = at + 1 + n, x + n
    light = rows[:, :3].astype(np.float32) * np.ldexp(1.0, rows[:, 3:].astype(int) - 136).astype(np.float32)
    light = light.transpose(0, 2, 1)
    half = light[:height // 2 + height // 64]
    shown = np.clip(half * 1.25, 0, 1) ** (1 / 2.2) * 255 + rng.random(half.shape) - 0.5
    Image.fromarray(np.clip(shown, 0, 255).astype(np.uint8)).save(out + "/city_dome.jpg", quality=88, subsampling=0)
    print("dome", half.shape, os.path.getsize(out + "/city_dome.jpg") // 1024, "KB")


def main():
    folder, out = sys.argv[1], sys.argv[2]
    for name in ("walls", "shops"):
        pack(folder, out, name, 90)
        pack(folder, out, name + "_mask", 76)
    pack(folder, out, "rooms", 86)
    pack(folder, out, "halls", 86)
    pack(folder, out, "signs", 88)
    pack(folder, out, "signs2", 88)
    people = Image.open(folder + "/people.png").convert("RGBA")
    people.save(out + "/city_people.png", optimize=True)
    pack(folder, out, "screens", 90)
    pack(folder, out, "street", 86)
    mirror(folder, out)
    lights(out)
    palette(out)
    if os.path.exists(folder + "/sky.hdr"):
        dome(folder, out)


main()
