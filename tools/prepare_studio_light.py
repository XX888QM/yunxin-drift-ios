import math
import os
import pathlib
import sys
import tempfile

WIDTH = 1024
HEIGHT = WIDTH // 2


def edge(low, high, value):
    t = min(1, max(0, (value - low) / (high - low)))
    return t * t * (3 - 2 * t)


def band(value, start, end, soft):
    return edge(start - soft, start + soft, value) * (1 - edge(end - soft, end + soft, value))


def light(x, y, z):

    lift = math.degrees(math.asin(max(-1, min(1, y))))
    turn = math.degrees(math.atan2(x, z))
    behind = abs(turn) > 90
    base = 0.035 + 0.05 * max(0, -y) + 0.10 * max(0, y)
    color = [base * 0.92, base, base * 1.12]

    def add(amount, r=1.0, g=1.0, b=1.0):
        for slot, tint in enumerate((r, g, b)):
            color[slot] += amount * tint

    if lift > 0:
        wall = band(abs(turn), 112, 200, 14)
        add(wall * 1.9 * edge(3, 30, lift) * (1 - edge(33, 36, lift)), 0.94, 0.99, 1.08)
        front = 1 - edge(58, 66, abs(turn))
        ribs = 0.35 if min(abs(turn - rib) for rib in (-32, 0, 32)) < 0.7 else 1
        add(front * ribs * band(lift, 5, 30, 0.8) * (0.9 + 3.0 * edge(5, 30, lift)), 1.0, 0.99, 0.97)
        for height, span, power in ((9.0, 44, 26), (19.0, 60, 34), (38.0, 72, 44)):
            add((1 - edge(span, span + 1.5, abs(turn))) * band(lift, height, height + 1.1, 0.25) * power, 0.97, 1.0, 1.05)
        for height, span, power in ((11.0, 116, 9), (24.0, 104, 16)):
            add(edge(span, span + 1.5, abs(turn)) * band(lift, height, height + 1.0, 0.25) * power, 0.95, 1.0, 1.08)
        add(edge(64, 72, lift) * 2.3)
        add(band(abs(turn), 80, 98, 2) * band(lift, 3, 48, 2) * 2.6, 0.95, 1.0, 1.08)
        add(band(turn, 137, 139.5, 0.5) * band(lift, 1, 40, 1) * 6.0, 1.0, 0.36, 0.10)
        add(band(turn, -141, -138, 0.5) * band(lift, 1, 40, 1) * 6.0, 0.86, 0.96, 1.1)
    elif not behind:
        add(band(lift, -24, -6, 5) * 0.42, 0.9, 1.0, 1.15)
    return tuple(color)


def rgbe(rgb):
    exponent = math.frexp(max(rgb))[1]
    return bytes([int(c * (2 ** (8 - exponent))) for c in rgb] + [128 + exponent])


def channel(values):
    i = 0
    while i < len(values):
        n = 1
        while n < 127 and i + n < len(values) and values[i + n] == values[i]:
            n += 1
        if n >= 4:
            yield bytes([128 + n, values[i]])
        else:
            while n < 128 and i + n < len(values):
                if values[i+n:i+n+4] == bytes([values[i+n]]) * 4:
                    break
                n += 1
            yield bytes([n]) + values[i:i + n]
        i += n


def _render(path):
    with path.open("xb") as out:
        out.write(f"#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y {HEIGHT} +X {WIDTH}\n".encode())
        for row in range(HEIGHT):
            phi = math.pi * (row + 0.5) / HEIGHT
            y, radial = math.cos(phi), math.sin(phi)
            scanline = bytearray()
            for col in range(WIDTH):
                theta = math.tau * (col + 0.5) / WIDTH
                scanline.extend(rgbe(light(math.sin(theta) * radial, y, math.cos(theta) * radial)))
            out.write(bytes([2, 2, WIDTH >> 8, WIDTH & 255]))
            for offset in range(4):
                out.writelines(channel(scanline[offset::4]))


def write(path):
    if path.suffix.lower() != ".hdr" or path.exists():
        raise ValueError("Use a new .hdr output path")
    with tempfile.TemporaryDirectory(prefix=".studio-", dir=path.parent) as folder:
        temporary = pathlib.Path(folder) / "studio.hdr"
        _render(temporary)
        os.link(temporary, path)


if __name__ == "__main__":
    write(pathlib.Path(sys.argv[1]))
