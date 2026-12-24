import math
import os
import random
import sys

import bpy
import numpy as np

random.seed(12)
SUN = (-0.5, 1.0, 0.45)


def start(width, samples):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    try:
        prefs.compute_device_type = "METAL"
        prefs.get_devices()
        for device in prefs.devices:
            device.use = True
        scene.cycles.device = "GPU"
    except TypeError:
        pass
    scene.cycles.samples = samples
    scene.cycles.use_denoising = False
    scene.cycles.max_bounces = 0
    scene.view_settings.view_transform = "Raw"
    scene.render.resolution_x, scene.render.resolution_y = width, width // 2
    scene.render.image_settings.file_format = "OPEN_EXR"
    scene.render.image_settings.color_depth = "16"
    scene.render.image_settings.color_mode = "RGB"
    camera = bpy.data.cameras.new("Eye")
    camera.type, camera.panorama_type = "PANO", "EQUIRECTANGULAR"
    camera.clip_end = 20_000
    eye = bpy.data.objects.new("Eye", camera)
    eye.location, eye.rotation_euler = (0, 0, 2), (math.pi / 2, 0, 0)
    scene.collection.objects.link(eye)
    scene.camera = eye
    return scene


class Nodes:
    def __init__(self, tree):
        self.tree = tree

    def make(self, kind, **settings):
        node = self.tree.nodes.new(kind)
        for key, value in settings.items():
            setattr(node, key, value)
        return node

    def math(self, op, a, b=None, c=None, clamp=False):
        node = self.make("ShaderNodeMath", operation=op, use_clamp=clamp)
        for slot, value in enumerate((a, b, c)):
            if value is None:
                continue
            if isinstance(value, (int, float)):
                node.inputs[slot].default_value = value
            else:
                self.tree.links.new(value, node.inputs[slot])
        return node.outputs[0]

    def span(self, value, low, high, out_low=0.0, out_high=1.0):
        node = self.make("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP")
        self.tree.links.new(value, node.inputs["Value"])
        for name, number in (("From Min", low), ("From Max", high), ("To Min", out_low), ("To Max", out_high)):
            node.inputs[name].default_value = number
        return node.outputs[0]

    def noise(self, vector, scale, detail, rough=0.55, warp=0.0):
        node = self.make("ShaderNodeTexNoise")
        node.inputs["Scale"].default_value, node.inputs["Detail"].default_value = scale, detail
        node.inputs["Roughness"].default_value, node.inputs["Distortion"].default_value = rough, warp
        self.tree.links.new(vector, node.inputs["Vector"])
        return node.outputs["Fac"]

    def blend(self, a, b, amount, mode="MIX"):
        node = self.make("ShaderNodeMix", data_type="RGBA", blend_type=mode, clamp_result=False)
        for slot, value in ((0, amount), (6, a), (7, b)):
            if isinstance(value, (int, float)):
                node.inputs[slot].default_value = value
            elif isinstance(value, tuple):
                node.inputs[slot].default_value = (*value, 1)
            else:
                self.tree.links.new(value, node.inputs[slot])
        return node.outputs[2]


