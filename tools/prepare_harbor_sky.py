import math
import os
import sys

import bpy
import numpy as np
import OpenImageIO as oiio

SUN_AZIMUTH = 77.0
SUN_ELEVATION = 7.0


def link(tree, a, b):
    tree.links.new(a, b)


def node(tree, kind, **values):
    made = tree.nodes.new(kind)
    for key, value in values.items():
        if key.startswith("in_"):
            made.inputs[key[3:].replace("_", " ")].default_value = value
        else:
            setattr(made, key, value)
    return made


def maths(tree, operation, a, b=None, clamp=False):
    made = node(tree, "ShaderNodeMath", operation=operation, use_clamp=clamp)
    for index, value in enumerate((a, b)):
        if value is None:
            continue
        if hasattr(value, "links"):
            link(tree, value, made.inputs[index])
        else:
            made.inputs[index].default_value = value
    return made.outputs[0]


def ramp(tree, value, low, high, out_low=0.0, out_high=1.0):
    made = node(tree, "ShaderNodeMapRange", interpolation_type="SMOOTHSTEP")
    link(tree, value, made.inputs["Value"])
    for name, number in (("From Min", low), ("From Max", high), ("To Min", out_low), ("To Max", out_high)):
        made.inputs[name].default_value = number
    return made.outputs[0]


def fbm(tree, position, scale, detail, rough, offset=(0, 0, 0), stretch=(1, 1, 1)):
    place = node(tree, "ShaderNodeMapping")
    link(tree, position, place.inputs["Vector"])
    place.inputs["Location"].default_value = offset
    place.inputs["Scale"].default_value = [scale * s for s in stretch]
    noise = node(tree, "ShaderNodeTexNoise")
    link(tree, place.outputs[0], noise.inputs["Vector"])
    noise.inputs["Scale"].default_value = 1
    noise.inputs["Detail"].default_value = detail
    noise.inputs["Roughness"].default_value = rough
    return noise.outputs["Fac"] if "Fac" in noise.outputs else noise.outputs[0]


def layer(name, low, high, reach, density, build):
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, (low + high) / 2))
    box = bpy.context.object
    box.name = name
    box.scale = (reach * 2, reach * 2, high - low)
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    tree = material.node_tree
    tree.nodes.clear()
    out = node(tree, "ShaderNodeOutputMaterial")
    volume = node(tree, "ShaderNodeVolumeScatter")
    volume.inputs["Color"].default_value = (0.99, 0.99, 0.99, 1)
    volume.inputs["Anisotropy"].default_value = 0.55
    link(tree, volume.outputs[0], out.inputs["Volume"])
    place = node(tree, "ShaderNodeNewGeometry").outputs["Position"]
    split = node(tree, "ShaderNodeSeparateXYZ")
    link(tree, place, split.inputs[0])
    shape = build(tree, place, split.outputs)
    link(tree, maths(tree, "MULTIPLY", shape, density), volume.inputs["Density"])
    box.data.materials.append(material)
    return box


def storm(low, high):
    def build(tree, place, axes):
        level = maths(tree, "DIVIDE", maths(tree, "SUBTRACT", axes["Z"], low), high - low)
        broad = fbm(tree, place, 1 / 6400, 2, 0.5, offset=(3.7, 1.2, 0), stretch=(1, 0.75, 0.4))
        middle = fbm(tree, place, 1 / 1500, 6, 0.62, offset=(9.1, 4.4, 2))
        fine = fbm(tree, place, 1 / 260, 6, 0.66, offset=(1.1, 7.7, 5))
        sunward = maths(tree, "ADD", maths(tree, "MULTIPLY", axes["X"], math.sin(math.radians(SUN_AZIMUTH))),
                        maths(tree, "MULTIPLY", axes["Y"], math.cos(math.radians(SUN_AZIMUTH))))
        clearing = ramp(tree, sunward, 5200, 12500, 0.0, 0.17)
        total = maths(tree, "ADD", maths(tree, "MULTIPLY", broad, 0.62), maths(tree, "MULTIPLY", middle, 0.46))
        total = maths(tree, "ADD", total, maths(tree, "MULTIPLY", fine, 0.21))
        base = ramp(tree, level, 0.0, 0.16)
        crown = ramp(tree, level, 0.22, 1.0, 0.0, 0.30)
        total = maths(tree, "SUBTRACT", maths(tree, "SUBTRACT", total, crown), clearing)
        return maths(tree, "MULTIPLY", ramp(tree, total, 0.578, 0.642), base)
    return build


def veil(low, high):
    def build(tree, place, axes):
        level = maths(tree, "DIVIDE", maths(tree, "SUBTRACT", axes["Z"], low), high - low)
        streak = fbm(tree, place, 1 / 5200, 6, 0.6, offset=(5, 2, 0), stretch=(0.35, 1.5, 1))
        patch = fbm(tree, place, 1 / 14000, 2, 0.5, offset=(1, 8, 0))
        total = maths(tree, "ADD", maths(tree, "MULTIPLY", streak, 0.6), maths(tree, "MULTIPLY", patch, 0.5))
        edge = maths(tree, "MULTIPLY", ramp(tree, level, 0, 0.3), ramp(tree, level, 0.6, 1.0, 1.0, 0.0))
        return maths(tree, "MULTIPLY", ramp(tree, total, 0.52, 0.78), edge)
    return build


