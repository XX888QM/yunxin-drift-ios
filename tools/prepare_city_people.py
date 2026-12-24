import math
import os
import random
import sys

import bpy
import numpy as np

random.seed(41)
CELL_W, CELL_H, WIDE, TALL = 256, 512, 1.15, 2.30
SKIN = (0.50, 0.31, 0.22)


def start():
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
    scene.cycles.samples = 96
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 4
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "Standard"
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    world = bpy.data.worlds.new("Night")
    scene.world = world
    world.use_nodes = True
    for node in world.node_tree.nodes:
        if node.type == "BACKGROUND":
            node.inputs[0].default_value = (0.42, 0.50, 0.80, 1)
            node.inputs[1].default_value = 0.42
    camera = bpy.data.cameras.new("Eye")
    camera.type, camera.ortho_scale = "ORTHO", TALL
    eye = bpy.data.objects.new("Eye", camera)
    eye.location, eye.rotation_euler = (0, -8, TALL / 2 + 0.55), (math.radians(86.1), 0, 0)
    scene.collection.objects.link(eye)
    scene.camera = eye
    scene.render.resolution_x, scene.render.resolution_y = CELL_W, CELL_H
    for spot, color, energy, size in [((-2.6, 1.8, 2.6), (1.0, 0.10, 0.42), 150, 1.0), ((2.6, 1.8, 2.4), (0.10, 0.65, 1.0), 150, 1.0), ((0.4, -3.4, 2.7), (1.0, 0.70, 0.42), 62, 1.8), ((0.0, 0.6, 3.6), (0.75, 0.85, 1.0), 45, 1.2)]:
        light = bpy.data.lights.new("Lamp", "AREA")
        light.energy, light.color, light.size = energy, color, size
        item = bpy.data.objects.new("Lamp", light)
        item.location = spot
        gap = np.array((0, 0, 1.1)) - np.array(spot)
        item.rotation_euler = (math.atan2(math.hypot(gap[0], gap[1]), -gap[2]), 0, math.atan2(gap[1], gap[0]) - math.pi / 2)
        scene.collection.objects.link(item)
    return scene


MADE, PAINT = [], {}


def paint(color, rough=0.75, glow=0.0, clear=0.0):
    key = (color, rough, glow, clear)
    if key not in PAINT:
        material = bpy.data.materials.new("cloth")
        material.use_nodes = True
        body = next(n for n in material.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        body.inputs["Base Color"].default_value = (*color, 1)
        body.inputs["Roughness"].default_value = rough
        body.inputs["Emission Color"].default_value = (*color, 1)
        body.inputs["Emission Strength"].default_value = glow
        body.inputs["Transmission Weight"].default_value = clear
        PAINT[key] = material
    return PAINT[key]


def solid(points, faces, material, thick=0.0, round_=2):
    mesh = bpy.data.meshes.new("piece")
    mesh.from_pydata([tuple(p) for p in points], [], faces)
    mesh.materials.append(material)
    mesh.shade_smooth()
    item = bpy.data.objects.new("piece", mesh)
    bpy.context.scene.collection.objects.link(item)
    if round_:
        smooth = item.modifiers.new("smooth", "SUBSURF")
        smooth.levels = smooth.render_levels = round_
    MADE.append(item)
    return item


def tube(path, radii, material, sides=10, flat=1.0, close=True):
    path = [np.array(p, float) for p in path]
    points, faces = [], []
    for i, p in enumerate(path):
        way = path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]
        way /= max(1e-6, np.linalg.norm(way))
        hint = np.array([0, 1.0, 0]) if abs(way[1]) < 0.85 else np.array([1.0, 0, 0])
        u = np.cross(hint, way)
        u /= np.linalg.norm(u)
        v = np.cross(way, u)
        r = radii[i] if isinstance(radii[i], tuple) else (radii[i], radii[i] * flat)
        points += [p + u * math.cos(j / sides * math.tau) * r[0] + v * math.sin(j / sides * math.tau) * r[1] for j in range(sides)]
    for i in range(len(path) - 1):
        for j in range(sides):
            a, b = i * sides + j, i * sides + (j + 1) % sides
            faces.append((a, b, b + sides, a + sides))
    if close:
        faces += [tuple(range(sides - 1, -1, -1)), tuple(range((len(path) - 1) * sides, len(path) * sides))]
    return solid(points, faces, material)


