import math
import os
import sys

import bpy
import numpy as np

WORK, SAMPLES = sys.argv[sys.argv.index("--") + 1], int(sys.argv[sys.argv.index("--") + 2])
ONLY = sys.argv[sys.argv.index("--") + 3:]
os.makedirs(WORK, exist_ok=True)


class Bag:
    def __init__(self):
        self.points, self.faces, self.slots, self.total = [], [], [], 0

    def add(self, points, faces, slot):
        self.points.append(np.asarray(points, float))
        self.faces.append(np.asarray(faces, int) + self.total)
        self.slots.append(np.full(len(faces), slot))
        self.total += len(points)

    def tube(self, path, radii, sides, slot):
        path, radii = np.asarray(path, float), np.asarray(radii, float)
        along = np.gradient(path, axis=0)
        along /= np.linalg.norm(along, axis=1, keepdims=True) + 1e-9
        hint = np.where(np.abs(along[:, 2:3]) > 0.9, [[1.0, 0, 0]], [[0, 0, 1.0]])
        u = np.cross(hint, along)
        u /= np.linalg.norm(u, axis=1, keepdims=True) + 1e-9
        v = np.cross(along, u)
        turn = np.linspace(0, 2 * np.pi, sides, endpoint=False)
        ring = path[:, None] + radii[:, None, None] * (u[:, None] * np.cos(turn)[None, :, None] + v[:, None] * np.sin(turn)[None, :, None])
        faces = []
        for i in range(len(path) - 1):
            for s in range(sides):
                a, b = i * sides + s, i * sides + (s + 1) % sides
                faces += [[a, b, b + sides], [a, b + sides, a + sides]]
        self.add(ring.reshape(-1, 3), faces, slot)

    def blades(self, roots, tips, widths, slot, rng):
        roots, tips, widths = (np.asarray(v, float) for v in (roots, tips, widths))
        gap = tips - roots
        side = np.cross(gap, rng.normal(size=gap.shape))
        side /= np.linalg.norm(side, axis=1, keepdims=True) + 1e-9
        side *= widths[:, None]
        middle = roots + gap * 0.55
        points = np.stack([roots - side * 0.5, roots + side * 0.5, middle + side * 0.9, tips, middle - side * 0.9], 1).reshape(-1, 3)
        first = np.arange(len(roots))[:, None] * 5
        faces = np.concatenate([first + [0, 1, 2], first + [0, 2, 4], first + [4, 2, 3]])
        self.add(points, faces, slot)

    def make(self, name, materials):
        points, faces, slots = np.concatenate(self.points), np.concatenate(self.faces), np.concatenate(self.slots)
        mesh = bpy.data.meshes.new(name)
        mesh.vertices.add(len(points))
        mesh.vertices.foreach_set("co", points.ravel())
        mesh.loops.add(len(faces) * 3)
        mesh.loops.foreach_set("vertex_index", faces.ravel())
        mesh.polygons.add(len(faces))
        mesh.polygons.foreach_set("loop_start", np.arange(len(faces)) * 3)
        mesh.polygons.foreach_set("material_index", slots)
        for material in materials:
            mesh.materials.append(material)
        mesh.update(calc_edges=True)
        thing = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(thing)
        return thing


def paint(name, low, high, through=0.25, scale=3.0, roughness=0.7):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    tree = material.node_tree
    tree.nodes.clear()
    out = tree.nodes.new("ShaderNodeOutputMaterial")
    spot = tree.nodes.new("ShaderNodeNewGeometry")
    noise = tree.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = scale
    ramp = tree.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position, ramp.color_ramp.elements[1].position = 0.36, 0.64
    ramp.color_ramp.elements[0].color, ramp.color_ramp.elements[1].color = (*low, 1), (*high, 1)
    vary = tree.nodes.new("ShaderNodeHueSaturation")
    shift = tree.nodes.new("ShaderNodeMapRange")
    shift.inputs["To Min"].default_value, shift.inputs["To Max"].default_value = 0.62, 1.42
    matte = tree.nodes.new("ShaderNodeBsdfDiffuse")
    leak = tree.nodes.new("ShaderNodeBsdfTranslucent")
    blend = tree.nodes.new("ShaderNodeMixShader")
    blend.inputs[0].default_value = through
    link = tree.links.new
    link(spot.outputs["Position"], noise.inputs["Vector"])
    link(noise.outputs[0], ramp.inputs[0])
    link(ramp.outputs[0], vary.inputs["Color"])
    link(spot.outputs["Random Per Island"], shift.inputs["Value"])
    link(shift.outputs[0], vary.inputs["Value"])
    link(vary.outputs[0], matte.inputs["Color"])
    link(vary.outputs[0], leak.inputs["Color"])
    link(matte.outputs[0], blend.inputs[1])
    link(leak.outputs[0], blend.inputs[2])
    link(blend.outputs[0], out.inputs["Surface"])
    return material


