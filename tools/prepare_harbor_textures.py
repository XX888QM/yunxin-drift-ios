import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy import ndimage

FONTS = "/System/Library/Fonts/Supplemental/"
rng = np.random.default_rng(4120)


def spectrum(shape, low, high, slope=1.0, stretch=(1.0, 1.0)):
    fy = np.fft.fftfreq(shape[0])[:, None] * shape[0] * stretch[1]
    fx = np.fft.rfftfreq(shape[1])[None, :] * shape[1] * stretch[0]
    radius = np.sqrt(fx * fx + fy * fy)
    band = np.where((radius >= low) & (radius <= high), 1 / np.maximum(radius, 1) ** slope, 0)
    field = np.fft.irfft2(np.fft.rfft2(rng.standard_normal(shape)) * band, s=shape)
    return field / field.std()


def unit(field, spread=2.0):
    return np.clip(field / (2 * spread) + 0.5, 0, 1)


def smooth(low, high, value):
    t = np.clip((value - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def normals(height, strength, wrap=False):
    if wrap:
        dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) / 2
        dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) / 2
    else:
        dy, dx = np.gradient(height)
    dx, dy = dx * strength, dy * strength
    length = np.sqrt(dx * dx + dy * dy + 1)
    return -dx / length * 0.5 + 0.5, dy / length * 0.5 + 0.5


def save(folder, name, data, quality=88):
    data = np.clip(data, 0, 1)
    Image.fromarray((data * 255 + 0.5).astype(np.uint8)).save(os.path.join(folder, name), quality=quality, subsampling=0 if quality > 89 else 2, optimize=True)


def font(name, size):
    return ImageFont.truetype(FONTS + name, size)


ROW = 256
LIVERY = {
    "boxes": [
        ((138, 30, 24), (238, 232, 220), "word", "YXN"),
        ((20, 74, 138), (232, 238, 240), "wave", "TZV"),
        ((26, 98, 62), (236, 226, 190), "diamond", "ODN"),
        ((206, 88, 14), (28, 26, 26), "slash", "RVK"),
        ((204, 208, 204), (18, 78, 140), "cool", "NRD"),
        ((26, 34, 58), (236, 178, 40), "chevron", "KVR"),
        ((92, 34, 30), (214, 200, 180), "plain", "BRQ"),
        ((14, 118, 118), (240, 236, 220), "peaks", "MRO"),
    ],
    "freight": [
        ((214, 154, 14), (26, 26, 30), "sun", "SLV"),
        ((142, 148, 150), (168, 24, 26), "band", "GVN"),
        ((58, 146, 190), (246, 246, 240), "sail", "AQR"),
        ((86, 30, 74), (240, 206, 150), "petal", "PLM"),
        ((214, 214, 206), (20, 112, 62), "cool", "FRQ"),
        ((34, 36, 38), (150, 204, 40), "bolt", "VLT"),
        ((146, 66, 30), (240, 232, 214), "number", "TRQ"),
        ((190, 172, 132), (24, 44, 84), "rings", "DUN"),
    ],
}


def corrugation(width, start, end, period=27.4, depth=3.6):
    x = np.arange(width, dtype=np.float64)
    phase = ((x - start) / period) % 1.0
    wave = np.interp(phase, [0, 0.26, 0.5, 0.76, 1.0], [1, 1, 0, 0, 1])
    inside = (x >= start) & (x < end)
    return np.where(inside, wave, 1.0) * depth, inside