def ball(centre, r, material):
    r = r if isinstance(r, tuple) else (r, r, r)
    points, faces, rings, sides = [], [], 7, 12
    for i in range(1, rings):
        a = i / rings * math.pi
        points += [(centre[0] + r[0] * math.sin(a) * math.cos(j / sides * math.tau), centre[1] + r[1] * math.sin(a) * math.sin(j / sides * math.tau), centre[2] + r[2] * math.cos(a)) for j in range(sides)]
    for i in range(rings - 2):
        for j in range(sides):
            a, b = i * sides + j, i * sides + (j + 1) % sides
            faces.append((a + sides, b + sides, b, a))
    faces += [tuple(range(sides)), tuple(range((rings - 1) * sides - 1, (rings - 2) * sides - 1, -1))]
    return solid(points, faces, material)


class Figure:
    def __init__(self, x=0.0, y=0.0, height=1.72, turn=0.0, coat=(0.05, 0.06, 0.09), trousers=(0.03, 0.035, 0.05), hair=(0.02, 0.016, 0.014), length=0.0, stride=0.0, sit=False, shoes=(0.02, 0.02, 0.022), skin=SKIN, hood=False, bob=False):
        self.x, self.y, self.k, self.turn = x, y, height / 1.75, turn
        self.coat, self.skin = paint(coat, 0.62), paint(skin, 0.55)
        legs, shoe, mane = paint(trousers, 0.8), paint(shoes, 0.35), paint(hair, 0.45)
        hip = 0.52 if sit else 0.92
        self.hip = hip
        for side in (-1, 1):
            step = side * stride
            if sit:
                knee, foot = (side * 0.13, -0.42, hip + 0.02), (side * 0.14, -0.38, 0.06)
                tube([self.at(side * 0.08, 0.12, hip), self.at(side * 0.09, -0.06, hip), self.at(*knee), self.at(knee[0], knee[1] - 0.01, hip - 0.12), self.at(*foot)], [0.10, 0.10, 0.078, 0.064, 0.046], legs)
                foot = (foot[0], foot[1] - 0.05, 0.04)
            else:
                foot = (side * 0.10, -step * 0.9, 0.08 + max(0, -step) * 0.35)
                tube([self.at(side * 0.075, 0, hip + 0.10), self.at(side * 0.085, -step * 0.05, hip - 0.12), self.at(side * 0.10, -step * 0.42 - abs(step) * 0.12, hip * 0.54), self.at(*foot)], [0.095, 0.095, 0.068, 0.047], legs)
            tube([self.at(foot[0], foot[1] + 0.06, foot[2] - 0.03), self.at(foot[0], foot[1] - 0.06, foot[2] - 0.03), self.at(foot[0] + side * 0.012, foot[1] - 0.17, foot[2] - 0.045)], [0.045, 0.050, 0.036], shoe)
        ball(self.at(0, 0.0 if not sit else 0.02, hip + 0.02), (0.150 * self.k, 0.115 * self.k, 0.135 * self.k), legs)
        low = hip - length - 0.09
        ring = [(low, 0.165 + length * 0.22), (hip - length * 0.4, 0.165 + length * 0.05), (hip + 0.16, 0.152), (hip + 0.36, 0.178), (hip + 0.50, 0.190), (hip + 0.565, 0.115), (hip + 0.60, 0.062)]
        tube([self.at(0, 0, z) for z, _ in ring], [(r, r * 0.68) for _, r in ring], self.coat, sides=14)
        tube([self.at(0, 0, hip + 0.48), self.at(0, -0.006, hip + 0.60), self.at(0, -0.012, hip + 0.76)], [0.058, 0.056, 0.054], self.skin)
        head = hip + 0.775
        ball(self.at(0, -0.018, head), (0.080 * self.k, 0.096 * self.k, 0.118 * self.k), self.skin)
        if hood:
            ball(self.at(0, 0.022, head + 0.012), (0.112 * self.k, 0.115 * self.k, 0.142 * self.k), self.coat)
            tube([self.at(0, 0.02, hip + 0.54), self.at(0, 0.02, hip + 0.66)], [0.13, 0.10], self.coat)
        else:
            ball(self.at(0, 0.016, head + 0.034), (0.094 * self.k, 0.102 * self.k, 0.110 * self.k), mane)
            if bob:
                tube([self.at(0, 0.045, head + 0.04), self.at(0, 0.062, head - 0.10), self.at(0, 0.070, head - 0.24)], [(0.092, 0.060), (0.098, 0.055), (0.070, 0.030)], mane)
        self.head = head

    def at(self, x, y, z):
        c, s = math.cos(self.turn), math.sin(self.turn)
        x, y = x * self.k, y * self.k
        return (self.x + x * c - y * s, self.y + x * s + y * c, z * self.k)

    def arm(self, side, elbow, hand, sleeve=None):
        top = self.hip + 0.50
        tube([self.at(side * 0.165, 0, top), self.at(side * 0.215, 0.005, top - 0.08), self.at(*elbow), self.at(*hand)], [0.066, 0.064, 0.052, 0.040], sleeve or self.coat)
        ball(self.at(hand[0], hand[1] - 0.02, hand[2] - 0.01), 0.042 * self.k, self.skin)

    def relaxed(self, side, swing=0.0):
        self.arm(side, (side * 0.25, 0.03 + swing * 0.4, self.hip + 0.20), (side * 0.235, -0.05 + swing, self.hip - 0.06))

    def pocket(self, side):
        self.arm(side, (side * 0.285, 0.05, self.hip + 0.20), (side * 0.19, -0.09, self.hip + 0.03))

    def umbrella(self, side, tone, tilt=0.10, wide=0.50):
        hand = (side * 0.16, -0.20, self.hip + 0.34)
        self.arm(side, (side * 0.27, -0.06, self.hip + 0.20), hand)
        base, top = np.array(self.at(*hand)), np.array(self.at(side * 0.06 + tilt * 0.4, -0.08, self.head + 0.42))
        tube([base - (0, 0, 0.10), top + (0, 0, 0.05)], [0.011, 0.009], paint((0.35, 0.35, 0.37), 0.3), sides=6)
        points, faces, ribs, rings = [tuple(top)], [], 16, 4
        for i in range(1, rings + 1):
            a = i / rings * math.radians(68)
            for j in range(ribs):
                q, b = wide * math.sin(a) / math.sin(math.radians(68)), j / ribs * math.tau
                q *= 1 - (0.055 if j % 2 and i == rings else 0.0)
                points.append((top[0] + math.cos(b) * q + tilt * (math.cos(a) - 1) * 0.4, top[1] + math.sin(b) * q, top[2] - wide * 0.62 * (1 - math.cos(a)) / (1 - math.cos(math.radians(68)))))
        for j in range(ribs):
            faces.append((0, 1 + j, 1 + (j + 1) % ribs))
        for i in range(rings - 1):
            for j in range(ribs):
                a, b = 1 + i * ribs + j, 1 + i * ribs + (j + 1) % ribs
                faces.append((a, a + ribs, b + ribs, b))
        clear = tone is None
        solid(points, faces, paint((0.75, 0.85, 0.92), 0.12, 0.0, 0.82) if clear else paint(tone, 0.32), round_=1)
        for j in range(0, ribs, 2):
            tube([np.array(points[1 + i * ribs + j]) + (0, 0, 0.004) for i in range(rings)], [0.005] * rings, paint((0.25, 0.25, 0.27), 0.3), sides=4)

    def phone(self, tone=(0.55, 0.80, 1.0)):
        self.arm(1, (0.25, -0.02, self.hip + 0.20), (0.07, -0.25, self.hip + 0.40))
        a = [self.at(0.03, -0.29, self.hip + 0.40), self.at(0.10, -0.29, self.hip + 0.40), self.at(0.10, -0.25, self.hip + 0.54), self.at(0.03, -0.25, self.hip + 0.54)]
        solid(a, [(0, 1, 2, 3)], paint(tone, 0.4, 6.0), round_=0)
        light = bpy.data.lights.new("Screen", "POINT")
        light.energy, light.color, light.shadow_soft_size = 2.2, tone, 0.05
        item = bpy.data.objects.new("Screen", light)
        item.location = self.at(0.065, -0.22, self.hip + 0.52)
        bpy.context.scene.collection.objects.link(item)
        MADE.append(item)

    def bag(self, side, tone):
        hand = self.at(side * 0.235, -0.05, self.hip - 0.10)
        tube([(hand[0], hand[1], hand[2]), (hand[0], hand[1], hand[2] - 0.12), (hand[0], hand[1], hand[2] - 0.36)], [(0.03, 0.02), (0.11, 0.05), (0.12, 0.06)], paint(tone, 0.6), sides=8)

    def pack(self, tone):
        tube([self.at(0, 0.17, self.hip + 0.06), self.at(0, 0.20, self.hip + 0.24), self.at(0, 0.16, self.hip + 0.50)], [(0.14, 0.08), (0.155, 0.10), (0.11, 0.06)], paint(tone, 0.6), sides=10)

    def stool(self, tone=(0.45, 0.04, 0.03)):
        tube([self.at(0, 0.02, 0.0), self.at(0, 0.02, 0.02), self.at(0, 0.02, self.hip - 0.10), self.at(0, 0.02, self.hip - 0.07)], [0.17, 0.17, 0.145, 0.145], paint(tone, 0.4), sides=10)