def heavens(scene):
    world = bpy.data.worlds.new("Heavens")
    scene.world = world
    world.use_nodes = True
    n = Nodes(world.node_tree)
    back = next(x for x in world.node_tree.nodes if x.type == "BACKGROUND")
    ray = n.make("ShaderNodeTexCoord").outputs["Generated"]
    split = n.make("ShaderNodeSeparateXYZ")
    world.node_tree.links.new(ray, split.inputs[0])
    x, y, z = split.outputs
    high = n.math("MAXIMUM", z, 0.0)
    drop = n.math("ADD", high, 0.13)
    flat = n.make("ShaderNodeCombineXYZ")
    world.node_tree.links.new(n.math("DIVIDE", x, drop), flat.inputs[0])
    world.node_tree.links.new(n.math("DIVIDE", y, drop), flat.inputs[1])
    deck = flat.outputs[0]
    big = n.noise(deck, 0.55, 9, 0.58, 0.35)
    fine = n.noise(deck, 1.9, 10, 0.62, 0.6)
    wide = n.noise(deck, 0.16, 3, 0.5)
    cloud = n.math("ADD", n.math("MULTIPLY", big, 0.66), n.math("MULTIPLY", fine, 0.34))
    cover = n.span(cloud, 0.38, 0.60)
    belly = n.span(cloud, 0.44, 0.74)
    glow = n.span(high, 0.0, 0.72, 1.0, 0.0)
    glow = n.math("POWER", glow, 1.7)
    zone = n.span(wide, 0.36, 0.64)
    base = n.blend((0.013, 0.014, 0.038), (0.170, 0.066, 0.105), glow)
    lit = n.blend((0.090, 0.062, 0.135), n.blend((0.56, 0.17, 0.23), (0.58, 0.28, 0.12), zone), glow)
    dark = n.blend((0.026, 0.022, 0.052), (0.21, 0.078, 0.130), glow)
    clouds = n.blend(dark, lit, belly)
    sky = n.blend(base, clouds, cover)
    length = math.sqrt(sum(c * c for c in SUN))
    way = n.make("ShaderNodeCombineXYZ")
    way.inputs[0].default_value, way.inputs[1].default_value, way.inputs[2].default_value = SUN[0] / length, -SUN[2] / length, SUN[1] / length
    dot = n.make("ShaderNodeVectorMath", operation="DOT_PRODUCT")
    world.node_tree.links.new(ray, dot.inputs[0])
    world.node_tree.links.new(way.outputs[0], dot.inputs[1])
    face = dot.outputs["Value"]
    thin = n.math("SUBTRACT", 1.0, n.math("MULTIPLY", cover, 0.62))
    disc = n.math("MULTIPLY", n.span(face, 0.99955, 0.99972, 0.0, 9.0), thin)
    halo = n.math("MULTIPLY", n.math("POWER", n.math("MAXIMUM", face, 0.0), 260.0), n.math("MULTIPLY", thin, 0.42))
    wide_halo = n.math("MULTIPLY", n.math("POWER", n.math("MAXIMUM", face, 0.0), 22.0), n.math("MULTIPLY", belly, 0.055))
    moon = n.math("ADD", disc, n.math("ADD", halo, wide_halo))
    light = n.blend((0, 0, 0), (0.62, 0.78, 1.0), 1.0)
    strong = n.make("ShaderNodeVectorMath", operation="SCALE")
    world.node_tree.links.new(light, strong.inputs[0])
    world.node_tree.links.new(moon, strong.inputs["Scale"])
    total = n.make("ShaderNodeVectorMath", operation="ADD")
    world.node_tree.links.new(sky, total.inputs[0])
    world.node_tree.links.new(strong.outputs[0], total.inputs[1])
    world.node_tree.links.new(total.outputs[0], back.inputs[0])


def tower_skin():
    material = bpy.data.materials.new("tower")
    material.use_nodes = True
    n = Nodes(material.node_tree)
    out = next(x for x in material.node_tree.nodes if x.type == "OUTPUT_MATERIAL")
    links = material.node_tree.links
    uv = n.make("ShaderNodeUVMap", uv_map="st").outputs[0]
    split = n.make("ShaderNodeSeparateXYZ")
    links.new(uv, split.inputs[0])
    u, v = split.outputs[0], split.outputs[1]
    cell = n.make("ShaderNodeVectorMath", operation="FLOOR")
    links.new(uv, cell.inputs[0])
    rnd = n.make("ShaderNodeTexWhiteNoise", noise_dimensions="2D")
    links.new(cell.outputs[0], rnd.inputs["Vector"])
    group = n.make("ShaderNodeObjectInfo").outputs["Random"]
    fu, fv = n.math("FRACT", u), n.math("FRACT", v)
    pane = n.math("MULTIPLY", n.math("LESS_THAN", n.math("ABSOLUTE", n.math("SUBTRACT", fu, 0.5)), 0.38), n.math("LESS_THAN", n.math("ABSOLUTE", n.math("SUBTRACT", fv, 0.5)), 0.30))
    on = n.math("GREATER_THAN", rnd.outputs["Value"], n.math("ADD", 0.42, n.math("MULTIPLY", group, 0.38)))
    warm = n.make("ShaderNodeSeparateXYZ")
    links.new(rnd.outputs["Color"], warm.inputs[0])
    tone = n.blend((1.0, 0.62, 0.30), (0.62, 0.82, 1.0), n.math("GREATER_THAN", warm.outputs[1], 0.62))
    power = n.math("MULTIPLY", n.math("MULTIPLY", pane, on), n.math("ADD", 0.12, n.math("MULTIPLY", warm.outputs[2], 0.55)))
    place = n.make("ShaderNodeNewGeometry").outputs["Position"]
    spot = n.make("ShaderNodeSeparateXYZ")
    links.new(place, spot.inputs[0])
    far = n.make("ShaderNodeVectorMath", operation="LENGTH")
    links.new(place, far.inputs[0])
    haze = n.span(far.outputs["Value"], 350, 2600, 0.12, 0.90)
    low = n.span(spot.outputs[2], 0, 190, 1.0, 0.0)
    air = n.blend((0.085, 0.046, 0.090), (0.40, 0.165, 0.165), low)
    wall = n.blend((0.010, 0.011, 0.020), (0.055, 0.035, 0.050), low)
    body = n.make("ShaderNodeVectorMath", operation="SCALE")
    links.new(tone, body.inputs[0])
    links.new(power, body.inputs["Scale"])
    total = n.make("ShaderNodeVectorMath", operation="ADD")
    links.new(wall, total.inputs[0])
    links.new(body.outputs[0], total.inputs[1])
    shown = n.blend(total.outputs[0], air, haze)
    glow = n.make("ShaderNodeEmission")
    links.new(shown, glow.inputs[0])
    links.new(glow.outputs[0], out.inputs[0])
    return material