def main(path, width, samples, band):
    scene = bpy.context.scene
    for item in list(bpy.data.objects):
        bpy.data.objects.remove(item)
    scene.render.engine = "CYCLES"
    preferences = bpy.context.preferences.addons["cycles"].preferences
    preferences.compute_device_type = "METAL"
    preferences.get_devices()
    for device in preferences.devices:
        device.use = device.type == "METAL"
    scene.cycles.device = "GPU"
    world = bpy.data.worlds.new("dusk")
    world.use_nodes = True
    scene.world = world
    tree = world.node_tree
    sky = node(tree, "ShaderNodeTexSky", sky_type="MULTIPLE_SCATTERING", sun_disc=True, sun_size=math.radians(0.9), sun_intensity=0.55,
               sun_elevation=math.radians(SUN_ELEVATION), sun_rotation=math.radians(SUN_AZIMUTH), altitude=20, air_density=1.8, aerosol_density=3.4, ozone_density=1.6)
    background = next(n for n in tree.nodes if n.type == "BACKGROUND")
    link(tree, sky.outputs[0], background.inputs[0])
    background.inputs[1].default_value = 1.0
    layer("storm", 1300, 3300, 42000, 0.016, storm(1300, 3300))
    layer("veil", 7000, 7700, 70000, 0.0011, veil(7000, 7700))
    eye = bpy.data.cameras.new("eye")
    eye.type = "PANO"
    eye.panorama_type = "EQUIRECTANGULAR"
    eye.clip_end = 1e6
    body = bpy.data.objects.new("eye", eye)
    body.rotation_euler = (math.radians(90), 0, 0)
    body.location = (0, 0, 5)
    scene.collection.objects.link(body)
    scene.camera = body
    cycles = scene.cycles
    cycles.samples = samples
    cycles.use_adaptive_sampling = True
    cycles.adaptive_threshold = 0.02
    cycles.use_denoising = True
    cycles.max_bounces = 24
    cycles.volume_bounces = 12
    cycles.sample_clamp_indirect = 12
    cycles.caustics_reflective = cycles.caustics_refractive = False
    scene.render.resolution_x = width
    scene.render.resolution_y = width // 2
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "Raw"
    if band:
        scene.render.use_border = scene.render.use_crop_to_border = True
        scene.render.border_min_x, scene.render.border_max_x = 0, 1
        scene.render.border_min_y, scene.render.border_max_y = 0.5, 0.5 + band / 180
    settings = scene.render.image_settings
    settings.file_format = "OPEN_EXR"
    settings.color_depth = "16"
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def resized(field, width, tall, kernel):
    picture = oiio.ImageBuf(oiio.ImageSpec(field.shape[1], field.shape[0], 3, oiio.FLOAT))
    picture.set_pixels(oiio.ROI(), np.ascontiguousarray(field, np.float32))
    return oiio.ImageBufAlgo.resize(picture, filtername=kernel, roi=oiio.ROI(0, width, 0, tall, 0, 1, 0, 3)).get_pixels(oiio.FLOAT)


def clean(picture):
    pixels = picture.get_pixels(oiio.FLOAT)[..., :3]
    broken = ~np.isfinite(pixels).all(2)
    pixels[broken] = np.roll(np.nan_to_num(pixels, nan=0, posinf=0, neginf=0), 3, 1)[broken]
    return np.maximum(pixels, 0)