def pose(index):
    if index == 0:
        f = Figure(coat=(0.045, 0.055, 0.085), length=0.30, stride=0.20)
        f.umbrella(1, (0.02, 0.022, 0.03), 0.06)
        f.relaxed(-1, 0.10)
    elif index == 1:
        f = Figure(height=1.64, coat=(0.36, 0.05, 0.04), length=0.42, trousers=(0.02, 0.02, 0.025), stride=-0.16, bob=True)
        f.umbrella(-1, None, -0.06)
        f.relaxed(1, -0.05)
        f.bag(1, (0.40, 0.26, 0.12))
    elif index == 2:
        a = Figure(x=-0.17, height=1.74, coat=(0.05, 0.05, 0.055), length=0.12, stride=0.15)
        b = Figure(x=0.19, y=0.03, height=1.60, coat=(0.50, 0.44, 0.34), length=0.34, stride=-0.13, bob=True)
        a.umbrella(1, (0.46, 0.05, 0.05), 0.0, 0.56)
        a.relaxed(-1, 0.06)
        b.relaxed(1, 0.05)
        b.pocket(-1)
    elif index == 3:
        f = Figure(turn=0.55, coat=(0.10, 0.13, 0.10), length=0.05)
        f.phone()
        f.pocket(-1)
    elif index == 4:
        f = Figure(height=1.63, turn=-0.5, coat=(0.52, 0.30, 0.05), length=0.10, trousers=(0.05, 0.07, 0.13), bob=True)
        f.phone((0.85, 0.75, 1.0))
        f.relaxed(-1)
    elif index == 5:
        f = Figure(turn=math.pi, coat=(0.05, 0.10, 0.16), hood=True, stride=0.18)
        f.pack((0.55, 0.16, 0.03))
        f.relaxed(1, 0.10)
        f.relaxed(-1, -0.12)
    elif index in (6, 7):
        side = 1 if index == 6 else -1
        f = Figure(turn=side * 1.15, sit=True, coat=[(0.30, 0.06, 0.05), (0.07, 0.10, 0.16)][index - 6], height=1.72, hair=(0.03, 0.02, 0.018))
        f.stool([(0.05, 0.20, 0.42), (0.45, 0.04, 0.03)][index - 6])
        for s in (-1, 1):
            f.arm(s, (s * 0.24, -0.12, f.hip + 0.22), (s * 0.12, -0.34, f.hip + 0.30))
    elif index == 8:
        f = Figure(coat=(0.62, 0.60, 0.56), length=0.05, trousers=(0.06, 0.06, 0.07), height=1.70)
        tube([f.at(0, -0.075, f.hip - 0.25), f.at(0, -0.10, f.hip + 0.10), f.at(0, -0.085, f.hip + 0.40)], [(0.17, 0.09), (0.155, 0.085), (0.10, 0.07)], paint((0.42, 0.04, 0.03), 0.8), sides=12)
        tube([f.at(0, 0.0, f.head + 0.07), f.at(0, 0.0, f.head + 0.12), f.at(0, 0.02, f.head + 0.20)], [0.10, 0.108, 0.098], paint((0.70, 0.68, 0.64), 0.8))
        for s in (-1, 1):
            f.arm(s, (s * 0.27, -0.08, f.hip + 0.22), (s * 0.15, -0.30, f.hip + 0.16))
    elif index == 9:
        f = Figure(height=1.62, coat=(0.10, 0.045, 0.11), length=0.46, trousers=(0.03, 0.03, 0.035), bob=True, turn=0.25)
        f.relaxed(-1)
        f.relaxed(1)
        f.bag(-1, (0.60, 0.58, 0.52))
        f.bag(1, (0.48, 0.08, 0.06))
    elif index == 10:
        f = Figure(height=1.80, coat=(0.028, 0.028, 0.032), turn=-0.35, trousers=(0.07, 0.09, 0.15))
        f.pocket(1)
        f.pocket(-1)
    elif index == 11:
        f = Figure(coat=(0.64, 0.26, 0.02), turn=0.4, trousers=(0.03, 0.03, 0.035))
        ball(f.at(0, 0.0, f.head + 0.02), (0.125, 0.135, 0.145), paint((0.62, 0.22, 0.02), 0.25))
        ball(f.at(0, -0.07, f.head + 0.0), (0.085, 0.075, 0.065), paint((0.02, 0.025, 0.03), 0.1))
        for s in (-1, 1):
            f.arm(s, (s * 0.27, -0.05, f.hip + 0.18), (s * 0.19, -0.28, f.hip + 0.12))
        a, b = f.at(-0.22, -0.46, f.hip + 0.02), f.at(0.22, -0.24, f.hip + 0.34)
        lo, hi = np.minimum(a, b), np.maximum(a, b)
        p = [(x, y, z) for z in (lo[2], hi[2]) for x, y in ((lo[0], lo[1]), (hi[0], lo[1]), (hi[0], hi[1]), (lo[0], hi[1]))]
        solid(p, [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7), (3, 2, 1, 0)], paint((0.60, 0.24, 0.02), 0.6), round_=0).data.shade_flat()
    elif index == 12:
        a = Figure(x=-0.14, height=1.66, coat=(0.06, 0.16, 0.18), length=0.30, stride=0.12, bob=True)
        b = Figure(x=0.27, y=-0.05, height=1.12, coat=(0.66, 0.46, 0.04), length=0.14, stride=-0.10, hood=True)
        a.umbrella(-1, (0.05, 0.22, 0.30), 0.05, 0.52)
        a.relaxed(1, -0.04)
        b.relaxed(-1)
        b.relaxed(1)
    elif index == 13:
        f = Figure(height=1.66, turn=1.45, coat=(0.44, 0.36, 0.27), length=0.44, stride=0.26, bob=True, trousers=(0.02, 0.02, 0.025))
        f.relaxed(-1, 0.16)
        f.relaxed(1, -0.18)
    elif index == 14:
        f = Figure(turn=-1.35, coat=(0.035, 0.045, 0.07), length=0.26, stride=0.28)
        f.umbrella(1, (0.02, 0.10, 0.11), 0.0)
        f.relaxed(-1, 0.16)
    else:
        a = Figure(x=-0.25, height=1.76, turn=0.95, coat=(0.09, 0.09, 0.10))
        b = Figure(x=0.26, height=1.67, turn=-0.95, coat=(0.30, 0.10, 0.16), length=0.12, bob=True)
        a.pocket(1)
        a.arm(-1, (-0.26, -0.10, a.hip + 0.24), (-0.14, -0.30, a.hip + 0.34))
        b.relaxed(1)
        b.pocket(-1)