def lamp_skin(color, power):
    material = bpy.data.materials.new("lamp")
    material.use_nodes = True
    out = next(x for x in material.node_tree.nodes if x.type == "OUTPUT_MATERIAL")
    glow = material.node_tree.nodes.new("ShaderNodeEmission")
    glow.inputs[0].default_value, glow.inputs[1].default_value = (*color, 1), power
    material.node_tree.links.new(glow.outputs[0], out.inputs[0])
    return material


def box(scene, x, y, wide, deep, tall, turn, material, base=0.0, floors=True):
    points, faces, uvs = [], [], []
    w, d = wide / 2, deep / 2
    ring = [(-w, -d), (w, -d), (w, d), (-w, d)]
    ring = [(x + a * math.cos(turn) - b * math.sin(turn), y + a * math.sin(turn) + b * math.cos(turn)) for a, b in ring]
    shift = random.randrange(400)
    for i in range(4):
        a, b = ring[i], ring[(i + 1) % 4]
        long = (wide if i % 2 == 0 else deep) / 3.6
        first = len(points)
        points += [(*a, base), (*b, base), (*b, base + tall), (*a, base + tall)]
        faces.append((first, first + 1, first + 2, first + 3))
        uvs += [(shift + i * 60, 0), (shift + i * 60 + round(long), 0), (shift + i * 60 + round(long), round(tall / 3.5)), (shift + i * 60, round(tall / 3.5))]
    first = len(points)
    points += [(*p, base + tall) for p in ring]
    faces.append((first, first + 1, first + 2, first + 3))
    uvs += [(0, 0)] * 4
    mesh = bpy.data.meshes.new("tower")
    mesh.from_pydata(points, [], faces)
    layer = mesh.uv_layers.new(name="st")
    for loop, value in zip(layer.data, uvs):
        loop.uv = value
    mesh.materials.append(material)
    scene.collection.objects.link(bpy.data.objects.new("tower", mesh))


def skyline(scene):
    skin = tower_skin()
    tones = [((1.0, 0.05, 0.25), 2.2), ((0.05, 0.6, 1.0), 2.0), ((1.0, 0.35, 0.05), 2.2), ((0.4, 0.12, 1.0), 2.0), ((0.1, 0.9, 0.6), 1.4)]
    lamps = [lamp_skin(*t) for t in tones]
    beacon = lamp_skin((1.0, 0.03, 0.02), 5.0)
    for ring, count, low, high in [(2300, 150, 70, 300), (1500, 120, 60, 260), (950, 100, 40, 190), (620, 90, 26, 110)]:
        for i in range(count):
            a = (i + random.uniform(-0.35, 0.35)) / count * math.tau
            r = ring * random.uniform(0.88, 1.14)
            cluster = 0.45 + 0.55 * max(0.0, math.sin(a * 2.0 + 0.7) * 0.6 + math.sin(a * 5.0) * 0.4)
            tall = random.uniform(low, high) * (0.42 + cluster)
            x, y = math.cos(a) * r, math.sin(a) * r
            wide = random.uniform(24, 62)
            box(scene, x, y, wide, random.uniform(24, 50), tall, a + random.uniform(-0.6, 0.6), skin)
            if random.random() < 0.4:
                box(scene, x, y, wide * 0.55, wide * 0.5, tall * 0.22, a, skin, base=tall)
            if tall > high * 0.62:
                box(scene, x, y, 2.2, 2.2, 2.2, 0, beacon, base=tall * 1.24 + 6)
                box(scene, x, y, 1.0, 1.0, tall * 0.26 + 6, 0, skin, base=tall)
            if random.random() < 0.34:
                k = 1 - wide * 0.62 / r
                box(scene, x * k, y * k, random.uniform(5, 22), 1.0, random.uniform(5, 26), a + math.pi / 2, random.choice(lamps), base=tall * random.uniform(0.35, 0.85))
    ground = lamp_skin((0.030, 0.026, 0.038), 1.0)
    box(scene, 0, 0, 9000, 9000, 1.0, 0, ground, base=-2.0)


