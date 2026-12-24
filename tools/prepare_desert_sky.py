import math
import os
import sys

import bpy
import numpy as np
import OpenImageIO as oiio

SUN = np.array([-0.75, 0.42, 0.50])
SUN /= np.linalg.norm(SUN)


def smooth(low, high, value):
    t = np.clip((value - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def scramble(x, y, seed):
    with np.errstate(over="ignore"):
        h = x.astype(np.uint32) * np.uint32(374761393) + y.astype(np.uint32) * np.uint32(668265263) + np.uint32(seed * 1274126177 & 0xFFFFFFFF)
        h = (h ^ (h >> np.uint32(13))) * np.uint32(1274126177)
        h = (h ^ (h >> np.uint32(16))) * np.uint32(2246822519)
        return ((h ^ (h >> np.uint32(13))) & np.uint32(0xFFFF)).astype(np.float32) / 65535


def noise(x, y, seed):
    ix, iy = np.floor(x).astype(np.int64), np.floor(y).astype(np.int64)
    fx, fy = (x - ix).astype(np.float32), (y - iy).astype(np.float32)
    tx, ty = fx * fx * fx * (fx * (fx * 6 - 15) + 10), fy * fy * fy * (fy * (fy * 6 - 15) + 10)
    total = 0
    for a in (0, 1):
        for b in (0, 1):
            turn = scramble(ix + a, iy + b, seed) * 2 * np.float32(math.pi)
            total = total + (np.cos(turn) * (fx - a) + np.sin(turn) * (fy - b)) * (tx if a else 1 - tx) * (ty if b else 1 - ty)
    return total * 1.5


def fbm(x, y, seed, octaves, rough=0.5):
    total, weight, size = 0, 1.0, 0
    for octave in range(octaves):
        total = total + noise(x, y, seed + octave) * weight
        size += weight
        weight *= rough
        x, y = x * 1.72 + y * 1.08 + 7.3, y * 1.72 - x * 1.08 + 2.9
    return total / size


def air(width):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    world = bpy.data.worlds.new("sky")
    scene.world = world
    world.use_nodes = True
    tree = world.node_tree
    sky = tree.nodes.new("ShaderNodeTexSky")
    sky.sky_type = "MULTIPLE_SCATTERING"
    sky.sun_disc = False
    sky.sun_elevation = math.asin(SUN[1])
    sky.sun_rotation = 0
    sky.altitude = 1300
    sky.air_density = 1.05
    sky.aerosol_density = 1.5
    sky.ozone_density = 1.5
    background = next(n for n in tree.nodes if n.type == "BACKGROUND")
    tree.links.new(sky.outputs[0], background.inputs[0])
    eye = bpy.data.cameras.new("eye")
    eye.type = "PANO"
    eye.panorama_type = "EQUIRECTANGULAR"
    body = bpy.data.objects.new("eye", eye)
    body.rotation_euler = (math.pi / 2, 0, 0)
    scene.collection.objects.link(body)
    scene.camera = body
    scene.cycles.samples = 4
    scene.render.resolution_x, scene.render.resolution_y = width, width // 2
    scene.view_settings.view_transform = "Raw"
    scene.render.image_settings.file_format = "OPEN_EXR"
    path = os.path.join(bpy.app.tempdir, "air.exr")
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    return oiio.ImageBuf(path).get_pixels(oiio.FLOAT)[..., :3]


def resized(field, width, tall, kernel="cubic"):
    picture = oiio.ImageBuf(oiio.ImageSpec(field.shape[1], field.shape[0], 3, oiio.FLOAT))
    picture.set_pixels(oiio.ROI(), np.ascontiguousarray(field, np.float32))
    return oiio.ImageBufAlgo.resize(picture, filtername=kernel, roi=oiio.ROI(0, width, 0, tall, 0, 1, 0, 3)).get_pixels(oiio.FLOAT)


def main(folder, width):
    tall = width // 2
    clean = air(1024)
    upper = clean[:256]
    peak = int(np.argmax(upper.sum((0, 2))))
    azimuth = math.atan2(SUN[0], SUN[2])
    wanted = (0.5 - ((math.degrees(azimuth) % 360) - 180) / 360) * 1024
    clean = np.roll(clean, int(round(wanted)) - peak, axis=1)
    mean = (clean[:256] * np.cos((0.5 - (np.arange(256) + 0.5) / 512) * math.pi)[:, None, None]).mean()
    sky = np.maximum(resized(clean, width, tall), 0) * (0.62 / mean)
    u, v = (np.arange(width) + 0.5) / width, (np.arange(tall) + 0.5) / tall
    turn = (math.pi - 2 * math.pi * (u - 0.5)).astype(np.float32)[None, :]
    level = ((0.5 - v) * math.pi).astype(np.float32)[:, None]
    y = np.sin(level)
    x, z = np.sin(turn) * np.cos(level), np.cos(turn) * np.cos(level)
    facing = np.clip(x * SUN[0] + y * SUN[1] + z * SUN[2], -1, 1)
    half = tall // 2
    sky[half:] = sky[half - 1]
    luma = sky @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    low = np.exp(-np.abs(level) / math.radians(13))[..., None]
    sky = luma[..., None] + (sky - luma[..., None]) * (1.10 - 0.62 * low)
    sky = sky * (1 - 0.30 * low) * (1 - low + low * np.array([1.10, 1.0, 0.92], np.float32))
    top = slice(0, half)
    x, z, high, bright = x[top], z[top], np.broadcast_to(y[top], x[top].shape), facing[top]
    px, pz = x / (high + 0.045), z / (high + 0.045)
    wind = 0.62
    a, b = px * math.cos(wind) + pz * math.sin(wind), -px * math.sin(wind) + pz * math.cos(wind)
    bend = fbm(a * 0.35, b * 0.35, 3, 3)
    strands = fbm(a * 0.42 + bend * 1.6, b * 2.6 + bend * 3.2, 11, 7, 0.58)
    patch = fbm(a * 0.30, b * 0.42, 29, 3)
    veil = smooth(-0.02, 0.52, strands * 0.9 + patch * 0.95 + 0.03) * smooth(0.015, 0.16, high)
    comb = fbm(a * 7.5 + bend * 5, b * 2.2 + bend * 3, 47, 4, 0.55)
    veil = veil * (0.72 + 0.55 * np.clip(comb + 0.35, 0, 1))
    sun_flat = SUN[[0, 2]] / np.linalg.norm(SUN[[0, 2]])

    def heap(cx, cz):
        base = fbm(cx * 0.62, cz * 0.62, 71, 3)
        return base * 0.95 + fbm(cx * 2.1, cz * 2.1, 83, 6, 0.56) * 0.62

    qx, qz = x / (high + 0.085), z / (high + 0.085)
    dense = heap(qx, qz)
    ahead = heap(qx + sun_flat[0] * 0.16, qz + sun_flat[1] * 0.16)
    band = smooth(0.035, 0.09, high) * (1 - smooth(0.30, 0.62, high))
    puff = smooth(0.135, 0.40, dense) * band
    lit = np.clip(0.60 + (dense - ahead) * 1.6 - puff * 0.30, 0.10, 1)
    forward = 0.36 + 1.5 * np.clip(bright, 0, 1) ** 6 + 0.35 * np.clip(bright, 0, 1) ** 2
    gold, cool = np.array([1.0, 0.80, 0.58], np.float32), np.array([0.40, 0.47, 0.62], np.float32)
    streak = (gold * (1.15 * forward)[..., None] + cool * 0.55)
    sky[top] = sky[top] * (1 - 0.72 * veil[..., None]) + streak * (0.72 * veil)[..., None]
    body = gold * (lit * (1.05 + 1.1 * forward))[..., None] + cool * (0.62 - 0.25 * lit)[..., None]
    sky[top] = sky[top] * (1 - 0.94 * puff[..., None]) + body * (0.94 * puff)[..., None]
    side = np.clip(facing, 0, 1)[..., None]
    haze = np.array([0.80, 0.66, 0.56], np.float32) * (1 - side ** 1.4) + np.array([1.75, 1.18, 0.74], np.float32) * side ** 1.4
    near = np.exp(-(np.abs(level) / math.radians(4.6)) ** 1.25)[..., None] * 0.86
    sky = sky * (1 - near) + haze * near
    glow = np.exp((facing - 1) * 900) * 7 + np.exp((facing - 1) * 90) * 0.9 + np.exp((facing - 1) * 14) * 0.22
    sky = sky + np.array([1.0, 0.78, 0.50], np.float32) * glow[..., None]
    disc = smooth(math.radians(0.62), math.radians(0.42), np.arccos(facing))[..., None]
    sky = sky * (1 - disc) + np.array([60, 47, 31], np.float32) * disc
    down = np.clip(-y[half:], 0, 1)[..., None]
    floor = np.array([0.50, 0.30, 0.185], np.float32) * (0.92 - 0.35 * down) * (0.92 + 0.10 * np.cos(turn - azimuth))[..., None]
    blend = smooth(0.0, 0.05, down)
    sky[half:] = sky[half:half + 1] * (1 - blend) + floor * blend
    os.makedirs(os.path.join(folder, "desert_canyon.skybox"), exist_ok=True)
    def store(field, path, kind, **notes):
        out = oiio.ImageBuf(oiio.ImageSpec(field.shape[1], field.shape[0], 3, oiio.FLOAT))
        out.set_pixels(oiio.ROI(), np.ascontiguousarray(field, np.float32))
        for key, value in notes.items():
            out.specmod().attribute(key, value)
        out.write(path, kind)
        print(os.path.basename(path), os.path.getsize(path))

    calm = sky * np.minimum(1, 24 / np.maximum(sky.max(2, keepdims=True), 1e-4))
    store(resized(calm, 1024, 512, "box"), os.path.join(folder, "desert_canyon.skybox", "desert_canyon.hdr"), oiio.FLOAT)
    view = sky[:round(tall * 94 / 180)].copy()
    view[half:] = view[half - 1]
    view = np.clip(view / (1 + 0.85 * view.max(2, keepdims=True)), 0, 1)
    view = np.where(view <= 0.0031308, view * 12.92, 1.055 * np.maximum(view, 1e-6) ** (1 / 2.4) - 0.055)
    store(view + np.random.default_rng(3).uniform(-0.5, 0.5, view.shape) / 255, os.path.join(folder, "desert_sky.jpg"), oiio.UINT8, Compression="jpeg:90")
    print("mean", sky[:half].mean((0, 1)), "horizon", sky[half - 8].mean(0))


arguments = sys.argv[sys.argv.index("--") + 1:]
main(arguments[0], int(arguments[1]))