def branch(bag, rng, root, heading, length, pitch, droop, kind, density=1.0, hanging=1.0):
    count = max(5, int(length / 0.16))
    t = np.linspace(0, 1, count)
    out = np.array([math.cos(heading), math.sin(heading), 0.0])
    side = np.array([-out[1], out[0], 0.0])
    sway = rng.normal(0, 0.02) * length
    rise = math.tan(pitch) * t * length - droop * length * np.sin(t * math.pi * 0.62) + droop * length * 1.05 * np.maximum(0, t - 0.55) ** 1.5
    path = root + out * (t * length)[:, None] + side * (sway * np.sin(t * 2.6))[:, None] + np.stack([t * 0, t * 0, rise], 1)
    bag.tube(path, 0.012 + 0.022 * length / 3 * (1 - t) ** 1.2, 4, 0)
    roots, tips, widths = [], [], []
    needle = 0.074 if kind == "spruce" else 0.068

    def clothe(line, amount):
        steps = np.linalg.norm(np.diff(line, axis=0), axis=1)
        reach = steps.sum()
        n = max(4, int(reach * amount * density))
        where = np.sort(rng.random(n)) * reach
        edge = np.concatenate([[0], np.cumsum(steps)])
        spots = np.stack([np.interp(where, edge, line[:, k]) for k in range(3)], 1)
        ahead = np.stack([np.interp(where + 0.05, edge, line[:, k]) for k in range(3)], 1) - spots + 1e-5
        ahead /= np.linalg.norm(ahead, axis=1, keepdims=True)
        wild = rng.normal(size=spots.shape) * [1, 1, 0.75]
        wild -= ahead * (wild * ahead).sum(1, keepdims=True)
        wild /= np.linalg.norm(wild, axis=1, keepdims=True) + 1e-9
        size = needle * rng.uniform(0.75, 1.3, n)
        roots.append(spots)
        tips.append(spots + (ahead * 0.62 + wild * 0.8) * size[:, None])
        widths.append(np.full(n, 0.011 if kind == "spruce" else 0.009))

    clothe(path[count // 9:], 190)
    pitch_out = 0.105 if kind == "spruce" else 0.15
    for index in range(int(length / pitch_out)):
        place = 0.10 + 0.88 * (index + rng.random()) / max(1, int(length / pitch_out))
        base = np.array([np.interp(place, t, path[:, k]) for k in range(3)])
        turn = (1 if index % 2 else -1) * rng.uniform(0.75, 1.15)
        reach = length * (0.44 * (1 - place) + 0.12) * rng.uniform(0.7, 1.2)
        way = out * math.cos(turn) + side * math.sin(turn)
        s = np.linspace(0, 1, 6)
        hang = -(0.34 if kind == "spruce" else 0.14) * reach * s ** 1.4 * hanging
        twig = base + way * (s * reach)[:, None] + np.stack([s * 0, s * 0, hang], 1) + rng.normal(0, 0.008, (6, 3))
        bag.tube(twig, 0.006 * (1 - s * 0.7), 3, 0)
        clothe(twig, 175)
        for small in range(int(reach / 0.075)):
            q = 0.2 + 0.75 * rng.random()
            start = np.array([np.interp(q, s, twig[:, k]) for k in range(3)])
            flip = turn + (0.7 if small % 2 else -0.7)
            aim = out * math.cos(flip) + side * math.sin(flip)
            span = reach * 0.42 * (1.1 - q) + 0.06
            tiny = start + aim * (s * span)[:, None] + np.stack([s * 0, s * 0, -0.2 * span * s], 1)
            clothe(tiny, 170)
    if density:
        bag.blades(np.concatenate(roots), np.concatenate(tips), np.concatenate(widths), 1, rng)


def conifer(name, seed, height, spread, kind, materials, bare=0.018, density=1.0, thin=1.0, snapped=1.0):
    rng = np.random.default_rng(seed)
    bag = Bag()
    levels = np.linspace(0, 1, 14)
    lean = np.stack([np.sin(levels * 2.1 + seed) * 0.012 * height, np.cos(levels * 1.7 + seed) * 0.012 * height, levels * height], 1)
    keep = levels <= snapped + 0.04
    bag.tube(lean[keep], (height * 0.0105 * (1 - levels) ** 0.8 + 0.008)[keep], 9, 0)
    y = bare * height
    turn = rng.random() * 6
    while y < height * min(0.985, snapped):
        t = y / height
        crown = spread * height * (1 - t) ** (0.80 if kind == "spruce" else 0.62) * min(1, 0.55 + (t - bare) * 4)
        amount = max(3, round((6.4 if kind == "spruce" else 5) * thin * (0.75 + 0.4 * (1 - t))))
        for index in range(amount):
            turn += 2 * math.pi / amount * rng.uniform(0.75, 1.25)
            reach = crown * rng.uniform(0.62, 1.16) + 0.10
            if not density and rng.random() < 0.55:
                reach *= 0.35
            pitch = math.radians((-14 + 48 * t ** 1.4) if kind == "spruce" else (-4 + 40 * t)) + rng.normal(0, 0.15)
            root = np.array([np.interp(t, levels, lean[:, 0]), np.interp(t, levels, lean[:, 1]), y + rng.uniform(-0.12, 0.12)])
            branch(bag, rng, root, turn, reach, pitch, (0.18 if kind == "spruce" else 0.08) * (1 - t * 0.6), kind, density)
        y += height * (0.0195 if kind == "spruce" else 0.025) * (0.55 + 0.75 * (1 - t))
        turn += 0.9
    return bag.make(name, materials)


def tuft(name, seed, materials, kind):
    rng = np.random.default_rng(seed)
    bag = Bag()
    count = {"grass": 620, "meadow": 480}.get(kind, 0)
    if count:
        base = rng.normal(0, 0.13, (count, 3)) * [1, 1, 0]
        tall = rng.uniform(0.35, 1.0, count) ** 0.8 * (0.62 if kind == "grass" else 0.46)
        way = base / 0.13 * 0.15 + rng.normal(0, 0.09, (count, 3))
        way[:, 2] = 0
        s = np.linspace(0, 1, 5)
        for index in range(count):
            line = base[index] + way[index] * tall[index] * (s ** 1.8)[:, None] + np.stack([s * 0, s * 0, s * tall[index] * (1 - 0.18 * s)], 1)
            bag.tube(line, 0.0042 * (1 - s * 0.88), 3, 0)
    if kind == "meadow":
        for index in range(64):
            spot = np.clip(rng.normal(0, 0.15, 3), -0.32, 0.32) * [1, 1, 0]
            tall = rng.uniform(0.26, 0.62)
            tip = spot + [rng.normal(0, 0.05), rng.normal(0, 0.05), tall]
            bag.tube([spot, (spot + tip) / 2, tip], [0.004, 0.0035, 0.003], 3, 0)
            slot = 1 + index % 3
            petals = 9
            for petal in range(petals):
                a = petal / petals * 2 * math.pi
                way = np.array([math.cos(a), math.sin(a), rng.uniform(0.1, 0.5)]) * rng.uniform(0.026, 0.04)
                bag.blades([tip], [tip + way], [0.017], slot, rng)
    if kind == "rose":
        for index in range(230):
            a, up = rng.random() * 6.28, rng.random() ** 0.7
            out = np.array([math.cos(a), math.sin(a), 0]) * 0.37 * math.sqrt(1 - up * up * 0.85) * rng.uniform(0.6, 1)
            tip = out + [0, 0, 0.06 + 0.42 * up * rng.uniform(0.8, 1.1)]
            bag.tube([[0, 0, 0], tip * [0.5, 0.5, 0.6], tip], [0.007, 0.005, 0.002], 3, 0)
            n = 90
            wild = rng.normal(size=(n, 3)) + [0, 0, 0.6]
            wild /= np.linalg.norm(wild, axis=1, keepdims=True)
            start = tip + rng.normal(0, 0.032, (n, 3))
            bag.blades(start, start + wild * 0.026, np.full(n, 0.010), 1, rng)
            if index % 3 != 0:
                start = tip + [0, 0, 0.022] + rng.normal(0, 0.014, (26, 3))
                wild = rng.normal(size=(26, 3)) + [0, 0, 0.7]
                bag.blades(start, start + wild * 0.011, np.full(26, 0.012), 2, rng)
    if kind == "mugo":
        for index in range(74):
            a, up = rng.random() * 6.28, rng.random() ** 0.8
            root = np.array([math.cos(a), math.sin(a), 0]) * rng.uniform(0, 0.10)
            reach = rng.uniform(0.7, 1.05)
            branch(bag, rng, root + [0, 0, 0.02], a, reach * (1 - up * 0.68), math.radians(18 + 62 * up), 0.12, "spruce", 1.0, 0.1)
    if kind == "fern":
        for index in range(15):
            a = index * 2.4 + rng.random() * 0.4
            way = np.array([math.cos(a), math.sin(a), 0])
            s = np.linspace(0, 1, 16)
            reach = rng.uniform(0.38, 0.56)
            line = way * (s * reach)[:, None] + np.stack([s * 0, s * 0, 0.62 * reach * 1.5 * np.sin(s * 2.3)], 1)
            bag.tube(line, 0.005 * (1 - s * 0.8), 3, 0)
            side = np.array([-way[1], way[0], 0])
            for k in range(2, 16):
                span = 0.16 * math.sin(s[k] * 2.9) + 0.012
                for flip in (-1, 1):
                    n = 9
                    q = np.linspace(0.1, 1, n)[:, None]
                    spots = line[k] + side * flip * span * q + way * 0.03 * q
                    tips = spots + way * 0.028 * (1.2 - q) + side * flip * 0.012 - [0, 0, 0.006]
                    bag.blades(spots, tips, np.full(n, 0.017), 1, rng)
    return bag.make(name, materials)


def setup():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    options = bpy.context.preferences.addons["cycles"].preferences
    options.compute_device_type = "METAL"
    options.get_devices()
    for device in options.devices:
        device.use = device.type == "METAL"
    scene.cycles.device = "GPU"
    scene.cycles.samples = SAMPLES
    scene.cycles.use_denoising = False
    scene.cycles.max_bounces = 5
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "OPEN_EXR"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.color_depth = "16"
    world = bpy.data.worlds.new("light")
    world.use_nodes = True
    scene.world = world
    ground = world.node_tree.nodes["Background"]
    ground.inputs["Color"].default_value = (1, 1, 1, 1)
    spot = world.node_tree.nodes.new("ShaderNodeTexCoord")
    split = world.node_tree.nodes.new("ShaderNodeSeparateXYZ")
    ramp = world.node_tree.nodes.new("ShaderNodeMapRange")
    ramp.inputs["From Min"].default_value, ramp.inputs["From Max"].default_value = -0.5, 0.8
    ramp.inputs["To Min"].default_value, ramp.inputs["To Max"].default_value = 0.35, 1.45
    world.node_tree.links.new(spot.outputs["Generated"], split.inputs[0])
    world.node_tree.links.new(split.outputs["Z"], ramp.inputs["Value"])
    world.node_tree.links.new(ramp.outputs[0], ground.inputs["Strength"])
    return scene


def place():
    known = bpy.data.materials.get("place")
    if known:
        return known
    material = bpy.data.materials.new("place")
    material.use_nodes = True
    tree = material.node_tree
    tree.nodes.clear()
    spot, glow, out = (tree.nodes.new(n) for n in ("ShaderNodeNewGeometry", "ShaderNodeEmission", "ShaderNodeOutputMaterial"))
    tree.links.new(spot.outputs["Position"], glow.inputs["Color"])
    tree.links.new(glow.outputs[0], out.inputs["Surface"])
    return material


def shoot(scene, thing, name, centre, width, tall, pixels, above=False):
    for other in scene.collection.objects:
        if other.type == "MESH":
            other.hide_render = other is not thing
    eye = bpy.data.cameras.new(name)
    eye.type = "ORTHO"
    eye.clip_end = 200
    eye.ortho_scale = max(width, tall)
    camera = bpy.data.objects.new(name, eye)
    scene.collection.objects.link(camera)
    if above:
        camera.location = (centre[0], centre[1], centre[2] + 40)
        camera.rotation_euler = (0, 0, -math.pi / 2)
    else:
        camera.location = (centre[0], centre[1] - 60, centre[2])
        camera.rotation_euler = (math.pi / 2, 0, 0)
    scene.camera = camera
    scene.render.resolution_x, scene.render.resolution_y = pixels
    scene.render.filepath = f"{WORK}/{name}.exr"
    bpy.ops.render.render(write_still=True)
    image = bpy.data.images.load(f"{WORK}/{name}.exr")
    data = np.empty(pixels[0] * pixels[1] * 4, np.float32)
    image.pixels.foreach_get(data)
    np.save(f"{WORK}/{name}.npy", data.reshape(pixels[1], pixels[0], 4))
    bpy.context.view_layer.material_override = place()
    samples, scene.cycles.samples = scene.cycles.samples, 1
    scene.render.image_settings.color_depth = "32"
    bpy.ops.render.render(write_still=True)
    image = bpy.data.images.load(f"{WORK}/{name}.exr", check_existing=False)
    image.pixels.foreach_get(data)
    np.save(f"{WORK}/{name}_place.npy", data.reshape(pixels[1], pixels[0], 4))
    scene.render.image_settings.color_depth = "16"
    bpy.context.view_layer.material_override, scene.cycles.samples = None, samples
    print("made", name, len(thing.data.polygons))


if __name__ == "__main__":
    scene = setup()
    bark = paint("bark", (0.085, 0.062, 0.048), (0.17, 0.135, 0.11), 0, 6)
    grey = paint("grey", (0.16, 0.145, 0.13), (0.30, 0.28, 0.26), 0, 6)
    spruce = paint("spruce", (0.030, 0.062, 0.030), (0.060, 0.105, 0.040), 0.22, 1.4)
    larch = paint("larch", (0.118, 0.150, 0.044), (0.190, 0.205, 0.062), 0.32, 1.4)
    grass = paint("grass", (0.11, 0.17, 0.035), (0.24, 0.27, 0.075), 0.35, 5)
    leaf = paint("leaf", (0.035, 0.085, 0.025), (0.075, 0.14, 0.035), 0.25, 5)
    fern = paint("fern", (0.075, 0.16, 0.03), (0.14, 0.235, 0.045), 0.35, 5)
    white, yellow, blue, pink = (paint(n, a, b, 0.3, 20) for n, a, b in [
        ("white", (0.70, 0.70, 0.66), (0.85, 0.85, 0.82)), ("yellow", (0.75, 0.48, 0.03), (0.85, 0.62, 0.06)),
        ("blue", (0.10, 0.11, 0.55), (0.20, 0.18, 0.72)), ("pink", (0.55, 0.05, 0.16), (0.72, 0.14, 0.26))])

    def wanted(name): return not ONLY or name in ONLY

    for name, seed, spread, kind, leafage, width, options in [
            ("spruce1", 3, 0.180, "spruce", spruce, 384, {}), ("spruce2", 8, 0.148, "spruce", spruce, 320, {}), ("spruce3", 21, 0.212, "spruce", spruce, 448, {}),
            ("larch1", 5, 0.190, "larch", larch, 416, {"thin": 0.9}), ("spruce4", 33, 0.128, "spruce", spruce, 272, {"thin": 0.7, "snapped": 0.86}),
            ("snag", 12, 0.095, "spruce", spruce, 208, {"density": 0, "thin": 0.62, "bare": 0.16, "snapped": 0.93})]:
        if wanted(name):
            tree = conifer(name, seed, 16.0, spread, kind, [grey if name == "snag" else bark, leafage], **options)
            tall = 16.4
            shoot(scene, tree, name, (0, 0, tall / 2 - 0.1), tall * width / 1024, tall, (width, 1024))
    for name, seed, kind, leafage in [("bough1", 1, "spruce", spruce), ("bough2", 2, "spruce", spruce), ("bough3", 4, "larch", larch)]:
        if wanted(name):
            bag = Bag()
            branch(bag, np.random.default_rng(seed), np.zeros(3), 0.0, 2.9, 0.0, 0.05, kind, 1.5, 0.35)
            shoot(scene, bag.make(name, [bark, leafage]), name, (1.5, 0, 0), 3.05, 3.05, (512, 512), above=True)
    for name, kind, skins, size in [("grass", "grass", [grass], 0.80), ("meadow", "meadow", [grass, white, yellow, blue], 0.80),
                                    ("rose", "rose", [bark, leaf, pink], 0.84), ("fern", "fern", [fern, fern], 1.16), ("mugo", "mugo", [bark, spruce], 2.36)]:
        if wanted(name):
            shoot(scene, tuft(name, 6, skins, kind), name, (0, 0, size / 2 - 0.02), size, size, (512, 512))