def emblem(draw, kind, box, ink, code):
    x, y, w, h = box
    bold = font("Arial Black.ttf", int(h * 0.92))

    def label(at):
        draw.text((x + h * at, y + h * 0.5), code, font=bold, fill=ink, anchor="lm")

    def poly(points, line=0):
        points = [(x + h * px, y + h * py) for px, py in points]
        if line:
            draw.line(points + points[:2], fill=ink, width=max(3, int(h * line)), joint="curve")
        else:
            draw.polygon(points, fill=ink)

    def ring(cx, cy, r, line=0):
        spot = [x + h * (cx - r), y + h * (cy - r), x + h * (cx + r), y + h * (cy + r)]
        if line:
            draw.ellipse(spot, outline=ink, width=max(3, int(h * line)))
        else:
            draw.ellipse(spot, fill=ink)

    if kind == "word":
        poly([(0, 1), (0.5, 0), (0.86, 0), (0.36, 1)])
        poly([(0.52, 1), (1.02, 0), (1.38, 0), (0.88, 1)])
        draw.text((x + h * 1.62, y + h * 0.5), "YUNXIN", font=font("Arial Black.ttf", int(h * 1.16)), fill=ink, anchor="lm")
    elif kind == "wave":
        ring(0.5, 0.5, 0.5, 0.09)
        for step in range(3):
            points = [(x + h * 0.14 + t / 24 * h * 0.72, y + h * (0.36 + step * 0.15) + np.sin(t / 24 * 4 * np.pi) * h * 0.045) for t in range(25)]
            draw.line(points, fill=ink, width=max(3, int(h * 0.06)))
        label(1.3)
    elif kind == "diamond":
        poly([(0.5, 0), (1, 0.5), (0.5, 1), (0, 0.5)], 0.1)
        poly([(0.5, 0.28), (0.72, 0.5), (0.5, 0.72), (0.28, 0.5)])
        label(1.3)
    elif kind == "slash":
        for step in range(5):
            s = step * 0.62
            poly([(s, 1), (s + 0.5, 0), (s + 0.82, 0), (s + 0.32, 1)])
        label(3.75)
    elif kind == "chevron":
        for step in range(3):
            s = step * 0.5
            poly([(s, 0), (s + 0.3, 0), (s + 0.72, 0.5), (s + 0.3, 1), (s, 1), (s + 0.42, 0.5)])
        label(2.1)
    elif kind == "peaks":
        poly([(0, 1), (0.6, 0), (1.2, 1)])
        poly([(0.95, 1), (1.5, 0.08), (2.1, 1)], 0.09)
        label(2.4)
    elif kind == "sun":
        draw.pieslice([x, y + h * 0.12, x + h * 1.3, y + h * 1.42], 180, 360, fill=ink)
        poly([(-0.1, 0.86), (1.4, 0.86), (1.4, 0.98), (-0.1, 0.98)])
        label(1.7)
    elif kind == "band":
        poly([(0, 0.02), (1.1, 0.02), (1.1, 0.3), (0, 0.3)])
        poly([(0, 0.38), (0.8, 0.38), (0.8, 0.64), (0, 0.64)])
        poly([(0, 0.72), (0.5, 0.72), (0.5, 0.98), (0, 0.98)])
        label(1.4)
    elif kind == "sail":
        poly([(0.62, 0), (0.62, 0.74), (0, 0.74)])
        poly([(0.72, 0.2), (0.72, 0.74), (1.2, 0.74)])
        poly([(-0.05, 0.82), (1.3, 0.82), (1.05, 1), (0.2, 1)])
        label(1.55)
    elif kind == "petal":
        for turn in range(5):
            a = turn / 5 * 2 * np.pi - np.pi / 2
            ring(0.5 + np.cos(a) * 0.3, 0.52 + np.sin(a) * 0.3, 0.2)
        label(1.35)
    elif kind == "bolt":
        poly([(0.62, 0), (0.08, 0.6), (0.44, 0.6), (0.28, 1), (0.9, 0.4), (0.54, 0.4), (0.78, 0)])
        label(1.2)
    elif kind == "number":
        draw.text((x, y + h * 0.5), "8842", font=font("Arial Black.ttf", int(h * 1.25)), fill=ink, anchor="lm")
    elif kind == "rings":
        ring(0.42, 0.5, 0.42, 0.11)
        ring(0.98, 0.5, 0.42, 0.11)
        label(1.75)


def small_print(draw, index, code, right, top, ink, wide):
    number = "%06d" % ((218407 + index * 71933) % 1_000_000 + (17 if wide else 5))
    face = font("Arial Bold.ttf", 27)
    draw.text((right, top), "%sU %s  %d" % (code, number, index % 10), font=face, fill=ink, anchor="rt")
    draw.text((right, top + 30), "45G1" if wide else "22G1", font=face, fill=ink, anchor="rt")


def lines(draw, x, y, ink):
    face = font("Arial Bold.ttf", 12)
    for step, text in enumerate(("MAX GR.  30,480 KG", "TARE       3,870 KG", "NET        26,610 KG", "CU. CAP.   76.4 CU.M")):
        draw.text((x, y + step * 15), text, font=face, fill=ink)