def grade(source, folder, width, detail=None):
    picture = oiio.ImageBuf(source)
    if picture.spec().width != width:
        picture = oiio.ImageBufAlgo.resize(picture, filtername="lanczos3", roi=oiio.ROI(0, width, 0, width // 2, 0, 1, 0, picture.nchannels))
    sky = clean(picture)
    tall = width // 2
    if detail:
        fine = clean(oiio.ImageBuf(detail))
        rows = min(fine.shape[0], tall // 2)
        fade = np.clip(np.arange(rows) / 90, 0, 1)[:, None, None]
        sky[tall // 2 - rows: tall // 2] = sky[tall // 2 - rows: tall // 2] * (1 - fade) + fine[-rows:] * fade
    level = (0.5 - (np.arange(tall) + 0.5) / tall) * math.pi
    turn = ((np.arange(width) + 0.5) / width - 0.5) * 2 * math.pi
    y, flat = np.sin(level)[:, None], np.cos(level)[:, None]
    azimuth, height = math.radians(SUN_AZIMUTH), math.radians(SUN_ELEVATION)
    facing = np.clip(flat * np.cos(turn[None, :] - azimuth) * math.cos(height) + y * math.sin(height), -1, 1)
    sky = np.minimum(sky, 90)
    luma = sky @ np.array([0.2126, 0.7152, 0.0722])
    cool = np.clip((sky[..., 2] - sky[..., 0]) / np.maximum(sky.max(2), 1e-4), 0, 1)[..., None]
    sky = sky * (1 - cool * np.array([0.10, -0.02, 0.36]))
    shade = np.clip(1 - luma / 0.42, 0, 1)[..., None]
    sky = sky * (1 - shade * np.array([0.34, 0.14, -0.10]))
    side = (0.5 + 0.5 * facing)[..., None]
    sky = sky * (0.74 + 0.40 * side ** 1.6)
    grey = (sky @ np.array([0.2126, 0.7152, 0.0722]))[..., None]
    sky = np.maximum(grey + (sky - grey) * 1.28, 0) * 0.44
    sky = sky * np.maximum(grey / 1.4, 0.05) ** 0.09 + np.array([0.024, 0.047, 0.062])
    calm = resized(sky, 256, 128, "box")
    calm = resized(calm, width, tall, "cubic")
    close = np.clip((np.radians(8.5) - np.arccos(facing)) / np.radians(3), 0, 1)[..., None]
    sky = sky * (1 - close) + np.maximum(calm, 0) * close
    toward = (np.clip(facing, 0, 1) ** 5)[..., None]
    sky = sky * (1 + toward * np.array([-0.42, -0.62, -0.42]))
    warm = np.array([1.0, 0.31, 0.095])
    sky = sky * (1 + (np.array([1.12, 0.84, 0.60]) - 1) * np.clip(side * 1.5 - 0.6, 0, 1))
    glow = np.exp((facing - 1) * 110) * 1.3 + np.exp((facing - 1) * 10) * 0.22
    band = np.exp(-(np.abs(level) / math.radians(5.5)) ** 1.5)[:, None]
    sky = sky + warm * (glow * (0.35 + 0.65 * band))[..., None]
    haze = np.array([0.105, 0.135, 0.175]) + warm * (np.clip(facing, 0, 1) ** 3)[..., None] * 0.72 + np.array([0.20, 0.105, 0.045]) * (np.clip(-facing, 0, 1) ** 1.2)[..., None]
    near = np.exp(-(np.abs(level) / math.radians(1.9)) ** 1.3)[:, None, None]
    sky = sky * (1 - near * 0.80) + haze * near * 0.80
    upper = sky[: tall // 2]
    calm = upper[::-1] * np.minimum(1, 5 / np.maximum(upper[::-1].max(2, keepdims=True), 1e-4))
    mirror = resized(resized(calm, 48, 14, "box"), width, tall // 2, "cubic")
    fade = np.exp(-np.linspace(0, 1, tall // 2) * 3.2)[:, None, None]
    floor = np.maximum(mirror, 0) * (0.035 + 0.16 * fade) * np.array([0.86, 0.95, 1.0]) + np.array([0.012, 0.015, 0.019])
    sky[tall // 2:] = floor
    distance = np.arccos(facing)
    disc = np.clip((math.radians(0.95) - distance) / math.radians(0.14), 0, 1)[..., None]
    sky = sky * (1 - disc) + np.array([46.0, 25.0, 9.0]) * disc
    small = resized(sky * np.minimum(1, 40 / np.maximum(sky.max(2, keepdims=True), 1e-4)), 1024, 512, "box")
    light = oiio.ImageBuf(oiio.ImageSpec(1024, 512, 3, oiio.FLOAT))
    light.set_pixels(oiio.ROI(), small)
    light.write(os.path.join(folder, "harbor_dusk.skybox", "harbor_dusk.hdr"))
    first, last = round(tall * (0.5 - 86 / 180)), round(tall * (0.5 + 4 / 180))
    view = sky[first:last]
    view = np.clip(view / (1 + 0.72 * view.max(2, keepdims=True)), 0, 1)
    halo = np.exp(-(distance[first:last] / math.radians(2.6)) ** 1.4)[..., None] * 0.55
    view = view * (1 - halo) + np.array([1.0, 0.62, 0.26]) * halo
    core = np.clip((math.radians(1.05) - distance[first:last]) / math.radians(0.30), 0, 1)[..., None]
    view = view * (1 - core) + np.array([1.0, 0.93, 0.74]) * core
    view = np.where(view <= 0.0031308, view * 12.92, 1.055 * np.maximum(view, 1e-6) ** (1 / 2.4) - 0.055)
    view = view + np.random.default_rng(3).uniform(-0.5, 0.5, view.shape) / 255
    face = oiio.ImageBuf(oiio.ImageSpec(width, last - first, 3, oiio.FLOAT))
    face.set_pixels(oiio.ROI(), np.ascontiguousarray(view, np.float32))
    face.specmod().attribute("Compression", "jpeg:95")
    face.write(os.path.join(folder, "harbor_sky.jpg"), oiio.UINT8)
    print("sky mean", sky[: tall // 2].mean((0, 1)), "floor", floor.mean((0, 1)))


if __name__ == "__main__":
    arguments = sys.argv[sys.argv.index("--") + 1:]
    if arguments[0] == "grade":
        grade(arguments[1], arguments[2], int(arguments[3]), *arguments[4:])
    else:
        main(arguments[0], int(arguments[1]), int(arguments[2]), float(arguments[3]) if len(arguments) > 3 else 0)