def save(path, image):
    import struct
    height, width, _ = image.shape
    top = np.maximum(image.max(axis=2), 1e-9)
    mantissa, exponent = np.frexp(top)
    scale = mantissa * 256.0 / top
    packed = np.zeros((height, width, 4), np.uint8)
    packed[..., :3] = np.clip(image * scale[..., None], 0, 255).astype(np.uint8)
    packed[..., 3] = np.where(top > 1e-8, exponent + 128, 0).astype(np.uint8)
    with open(path, "wb") as out:
        out.write(b"#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y %d +X %d\n" % (height, width))
        for row in packed:
            out.write(struct.pack(">BBH", 2, 2, width))
            for channel in range(4):
                line, i = row[:, channel], 0
                change = np.flatnonzero(np.diff(line)) + 1
                edges = np.concatenate([[0], change, [width]])
                pending = 0
                chunk = bytearray()
                def flush(a, b):
                    while a < b:
                        n = min(128, b - a)
                        chunk.append(n)
                        chunk.extend(line[a:a + n].tobytes())
                        a += n
                for a, b in zip(edges, edges[1:]):
                    if b - a >= 4:
                        flush(pending, a)
                        while a < b:
                            n = min(127, b - a)
                            chunk.append(128 + n)
                            chunk.append(int(line[a]))
                            a += n
                        pending = b
                flush(pending, width)
                out.write(bytes(chunk))


NEON = [(1.0, 0.06, 0.34), (0.04, 0.62, 1.0), (1.0, 0.36, 0.06), (0.36, 0.10, 1.0), (0.85, 0.94, 1.0), (1.0, 0.72, 0.42), (0.05, 0.95, 0.60)]


def signs(data):
    height, width, _ = data.shape
    lift = 90 - (np.arange(height) + 0.5) / height * 180
    turn = (np.arange(width) + 0.5) / width * 360
    picture = data.copy()
    picture[lift < 0] = (0.012, 0.012, 0.018)

    def pour(azimuth, wide, low, high, color, power, soft=0.8):
        gap = np.abs((turn - azimuth + 180) % 360 - 180)
        across = np.clip((wide / 2 + soft - gap) / soft, 0, 1)
        along = np.clip((lift - low) / soft, 0, 1) * np.clip((high - lift) / soft, 0, 1)
        picture[:] = np.maximum(picture, (along[:, None] * across[None])[..., None] * np.array(color, np.float32) * power)

    dice = random.Random(5)
    for index in range(30):
        low = dice.uniform(1, 9)
        pour(index * 12 + dice.uniform(-4, 4), dice.uniform(1.2, 3.6), low, low + dice.uniform(12, 40), NEON[index * 3 % 7], dice.uniform(2.4, 5.0))
    for index in range(36):
        pour(index * 10 + 5, dice.uniform(5, 9), 0.0, dice.uniform(2.0, 4.5), [(1.0, 0.70, 0.42), (0.80, 0.92, 1.0), (1.0, 0.45, 0.20)][index % 3], dice.uniform(0.7, 1.5), 1.2)
    for azimuth in (0, 90, 180, 270):
        pour(azimuth, 52, 58, 66, (0.62, 0.76, 1.0), 1.7, 3.0)
    return picture


def main():
    out, width = sys.argv[sys.argv.index("--") + 1], int(sys.argv[sys.argv.index("--") + 2])
    scene = start(width, 48)
    heavens(scene)
    skyline(scene)
    path = os.path.splitext(out)[0] + ".exr"
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    image = bpy.data.images.load(path)
    image.colorspace_settings.name = "Non-Color"
    data = np.array(image.pixels[:], np.float32).reshape(width // 2, width, -1)[::-1, :, :3]
    if "light" in sys.argv:
        data = signs(data)
    save(out, np.minimum(data, 40.0))
    small = data.reshape(width // 2 // 4, 4, width // 4, 4, 3).mean((1, 3)) if width >= 2048 else data
    shown = bpy.data.images.new("look", small.shape[1], small.shape[0])
    shown.colorspace_settings.name = "Non-Color"
    curve = np.clip(small * 1.6, 0, 1) ** (1 / 2.2)
    shown.pixels.foreach_set(np.concatenate([curve[::-1], np.ones((*curve.shape[:2], 1), np.float32)], 2).ravel())
    shown.filepath_raw, shown.file_format = os.path.splitext(out)[0] + ".look.png", "PNG"
    shown.save()


main()