def main():
    out = sys.argv[sys.argv.index("--") + 1]
    scene = start()
    sheet = np.zeros((CELL_H * 2, CELL_W * 8, 4), np.float32)
    for index in range(16):
        pose(index)
        path = os.path.join(os.path.dirname(out), "figure.png")
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        for item in MADE:
            bpy.data.objects.remove(item, do_unlink=True)
        MADE.clear()
        image = bpy.data.images.load(path)
        image.colorspace_settings.name = "Non-Color"
        data = np.array(image.pixels[:], np.float32).reshape(CELL_H, CELL_W, 4)[::-1]
        bpy.data.images.remove(image)
        os.remove(path)
        color, alpha = data[..., :3].copy(), data[..., 3]
        known = alpha > 0.5
        for _ in range(24):
            total, weight = np.zeros_like(color), np.zeros(alpha.shape, np.float32)
            for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
                near = np.roll(known, (dy, dx), (0, 1))
                total += np.roll(color, (dy, dx), (0, 1)) * near[..., None]
                weight += near
            grow = ~known & (weight > 0)
            color[grow] = total[grow] / weight[grow][:, None]
            known |= grow
        row, column = index // 8, index % 8
        sheet[row * CELL_H:(row + 1) * CELL_H, column * CELL_W:(column + 1) * CELL_W] = np.concatenate([color, alpha[..., None]], 2)
    image = bpy.data.images.new("people", sheet.shape[1], sheet.shape[0], alpha=True)
    image.colorspace_settings.name = "Non-Color"
    image.alpha_mode = "STRAIGHT"
    image.pixels.foreach_set(sheet[::-1].ravel())
    image.filepath_raw, image.file_format = out, "PNG"
    image.save()


main()