def containers(folder, sheet="boxes"):
    livery = LIVERY[sheet]
    size = 2048
    colour = np.zeros((size, size, 3))
    height = np.zeros((size, size))
    dent = spectrum((size, size), 6, 40, 1.4) * 1.5
    fine = unit(spectrum((size, size), 60, 700, 0.6))
    blotch = unit(spectrum((size, size), 3, 40, 1.3))
    drip = unit(spectrum((size, size), 30, 900, 0.7, stretch=(1.0, 9.0)))
    scratch = unit(spectrum((size, size), 60, 1000, 0.5, stretch=(9.0, 1.0)))
    paint = Image.new("L", (size, size), 0)
    marks = Image.new("RGB", (size, size))
    for index, (base, ink, kind, code) in enumerate(livery):
        serial = index + (8 if sheet == "freight" else 0)
        top = index * ROW
        block = np.ones((ROW, size, 3)) * (np.array(base) / 255.0) ** 2.2
        relief = np.full((ROW, size), 0.0)
        shadow = np.ones((ROW, size))
        y = np.arange(ROW)[:, None]
        cool = kind == "cool"
        for left, right in ((0, 1200), (1440, 2048)):
            wave, inside = corrugation(size, left + 18, right - 18, 11.5 if cool else 27.4, 1.1 if cool else 4.2)
            rows = (y >= 15) & (y < 236)
            relief = np.where(rows & inside[None, :], wave[None, :] - (1.1 if cool else 4.2), relief)
            recess = 1 - (1 - wave / (1.1 if cool else 4.2)) * (0.10 if cool else 0.34)
            shadow = np.where(rows & inside[None, :], recess[None, :], shadow)
            fall = np.clip((y - 15) / 16.0, 0, 1)
            shadow = np.where(rows & inside[None, :], shadow * (0.62 + 0.38 * fall), shadow)
        door = slice(1200, 1440)
        x = np.arange(240)[None, :]
        panel = np.zeros((ROW, 240))
        tone = np.ones((ROW, 240))
        if cool:
            tone *= 0.92
            unit_box = (x > 26) & (x < 214) & (y > 28) & (y < 230)
            panel = np.where(unit_box, -3.0, panel)
            grille = (x > 40) & (x < 200) & (y > 128) & (y < 214)
            tone = np.where(grille, np.where((y // 5) % 2 == 0, 0.16, 0.5), tone)
            for cx in (82, 158):
                r = np.hypot(x - cx, y - 78)
                tone = np.where(r < 36, 0.12 + 0.24 * ((np.degrees(np.arctan2(y - 78, x - cx)) // 24) % 2), tone)
                tone = np.where((r > 36) & (r < 40), 0.5, tone)
        else:
            for a, b in ((14, 118), (122, 226)):
                leaf = (x > a) & (x < b) & (y > 16) & (y < 236)
                ribs = np.interp(((y - 16) / 44.0) % 1, [0, 0.12, 0.2, 0.8, 0.88, 1], [0, 0, -3, -3, 0, 0])
                panel = np.where(leaf, ribs, panel)
                tone = np.where(leaf, np.interp(((y - 16) / 44.0) % 1, [0, 0.12, 0.2, 0.5, 0.88, 1], [1, 1, 0.62, 0.9, 1, 1]), tone)
            tone = np.where((x > 117) & (x < 123) & (y > 16) & (y < 236), 0.18, tone)
            for bar in (38, 88, 152, 202):
                rod = np.abs(x - bar)
                panel = np.where((rod < 5) & (y > 8) & (y < 246), 4 + np.sqrt(np.maximum(0, 25 - rod * rod)), panel)
                tone = np.where((rod >= 5) & (rod < 9) & (y > 8) & (y < 246), tone * 0.55, tone)
            for bar in (38, 88, 152, 202):
                grip = (np.abs(x - bar - 14) < 16) & (np.abs(y - 158 - (6 if bar in (88, 202) else 0)) < 4)
                panel = np.where(grip, 9, panel)
                tone = np.where(grip, 0.75, tone)
        relief[:, door] = panel
        shadow[:, door] = tone
        for left, right in ((0, 1200), (1200, 1440), (1440, 2048)):
            for cx in (left, right - 20):
                for cy in (0, ROW - 18):
                    relief[cy:cy + 18, cx:cx + 20] = 5
                    shadow[cy:cy + 18, cx:cx + 20] = 0.8
                    shadow[cy + 5:cy + 13, cx + 6:cx + 14] = 0.08
            shadow[:, left:left + 2] = 0.25
            shadow[:, right - 2:right] = 0.25
            shadow[13:15, left:right] *= 0.5
            shadow[236:238, left:right] *= 0.6
        for pocket in (470, 640):
            shadow[240:252, pocket:pocket + 60] = 0.06
        colour[top:top + ROW] = block * shadow[..., None]
        height[top:top + ROW] = relief
        pen, tint = ImageDraw.Draw(paint), ImageDraw.Draw(marks)
        tint.rectangle([0, top, size, top + ROW - 1], fill=ink)
        if kind == "word":
            emblem(pen, kind, (300, top + 74, 700, 108), 255, code)
            emblem(pen, "slash", (1490, top + 82, 300, 78), 245, code)
        elif kind != "plain":
            emblem(pen, kind if not cool else ("wave" if sheet == "boxes" else "petal"), (110, top + (56 if not cool else 48), 700, 118), 255, code)
            emblem(pen, kind if not cool else ("wave" if sheet == "boxes" else "petal"), (1486, top + 72, 300, 88), 250, code)
        if cool:
            pen.rectangle([20, top + 196, 1180, top + 214], fill=230)
            pen.rectangle([1460, top + 196, 2028, top + 214], fill=230)
        small_print(pen, serial, code, 1172, top + 24, 235, True)
        small_print(pen, serial, code, 2022, top + 24, 235, False)
        if not cool:
            pen.text((1424, top + 26), code + "U", font=font("Arial Bold.ttf", 21), fill=230, anchor="rt")
            pen.text((1424, top + 49), "%06d" % ((218407 + serial * 71933) % 1_000_000), font=font("Arial Bold.ttf", 19), fill=230, anchor="rt")
            lines(pen, 1310, top + 176, 220)
    ink = np.asarray(marks, np.float64) / 255.0
    cover = np.asarray(paint.filter(ImageFilter.GaussianBlur(0.6)), np.float64) / 255.0
    wear = smooth(0.12, 0.30, fine * 0.40 + blotch * 0.60)
    cover = cover * wear * 0.96
    shade = np.ones((size, size))
    for index in range(8):
        for left, right in ((18, 1182), (1458, 2030)):
            shade[index * ROW + 15:index * ROW + 236, left:right] = 1
    luma = colour / np.maximum(((np.array([livery[i // ROW][0] for i in range(size)]) / 255.0) ** 2.2)[:, None, :], 1e-4)
    colour = colour * (1 - cover[..., None]) + (ink ** 2.2) * np.clip(luma, 0, 1) * cover[..., None]
    y = (np.arange(size) % ROW)[:, None] / ROW
    fade = 0.88 + 0.22 * blotch
    colour = colour * fade[..., None]
    chalk = smooth(0.60, 0.98, blotch * 0.6 + drip * 0.4) * 0.07
    colour = colour * (1 - chalk[..., None]) + np.array([0.30, 0.29, 0.27]) * chalk[..., None] * luma
    grime = smooth(0.50, 0.86, drip) * (0.35 + 0.65 * (1 - np.abs(y * 2 - 0.9))) * 0.30 + smooth(0.76, 1.0, y) * 0.34 * (0.4 + blotch)
    colour = colour * (1 - np.clip(grime, 0, 0.8)[..., None] * np.array([0.72, 0.78, 0.84]))
    edge = np.maximum(smooth(0.90, 0.975, y), smooth(0.075, 0.0, y))
    column = np.zeros(size)
    for post in (0, 1200, 1440, 2048):
        column = np.maximum(column, smooth(30, 0, np.abs(np.arange(size) - post)))
    edge = np.maximum(edge, column[None, :])
    seed = fine * 0.5 + blotch * 0.5
    rust = smooth(0.52, 0.72, seed * (0.55 + 0.6 * edge))
    patch = smooth(0.86, 0.90, fine * 0.62 + blotch * 0.38 + dent * 0.012) * 0.8
    rust = np.clip(rust * edge + patch, 0, 1)
    trail = ndimage.gaussian_filter1d(rust, 10, axis=0)
    run = np.zeros_like(rust)
    carry = np.zeros(size)
    for row in range(size):
        if row % ROW == 0:
            carry[:] = 0
        carry = np.maximum(carry * 0.972, rust[row])
        run[row] = carry
    streak = np.clip(run - rust, 0, 1) * smooth(0.46, 0.78, drip) * 0.55
    colour = colour * (1 - streak[..., None] * 0.7) + np.array([0.115, 0.040, 0.012]) * streak[..., None] * 0.7
    tone = np.array([0.150, 0.052, 0.016]) * (0.45 + 1.1 * fine[..., None]) * (0.45 + 0.55 * np.clip(luma, 0, 1))
    colour = colour * (1 - rust[..., None]) + tone * rust[..., None]
    scuff = smooth(0.985, 1.0, scratch) * 0.12
    colour = colour * (1 - scuff[..., None]) + np.array([0.36, 0.35, 0.33]) * scuff[..., None]
    data = np.where(colour <= 0.0031308, colour * 12.92, 1.055 * np.maximum(colour, 1e-6) ** (1 / 2.4) - 0.055)
    save(folder, "harbor_%s_diff.jpg" % sheet, data, 87)
    if sheet != "boxes":
        return
    total = height + dent * 0.9 * (1 - edge) - rust * 0.5
    nx, ny = normals(ndimage.gaussian_filter(total, 0.6), 0.62)
    rough = np.clip(0.56 + 0.10 * blotch + rust * 0.25 + grime * 0.15, 0, 1)
    save(folder, "harbor_boxes_norm.jpg", np.stack([nx, ny, rough], -1), 86)


def freight(folder):
    containers(folder, "freight")


def grime(folder):
    size = 1024
    shape = (size, size)
    fine = unit(spectrum(shape, 40, 500, 0.7))
    blotch = unit(spectrum(shape, 2, 24, 1.2))
    rust = smooth(0.56, 0.72, fine * 0.5 + blotch * 0.5)
    drip = unit(spectrum(shape, 16, 500, 0.8, stretch=(1.0, 10.0)))
    save(folder, "harbor_grime.jpg", np.stack([rust, drip, blotch * 0.6 + fine * 0.4], -1), 86)


def waves(folder):
    size = 1024
    total = spectrum((size, size), 5, 26, 1.7, stretch=(1.0, 1.7)) * 1.0 + spectrum((size, size), 26, 110, 1.4) * 0.30 + spectrum((size, size), 110, 330, 1.0) * 0.055
    nx, ny = normals(total * 6.0, 0.62, wrap=True)
    save(folder, "harbor_waves_norm.jpg", np.stack([nx, ny, unit(total)], -1), 88)


def skyline(folder):
    width, tall = 2048, 512
    colour = np.zeros((tall, width, 3))
    alpha = np.zeros((tall, width))
    near = np.array([0.018, 0.030, 0.044])
    for layer, (count, low, high, haze, lit) in enumerate(((70, 60, 250, 0.42, 0.30), (62, 40, 340, 0.20, 0.42), (90, 22, 150, 0.0, 0.5))):
        body = near * (1 + haze * 5) + np.array([0.02, 0.018, 0.022]) * haze
        for _ in range(count):
            w = int(rng.integers(16, 64))
            x = int(rng.integers(0, width))
            centre = np.exp(-((x - 760) / 420.0) ** 2) + 0.7 * np.exp(-((x - 1560) / 260.0) ** 2)
            h = int(low + (high - low) * rng.random() ** 1.6 * (0.30 + 0.75 * centre))
            columns = np.arange(x, x + w) % width
            top = tall - h
            alpha[top:, columns] = 1
            colour[top:, columns] = body * (0.85 + 0.3 * rng.random())
            if h > 70 and rng.random() < 0.55:
                step = int(h * (0.05 + 0.12 * rng.random()))
                inner = columns[w // 5:w - w // 5]
                alpha[top - step:top, inner] = 1
                colour[top - step:top, inner] = body * 0.95
                if rng.random() < 0.5:
                    colour[top - 2:top, columns] = np.array([1.0, 0.7, 0.4]) * 0.5
            if rng.random() < 0.3:
                mast = columns[w // 2]
                alpha[max(0, top - int(h * 0.2)):top, mast:mast + 2] = 1
                colour[max(0, top - int(h * 0.2)):top, mast:mast + 2] = body
                colour[max(0, top - int(h * 0.2)):max(0, top - int(h * 0.2)) + 3, mast:mast + 2] = [1.6, 0.12, 0.05]
            tone = np.array([[1.0, 0.62, 0.28], [1.0, 0.80, 0.52], [0.62, 0.86, 1.0]][int(rng.choice(3, p=[0.5, 0.32, 0.18]))])
            share = lit * (0.4 + 0.9 * rng.random())
            bands = rng.random() < 0.25
            for wy in range(top + 4, tall - 4, 5):
                if bands and rng.random() < 0.5:
                    colour[wy:wy + 2, columns[2:-2]] = tone * 0.7
                    continue
                for wx in range(2, w - 3, 4):
                    if rng.random() < share:
                        colour[wy:wy + 2, columns[wx:wx + 2]] = tone * (0.35 + 0.9 * rng.random())
            if rng.random() < 0.16 and h > 120:
                sign = np.array([[0.1, 0.9, 1.0], [1.0, 0.25, 0.1], [1.0, 0.45, 0.05]][int(rng.integers(0, 3))])
                colour[top + 3:top + 9, columns[4:-4]] = sign
    for x in range(0, width, 9):
        y = tall - int(rng.integers(2, 14))
        colour[y:y + 3, x:x + 3] = np.array([1.0, 0.56, 0.2]) * (0.7 + 0.8 * rng.random())
        alpha[y:y + 3, x:x + 3] = 1
    alpha[-6:] = 1
    glow = np.stack([ndimage.gaussian_filter(colour[..., c], (5, 5), mode=("nearest", "wrap")) for c in range(3)], -1)
    colour = colour + glow * 0.35
    data = np.where(colour <= 0.0031308, colour * 12.92, 1.055 * np.maximum(colour, 1e-6) ** (1 / 2.4) - 0.055)
    out = np.concatenate([np.clip(data, 0, 1), alpha[..., None]], -1)
    Image.fromarray((out * 255 + 0.5).astype(np.uint8)).save(os.path.join(folder, "harbor_skyline.png"), optimize=True)


def glimmer(folder):
    picture = np.asarray(Image.open(os.path.join(folder, "harbor_skyline.png")), np.float64) / 255.0
    linear = np.where(picture[..., :3] <= 0.04045, picture[..., :3] / 12.92, ((picture[..., :3] + 0.055) / 1.055) ** 2.4)
    light = np.clip(linear - 0.16, 0, 1) * picture[..., 3:4]
    tall, width = light.shape[:2]
    rows, metres = 256, 180.0
    levels = (np.arange(tall)[::-1] + 0.5) / tall * 150.0
    out = np.zeros((rows, width, 3))
    wide = ndimage.gaussian_filter1d(light, 1.6, axis=1, mode="wrap")
    for row in range(rows):
        height = (rows - 1 - row + 0.5) / rows * metres
        gap = height - levels
        weight = np.exp(-np.abs(gap) / np.where(gap > 0, 46.0, 26.0))
        out[row] = np.einsum("y,yxc->xc", weight, wide) / 26.0
    shore = np.zeros((width, 3))
    for x in range(0, width, 9):
        shore[x:x + 3] = np.array([1.0, 0.52, 0.18]) * (0.25 + 0.75 * rng.random() ** 2)
    shore = ndimage.gaussian_filter1d(shore, 1.1, axis=0, mode="wrap")
    level = (rows - 1 - np.arange(rows)) / rows * metres
    out += shore[None] * np.exp(-level / 17.0)[:, None, None] * 0.55
    out *= np.clip(1.25 - level / metres * 1.25, 0, 1)[:, None, None]
    tone = np.clip(out, 0, 1)
    save(folder, "harbor_glimmer.jpg", np.where(tone <= 0.0031308, tone * 12.92, 1.055 * np.maximum(tone, 1e-6) ** (1 / 2.4) - 0.055), 88)


if __name__ == "__main__":
    target = sys.argv[1]
    wanted = sys.argv[2:] or ["containers", "freight", "grime", "waves", "skyline", "glimmer"]
    for name in wanted:
        globals()[name](target)
