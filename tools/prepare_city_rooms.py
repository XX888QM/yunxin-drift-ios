import math
import os
import random
import sys

import bpy
import numpy as np

random.seed(77)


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
    scene.cycles.samples = 128
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 6
    scene.view_settings.view_transform = "Standard"
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.world = bpy.data.worlds.new("Dark")
    camera = bpy.data.cameras.new("Eye")
    eye = bpy.data.objects.new("Eye", camera)
    scene.collection.objects.link(eye)
    scene.camera = eye
    return scene, camera, eye


class Room:
    def __init__(self, scene, wide, tall, deep):
        self.scene, self.w, self.h, self.d = scene, wide, tall, deep
        self.made, self.paints = [], {}

    def paint(self, color, glow=0.0, rough=0.7, metal=0.0):
        key = (color, glow, rough, metal)
        if key not in self.paints:
            material = bpy.data.materials.new("paint")
            material.use_nodes = True
            body = next(n for n in material.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
            body.inputs["Base Color"].default_value = (*color, 1)
            body.inputs["Roughness"].default_value = rough
            body.inputs["Metallic"].default_value = metal
            body.inputs["Emission Color"].default_value = (*color, 1)
            body.inputs["Emission Strength"].default_value = glow
            self.paints[key] = material
        return self.paints[key]

    def mesh(self, points, faces, material, smooth=False):
        data = bpy.data.meshes.new("piece")
        data.from_pydata(points, [], faces)
        data.materials.append(material)
        if smooth:
            data.shade_smooth()
        item = bpy.data.objects.new("piece", data)
        self.scene.collection.objects.link(item)
        self.made.append(item)

    def box(self, x0, y0, z0, x1, y1, z1, color, **k):
        p = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0), (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]
        self.mesh(p, [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7), (3, 2, 1, 0)], self.paint(color, **k))

    def ball(self, x, y, z, r, color, squash=1.0, **k):
        points, faces, rings, sides = [], [], 10, 16
        for i in range(rings + 1):
            for j in range(sides):
                a, b = i / rings * math.pi, j / sides * math.tau
                points.append((x + r * math.sin(a) * math.cos(b), y + r * math.sin(a) * math.sin(b), z + r * squash * math.cos(a)))
        for i in range(rings):
            for j in range(sides):
                a, b = i * sides + j, i * sides + (j + 1) % sides
                faces.append((a, b, b + sides, a + sides))
        self.mesh(points, faces, self.paint(color, **k), smooth=True)

    def shell(self, wall, floor, ceiling, back=None):
        w, h, d = self.w / 2, self.h, self.d
        self.mesh([(-w, 0, 0), (w, 0, 0), (w, d, 0), (-w, d, 0)], [(0, 1, 2, 3)], self.paint(floor, rough=0.35))
        self.mesh([(-w, 0, h), (w, 0, h), (w, d, h), (-w, d, h)], [(3, 2, 1, 0)], self.paint(ceiling))
        self.mesh([(-w, 0, 0), (-w, d, 0), (-w, d, h), (-w, 0, h)], [(0, 1, 2, 3)], self.paint(wall))
        self.mesh([(w, 0, 0), (w, d, 0), (w, d, h), (w, 0, h)], [(3, 2, 1, 0)], self.paint(wall))
        self.mesh([(-w, d, 0), (w, d, 0), (w, d, h), (-w, d, h)], [(0, 1, 2, 3)], self.paint(back or wall))
        self.box(-w, d - 0.03, 0, w, d, 0.1, tuple(c * 0.5 for c in wall))

    def lamp(self, x, y, z, power, color=(1, 0.9, 0.75), size=0.5, wide=None):
        light = bpy.data.lights.new("Lamp", "AREA")
        light.energy, light.color, light.shape = power, color, "RECTANGLE"
        light.size, light.size_y = wide or size, size
        item = bpy.data.objects.new("Lamp", light)
        item.location = (x, y, z)
        self.scene.collection.objects.link(item)
        self.made.append(item)

    def shelf(self, x0, x1, y, z0, z1, rows, colors, deep=0.35, frame=(0.5, 0.5, 0.48), glow=0.0):
        self.box(x0, y - 0.02, z0, x1, y, z1, tuple(c * 0.55 for c in frame))
        for row in range(rows + 1):
            z = z0 + (z1 - z0) * row / rows
            self.box(x0, y - deep, z - 0.015, x1, y, z + 0.015, frame)
            if row == rows:
                continue
            x, tall = x0 + 0.03, (z1 - z0) / rows
            while x < x1 - 0.08:
                step = random.uniform(0.07, 0.16)
                self.box(x, y - deep + random.uniform(0, 0.06), z + 0.015, min(x + step * 0.92, x1 - 0.02), y - 0.05, z + tall * random.uniform(0.45, 0.85), random.choice(colors), glow=glow)
                x += step

    def limb(self, a, b, r0, r1, color, sides=12, **k):
        a, b = np.array(a, float), np.array(b, float)
        way = (b - a) / max(1e-6, np.linalg.norm(b - a))
        hint = np.array([0, 1, 0]) if abs(way[1]) < 0.9 else np.array([1, 0, 0])
        u = np.cross(hint, way)
        u /= np.linalg.norm(u)
        v = np.cross(way, u)
        points, faces, rings = [], [], []
        for t in range(5):
            angle = t / 4 * math.pi / 2
            rings.append((a - way * r0 * math.cos(angle), r0 * math.sin(angle)))
        for t in range(5):
            angle = t / 4 * math.pi / 2
            rings.append((b + way * r1 * math.sin(angle), r1 * math.cos(angle)))
        for centre, r in rings:
            points += [tuple(centre + (u * math.cos(j / sides * math.tau) + v * math.sin(j / sides * math.tau)) * r) for j in range(sides)]
        for i in range(len(rings) - 1):
            for j in range(sides):
                p, q = i * sides + j, i * sides + (j + 1) % sides
                faces.append((p, q, q + sides, p + sides))
        self.mesh(points, faces, self.paint(color, **k), smooth=True)

    def person(self, x, y, shirt, z=0.0, sit=False, hair=(0.03, 0.025, 0.02), trousers=(0.04, 0.05, 0.08), lean=0.0):
        hip = z + (0.52 if sit else 0.86)
        skin, sway = (0.50, 0.32, 0.23), random.uniform(-0.03, 0.03)
        for side in (-1, 1):
            if sit:
                self.limb((x + side * 0.09, y, hip), (x + side * 0.12, y - 0.34, hip - 0.02), 0.085, 0.065, trousers)
                self.limb((x + side * 0.12, y - 0.34, hip - 0.04), (x + side * 0.12, y - 0.32, z + 0.10), 0.062, 0.045, trousers)
            else:
                self.limb((x + side * 0.085, y, hip), (x + side * 0.10, y + side * 0.04, z + 0.10), 0.085, 0.048, trousers)
            self.limb((x + side * 0.20, y, hip + 0.52), (x + side * 0.26, y - 0.05, hip + 0.24), 0.058, 0.048, shirt)
            self.limb((x + side * 0.26, y - 0.05, hip + 0.24), (x + side * 0.17, y - 0.24, hip + 0.16 + random.uniform(0, 0.12)), 0.045, 0.036, shirt)
            self.ball(x + side * 0.16, y - 0.27, hip + 0.18, 0.042, skin)
        self.limb((x, y, hip + 0.02), (x + sway, y - lean, hip + 0.48), 0.155, 0.135, shirt)
        self.limb((x - 0.15 + sway, y - lean, hip + 0.53), (x + 0.15 + sway, y - lean, hip + 0.53), 0.075, 0.075, shirt)
        self.limb((x + sway, y - lean, hip + 0.56), (x + sway, y - lean, hip + 0.68), 0.050, 0.048, skin)
        self.ball(x + sway, y - lean - 0.01, hip + 0.78, 0.098, skin, squash=1.22)
        self.ball(x + sway, y - lean + 0.02, hip + 0.82, 0.108, hair, squash=1.05)

    def leaf(self, base, angle, rise, long, wide, color):
        points, faces, steps = [], [], 7
        dx, dy = math.cos(angle), math.sin(angle)
        for i in range(steps + 1):
            t = i / steps
            out, up = long * t, rise * math.sin(t * 2.1) - long * 0.45 * t * t
            half = wide * math.sin(math.pi * min(1, t * 0.93 + 0.05)) * 0.5
            cx, cy, cz = base[0] + dx * out, base[1] + dy * out, base[2] + up
            points += [(cx - dy * half, cy + dx * half, cz + half * 0.35), (cx, cy, cz), (cx + dy * half, cy - dx * half, cz + half * 0.35)]
        for i in range(steps):
            for j in range(2):
                a = i * 3 + j
                faces.append((a, a + 1, a + 4, a + 3))
        self.mesh(points, faces, self.paint(color, rough=0.45), smooth=True)

    def plant(self, x, y, size, pot=(0.10, 0.09, 0.085)):
        self.limb((x, y, 0.05 * size), (x, y, 0.34 * size), 0.13 * size, 0.17 * size, pot, sides=20, rough=0.3)
        for i in range(22):
            t = i / 22
            self.leaf((x, y, (0.42 + 0.30 * t) * size), i * 2.4, (0.30 + 0.45 * t) * size, random.uniform(0.38, 0.62) * size * (1.1 - 0.45 * t), 0.15 * size, (0.02 + 0.02 * t, 0.075 + 0.06 * random.random(), 0.03))

    def curtains(self, color, cover, glow=0.0):
        w, steps = self.w / 2, 40
        for side in (-1, 1):
            width = self.w * cover / 2
            points, faces = [], []
            for i in range(steps + 1):
                x = side * (w - width * i / steps)
                y = 0.12 + 0.045 * math.sin(i * 1.5)
                points += [(x, y, 0.02), (x, y, self.h - 0.12)]
            for i in range(steps):
                faces.append((i * 2, i * 2 + 2, i * 2 + 3, i * 2 + 1))
            material = self.paint(color, glow)
            self.mesh(points, faces, material, smooth=True)

    def screen(self, x0, y, z0, x1, z1, color, glow=2.0):
        self.box(x0 - 0.02, y, z0 - 0.02, x1 + 0.02, y + 0.03, z1 + 0.02, (0.01, 0.01, 0.01))
        self.box(x0, y - 0.004, z0, x1, y, z1, color, glow=glow)

    def clear(self):
        for item in self.made:
            bpy.data.objects.remove(item, do_unlink=True)


WARM, COOL, DAY = (1.0, 0.72, 0.42), (0.82, 0.92, 1.0), (1.0, 0.9, 0.76)


def office(r, k):
    wall = [(0.62, 0.62, 0.60), (0.55, 0.57, 0.60), (0.66, 0.62, 0.55), (0.60, 0.60, 0.58)][k]
    r.shell(wall, [(0.10, 0.11, 0.13), (0.30, 0.28, 0.24), (0.16, 0.12, 0.08), (0.12, 0.14, 0.13)][k], (0.75, 0.75, 0.74))
    tint = [COOL, COOL, DAY, (0.92, 0.97, 1.0)][k]
    for y in (1.2, 2.8, 4.2):
        for x in (-0.85, 0.85):
            r.box(x - 0.55, y - 0.12, r.h - 0.02, x + 0.55, y + 0.12, r.h - 0.005, tint, glow=4.0)
            r.lamp(x, y, r.h - 0.05, 16, tint, 0.24, 1.1)
    if k == 3:
        r.box(-1.0, 1.6, 0.72, 1.0, 3.8, 0.76, (0.18, 0.10, 0.05), rough=0.3)
        for x in (-1.2, 1.2):
            for y in (1.9, 2.7, 3.5):
                r.box(x - 0.2, y - 0.22, 0.4, x + 0.2, y + 0.22, 0.48, (0.04, 0.04, 0.05))
                r.box(x * 1.16 - 0.03, y - 0.2, 0.45, x * 1.16 + 0.03, y + 0.2, 0.98, (0.04, 0.04, 0.05))
        r.screen(-0.75, r.d - 0.06, 1.1, 0.75, 1.95, (0.15, 0.45, 0.9), 1.6)
        r.person(-1.2, 2.7, (0.5, 0.5, 0.52), sit=True)
        r.person(1.2, 3.5, (0.1, 0.13, 0.22), sit=True)
        return
    for y in (1.4, 3.0):
        for x in (-0.95, 0.75):
            r.box(x - 0.6, y - 0.32, 0.70, x + 0.6, y + 0.32, 0.74, (0.62, 0.58, 0.52), rough=0.4)
            r.box(x - 0.58, y - 0.28, 0, x - 0.54, y + 0.28, 0.70, (0.3, 0.3, 0.32))
            r.box(x + 0.54, y - 0.28, 0, x + 0.58, y + 0.28, 0.70, (0.3, 0.3, 0.32))
            r.box(x - 0.62, y + 0.33, 0.4, x + 0.62, y + 0.37, 1.15, [(0.12, 0.25, 0.4), (0.4, 0.4, 0.4), (0.35, 0.16, 0.08), (0, 0, 0)][k])
            r.screen(x - 0.28, y + 0.1, 0.92, x + 0.24, 1.24, (0.45, 0.65, 0.95), 1.4)
            r.box(x - 0.24, y - 0.62, 0.42, x + 0.2, y - 0.56, 1.0, (0.03, 0.03, 0.035))
            if random.random() < 0.5:
                r.person(x, y - 0.42, random.choice([(0.55, 0.55, 0.57), (0.12, 0.2, 0.35), (0.45, 0.12, 0.1)]), sit=True)
    r.shelf(-1.2, 1.2, r.d - 0.02, 0.0, 2.0, 5, [(0.5, 0.1, 0.08), (0.08, 0.2, 0.4), (0.7, 0.68, 0.6), (0.1, 0.1, 0.1), (0.15, 0.35, 0.2)])
    if k == 2:
        r.plant(1.2, 0.8, 1.2)


def flat(r, k):
    walls = [(0.62, 0.52, 0.38), (0.36, 0.45, 0.45), (0.62, 0.58, 0.52), (0.50, 0.30, 0.25), (0.55, 0.55, 0.50), (0.42, 0.42, 0.55)]
    r.shell(walls[k], (0.22, 0.12, 0.06), (0.72, 0.70, 0.66))
    tint = [WARM, WARM, DAY, WARM, COOL, WARM][k]
    if k in (0, 3):
        r.ball(0, 2.4, r.h - 0.55, 0.24, (1.0, 0.78, 0.5), squash=0.7, glow=5.0)
        r.box(-0.005, 2.395, r.h - 0.4, 0.005, 2.405, r.h, (0.05, 0.05, 0.05))
        r.lamp(0, 2.4, r.h - 0.75, 60, tint, 0.5)
        r.lamp(0, 2.4, r.h - 0.3, 12, tint, 0.4)
        r.box(-1.0, 3.4, 0, 1.0, 4.1, 0.42, (0.10, 0.16, 0.15) if k == 0 else (0.35, 0.09, 0.05), rough=0.9)
        r.box(-1.0, 4.0, 0.3, 1.0, 4.25, 0.88, (0.09, 0.14, 0.13) if k == 0 else (0.32, 0.08, 0.045), rough=0.9)
        r.box(-0.5, 2.1, 0.36, 0.5, 2.7, 0.40, (0.25, 0.14, 0.06), rough=0.3)
        for x, c in [(-0.62, (0.6, 0.2, 0.05)), (0, (0.45, 0.32, 0.08)), (0.62, (0.6, 0.55, 0.45))]:
            r.box(x - 0.24, r.d - 0.05, 1.3, x + 0.24, r.d - 0.02, 1.95, (0.06, 0.05, 0.04))
            r.box(x - 0.21, r.d - 0.055, 1.33, x + 0.21, r.d - 0.05, 1.92, c)
        r.plant(1.2, 4.0, 1.1)
        r.person(-0.45, 3.5, (0.5, 0.45, 0.38), sit=True)
    elif k == 1:
        r.box(-0.05 - 1.0, 4.1, 0.2, 1.05, 4.9, 0.6, (0.08, 0.06, 0.05))
        r.screen(-0.85, r.d - 0.08, 1.0, 0.85, 1.95, (0.25, 0.5, 1.0), 3.0)
        r.lamp(0, r.d - 0.3, 1.4, 14, (0.4, 0.65, 1.0), 0.8, 1.6)
        r.box(-0.9, 1.2, 0, 0.9, 2.0, 0.44, (0.25, 0.25, 0.27), rough=0.9)
        r.box(-0.9, 1.1, 0.3, 0.9, 1.3, 0.85, (0.23, 0.23, 0.25), rough=0.9)
        r.person(0.4, 1.7, (0.2, 0.2, 0.22), sit=True)
        r.box(1.15, 3.2, 0.8, 1.35, 3.4, 1.15, (1.0, 0.65, 0.35), glow=4.0)
        r.lamp(1.2, 3.2, 1.3, 14, WARM, 0.3)
    elif k == 2:
        r.box(-1.6, 3.9, 0, 1.6, 4.45, 0.88, (0.62, 0.62, 0.60))
        r.box(-1.6, 3.85, 0.88, 1.6, 4.5, 0.92, (0.12, 0.11, 0.11), rough=0.2)
        r.box(-1.6, 4.15, 1.45, -0.1, 4.5, 2.15, (0.60, 0.60, 0.58))
        r.box(0.5, 4.15, 1.45, 1.6, 4.5, 2.15, (0.60, 0.60, 0.58))
        r.box(-0.05, 4.2, 1.5, 0.45, 4.5, 2.8, (0.5, 0.5, 0.52), metal=0.8, rough=0.3)
        r.box(-1.5, 4.14, 1.42, 1.5, 4.17, 1.45, DAY, glow=5.0)
        r.lamp(0, 2.2, r.h - 0.05, 75, tint, 0.6)
        r.box(-0.6, 1.8, 0.70, 0.6, 2.6, 0.74, (0.42, 0.26, 0.12), rough=0.4)
        for x in (-0.55, 0.55):
            r.box(x - 0.03, 1.85, 0, x + 0.03, 1.9, 0.7, (0.3, 0.18, 0.08))
        r.person(-0.7, 3.3, (0.6, 0.15, 0.12))
    elif k == 4:
        r.lamp(0, 2.4, r.h - 0.05, 85, tint, 1.0)
        r.box(-0.5, 2.3, r.h - 0.05, 0.5, 2.5, r.h - 0.02, COOL, glow=5.0)
        r.shelf(-1.55, -0.2, r.d - 0.02, 0, 2.2, 6, [(0.5, 0.1, 0.08), (0.08, 0.2, 0.4), (0.7, 0.68, 0.6), (0.55, 0.4, 0.1), (0.15, 0.35, 0.2)])
        r.box(0.1, 3.0, 0.2, 1.5, 4.8, 0.55, (0.55, 0.55, 0.6), rough=0.9)
        r.box(0.1, 4.6, 0.5, 1.5, 4.8, 0.95, (0.3, 0.18, 0.1))
    else:
        r.box(-0.9, 2.6, 0.2, 0.9, 4.7, 0.6, (0.42, 0.40, 0.5), rough=0.9)
        r.box(-0.9, 4.65, 0.2, 0.9, 4.8, 1.2, (0.16, 0.10, 0.07))
        for x in (-1.2, 1.2):
            r.box(x - 0.2, 4.4, 0, x + 0.2, 4.8, 0.5, (0.2, 0.12, 0.07))
            r.ball(x, 4.6, 0.80, 0.15, (1.0, 0.7, 0.4), squash=0.8, glow=6.0)
            r.lamp(x, 4.4, 1.0, 18, WARM, 0.3)
        r.lamp(0, 2.0, r.h - 0.1, 10, WARM, 0.5)


def veiled(r, k):
    r.shell((0.6, 0.5, 0.4), (0.2, 0.12, 0.06), (0.7, 0.68, 0.64))
    tint = [WARM, (1.0, 0.80, 0.55), (0.75, 0.88, 1.0), (1.0, 0.6, 0.45)][k]
    r.lamp(0, 2.2, r.h - 0.1, 60, tint, 0.8)
    r.box(-1.2, 4.2, 0, 1.2, 4.9, 0.9, (0.2, 0.13, 0.08))
    tone = [(0.72, 0.48, 0.26), (0.75, 0.70, 0.60), (0.45, 0.55, 0.65), (0.62, 0.22, 0.17)][k]
    r.curtains(tone, [1.0, 0.72, 1.0, 0.86][k], glow=[0.55, 0.42, 0.40, 0.5][k])


def stairs(r, k):
    r.shell((0.45, 0.47, 0.44), (0.2, 0.2, 0.2), (0.6, 0.6, 0.58))
    r.box(-0.5, 2.0, r.h - 0.05, 0.5, 2.12, r.h - 0.01, COOL, glow=7.0)
    r.lamp(0, 2.0, r.h - 0.08, 45, (0.85, 1.0, 0.92), 0.3, 1.2)
    for i in range(10):
        r.box(-1.5, 1.6 + i * 0.28, i * 0.17, 0.0, 1.9 + i * 0.28, (i + 1) * 0.17, (0.42, 0.42, 0.40))
    r.box(0.02, 1.6, 0.9, 0.06, 4.6, 0.96, (0.3, 0.05, 0.04))


def storage(r, k):
    r.shell((0.3, 0.3, 0.3), (0.14, 0.14, 0.14), (0.3, 0.3, 0.3))
    r.lamp(0, 2.5, r.h - 0.1, 22, (0.75, 0.85, 1.0), 0.4)
    for i in range(16):
        s = random.uniform(0.35, 0.7)
        x, y = random.uniform(-1.3, 1.3 - s), random.uniform(1.6, 4.2)
        z = random.choice([0, 0, 0.6])
        r.box(x, y, z, x + s, y + s, z + s * 0.85, random.choice([(0.35, 0.22, 0.1), (0.3, 0.18, 0.09), (0.2, 0.25, 0.3)]))


GOODS = [(0.75, 0.08, 0.05), (0.9, 0.6, 0.05), (0.05, 0.35, 0.65), (0.1, 0.5, 0.2), (0.85, 0.85, 0.8), (0.7, 0.25, 0.5), (0.9, 0.35, 0.05)]


def mart(r):
    r.shell((0.40, 0.46, 0.44), (0.34, 0.35, 0.35), (0.30, 0.33, 0.33), back=(0.12, 0.30, 0.20))
    for y in (0.9, 2.7, 4.5):
        r.box(-1.9, y - 0.06, r.h - 0.04, 1.9, y + 0.06, r.h - 0.01, COOL, glow=7.0)
        r.lamp(0, y, r.h - 0.08, 44, COOL, 0.2, 3.6)
    r.box(-2.2, r.d - 0.08, 2.6, 2.2, r.d - 0.04, 3.2, (0.04, 0.55, 0.22), glow=0.9)
    r.shelf(-2.25, 2.25, r.d - 0.02, 0, 2.3, 5, GOODS, deep=0.4, glow=0.12)
    for x in (-1.25, 0.65):
        for side in (0, 1):
            r.shelf(x, x + 0.95, 3.4 - side * 0.5, 0, 1.45, 4, GOODS, deep=0.3)
            r.shelf(x, x + 0.95, 1.9 - side * 0.5, 0, 1.45, 4, GOODS, deep=0.3)
    r.box(1.5, 0.8, 0, 2.2, 2.6, 0.95, (0.8, 0.35, 0.06))
    r.box(1.45, 0.75, 0.95, 2.25, 2.65, 1.0, (0.7, 0.7, 0.68))
    r.person(1.95, 2.0, (0.75, 0.15, 0.08))
    r.person(-0.45, 2.6, (0.15, 0.25, 0.4))


def noodles(r):
    r.shell((0.50, 0.30, 0.15), (0.16, 0.10, 0.06), (0.25, 0.15, 0.08), back=(0.42, 0.10, 0.05))
    for x in (-1.5, -0.5, 0.5, 1.5):
        r.ball(x, 2.2, r.h - 0.75, 0.26, (1.0, 0.22, 0.08), squash=0.85, glow=3.5)
        r.lamp(x, 2.2, r.h - 1.1, 42, WARM, 0.4)
    r.lamp(0, 5.2, r.h - 0.2, 85, DAY, 0.6, 3.0)
    r.box(-2.2, 3.9, 0, 2.2, 4.4, 1.05, (0.20, 0.10, 0.05))
    r.box(-2.25, 3.8, 1.05, 2.25, 4.45, 1.10, (0.40, 0.24, 0.12), rough=0.3)
    for x in (-1.6, -0.8, 0.0, 0.8, 1.6):
        r.box(x - 0.15, 3.2, 0, x + 0.15, 3.5, 0.65, (0.35, 0.06, 0.03))
        r.box(x - 0.24, r.d - 0.05, 1.9, x + 0.24, r.d - 0.02, 2.75, (0.92, 0.82, 0.62), glow=0.35)
        for j in range(4):
            r.box(x - 0.10, r.d - 0.06, 2.0 + j * 0.18, x + 0.10, r.d - 0.05, 2.1 + j * 0.18, (0.05, 0.02, 0.02))
    r.person(-0.8, 3.3, (0.15, 0.18, 0.25), z=0.2, sit=True)
    r.person(0.8, 3.3, (0.55, 0.5, 0.42), z=0.2, sit=True)
    r.person(0.1, 4.9, (0.85, 0.85, 0.82))
    for x in (-1.4, 1.2):
        r.box(x - 0.5, 1.3, 0.70, x + 0.5, 1.9, 0.74, (0.42, 0.24, 0.11))
        r.box(x - 0.05, 1.55, 0, x + 0.05, 1.65, 0.7, (0.1, 0.06, 0.04))


def tea(r):
    r.shell((0.48, 0.40, 0.28), (0.13, 0.08, 0.05), (0.30, 0.22, 0.14))
    r.lamp(0, 2.0, r.h - 0.3, 85, WARM, 0.6)
    r.lamp(0, 4.8, r.h - 0.3, 95, WARM, 0.5, 3.0)
    r.shelf(-2.2, 2.2, r.d - 0.02, 0.9, 3.0, 4, [(0.35, 0.18, 0.07), (0.08, 0.16, 0.10), (0.5, 0.42, 0.30), (0.45, 0.08, 0.05), (0.6, 0.45, 0.12)], frame=(0.20, 0.10, 0.05), glow=0.1)
    r.box(-1.6, 3.6, 0, 1.6, 4.2, 0.95, (0.18, 0.09, 0.045))
    for x in (-1.1, 1.0):
        r.box(x - 0.55, 1.4, 0.66, x + 0.55, 2.2, 0.72, (0.16, 0.08, 0.04), rough=0.3)
        r.box(x - 0.45, 1.5, 0, x - 0.38, 2.1, 0.66, (0.12, 0.06, 0.03))
        r.box(x + 0.38, 1.5, 0, x + 0.45, 2.1, 0.66, (0.12, 0.06, 0.03))
        r.ball(x, 1.8, 0.80, 0.10, (0.3, 0.1, 0.05), rough=0.3)
        r.ball(x, 1.8, r.h - 0.95, 0.30, (1.0, 0.72, 0.36), squash=0.6, glow=3.5)
    r.person(0.3, 4.6, (0.10, 0.20, 0.15))
    r.person(1.0, 2.5, (0.5, 0.3, 0.2), sit=True)


def workshop(r):
    r.shell((0.20, 0.23, 0.26), (0.13, 0.13, 0.135), (0.12, 0.12, 0.13), back=(0.30, 0.13, 0.03))
    for y in (1.2, 3.2, 5.0):
        r.box(-1.7, y - 0.06, r.h - 0.12, 1.7, y + 0.06, r.h - 0.08, COOL, glow=7.0)
        r.lamp(0, y, r.h - 0.15, 70, COOL, 0.2, 3.2)
    paint = (0.70, 0.13, 0.03)
    z = 0.95
    r.box(-0.88, 2.2, z, 0.88, 5.2, z + 0.52, paint, rough=0.2)
    r.box(-0.72, 3.0, z + 0.5, 0.72, 4.8, z + 0.98, (0.03, 0.035, 0.04), rough=0.1)
    r.box(-0.70, 3.1, z + 0.96, 0.70, 4.7, z + 1.0, paint, rough=0.2)
    for x in (-0.62, 0.62):
        r.box(x - 0.2, 2.18, z + 0.26, x + 0.2, 2.2, z + 0.38, (1.0, 0.08, 0.03), glow=2.0)
    r.box(-0.3, 2.18, z + 0.14, 0.3, 2.2, z + 0.24, (0.7, 0.7, 0.7))
    for x in (-0.80, 0.80):
        for y in (2.7, 4.6):
            r.ball(x, y, z, 0.33, (0.02, 0.02, 0.02))
    for x in (-1.25, 1.25):
        r.box(x - 0.1, 3.5, 0, x + 0.1, 3.8, 2.9, (0.05, 0.18, 0.42))
    r.box(-1.2, 3.55, z - 0.12, 1.2, 3.75, z - 0.02, (0.05, 0.18, 0.42))
    r.shelf(-2.25, -1.2, r.d - 0.02, 0.8, 2.6, 4, [(0.1, 0.1, 0.1), (0.5, 0.08, 0.05), (0.2, 0.3, 0.5), (0.6, 0.45, 0.05)])
    for i in range(5):
        r.ball(1.95, 5.2, 0.16 + i * 0.22, 0.32, (0.02, 0.02, 0.02), squash=0.32)
    r.box(1.5, 0.9, 0, 2.1, 1.5, 0.9, (0.6, 0.06, 0.04))
    r.person(-1.5, 2.2, (0.08, 0.14, 0.26))


def lounge(r):
    r.shell((0.10, 0.05, 0.09), (0.05, 0.04, 0.05), (0.04, 0.03, 0.04), back=(0.18, 0.06, 0.13))
    r.box(-2.0, r.d - 0.06, 2.75, 2.0, r.d - 0.02, 2.80, (1.0, 0.12, 0.45), glow=9.0)
    r.box(-2.0, r.d - 0.06, 1.05, 2.0, r.d - 0.02, 1.10, (0.15, 0.55, 1.0), glow=8.0)
    r.lamp(0, r.d - 0.6, 2.6, 85, (1.0, 0.2, 0.55), 0.4, 3.6)
    r.lamp(0, 2.0, r.h - 0.2, 26, (0.35, 0.35, 1.0), 0.8, 3.0)
    r.shelf(-1.9, 1.9, r.d - 0.08, 1.2, 2.65, 3, [(0.2, 0.5, 0.2), (0.6, 0.3, 0.05), (0.5, 0.5, 0.55), (0.5, 0.08, 0.05), (0.1, 0.2, 0.5)], frame=(0.2, 0.2, 0.25), glow=0.35)
    r.box(-2.0, 3.9, 0, 2.0, 4.4, 1.05, (0.07, 0.04, 0.06), rough=0.3)
    r.box(-2.0, 3.86, 0.2, 2.0, 3.9, 0.24, (0.15, 0.55, 1.0), glow=6.0)
    for x in (-1.4, -0.6, 0.2, 1.0):
        r.box(x - 0.16, 3.2, 0.70, x + 0.16, 3.52, 0.76, (0.4, 0.06, 0.1))
        r.box(x - 0.02, 3.34, 0, x + 0.02, 3.38, 0.70, (0.5, 0.5, 0.5))
    r.person(-0.6, 3.3, (0.1, 0.1, 0.12), z=0.35, sit=True)
    r.person(0.2, 3.3, (0.4, 0.38, 0.4), z=0.35, sit=True)
    r.person(0.9, 4.9, (0.7, 0.7, 0.7))


def boutique(r):
    r.shell((0.34, 0.30, 0.26), (0.22, 0.17, 0.12), (0.16, 0.14, 0.13), back=(0.22, 0.18, 0.15))
    for y in (1.0, 2.6, 4.4):
        for x in (-1.4, 0, 1.4):
            r.ball(x, y, r.h - 0.03, 0.09, DAY, squash=0.4, glow=12.0)
            r.lamp(x, y, r.h - 0.08, 30, DAY, 0.12)
    cloth = [(0.55, 0.08, 0.07), (0.06, 0.08, 0.14), (0.55, 0.45, 0.30), (0.10, 0.22, 0.17), (0.75, 0.72, 0.66), (0.28, 0.10, 0.20)]
    for side in (-1, 1):
        r.box(side * 2.1 - 0.02, 1.6, 1.72, side * 2.1 + 0.02, 5.4, 1.75, (0.1, 0.1, 0.1))
        y = 1.7
        while y < 5.3:
            r.box(side * 2.1 - 0.2, y, 0.75, side * 2.1 + 0.2, y + 0.05, 1.68, random.choice(cloth))
            y += random.uniform(0.08, 0.2)
    for x, c in [(-1.5, (0.55, 0.08, 0.07)), (-0.7, (0.10, 0.16, 0.30)), (0.9, (0.6, 0.5, 0.35))]:
        r.box(x - 0.25, 0.55, 0, x + 0.25, 1.05, 0.25, (0.75, 0.73, 0.7))
        r.person(x, 0.8, c, z=0.25, hair=(0.6, 0.58, 0.55))
    r.box(-0.9, 4.6, 0, 0.9, 5.1, 1.0, (0.35, 0.22, 0.12))
    r.box(-1.2, r.d - 0.05, 1.3, 1.2, r.d - 0.02, 2.6, (0.55, 0.12, 0.10), glow=0.6)
    r.person(0.4, 5.4, (0.05, 0.05, 0.06))


def lobby(r):
    r.shell((0.40, 0.36, 0.31), (0.12, 0.115, 0.11), (0.20, 0.18, 0.16), back=(0.10, 0.085, 0.07))
    for i in range(23):
        r.box(-2.2 + i * 0.2, r.d - 0.10, 0.1, -2.1 + i * 0.2, r.d - 0.03, r.h, (0.24, 0.12, 0.055), rough=0.4)
    for z in (1.55, 3.4):
        r.box(-2.2, r.d - 0.14, z, 2.2, r.d - 0.10, z + 0.05, DAY, glow=5.0)
    r.lamp(0, r.d - 0.8, 3.2, 90, DAY, 0.4, 4.0)
    for y in (1.2, 3.4):
        r.box(-1.7, y - 0.05, r.h - 0.03, 1.7, y + 0.05, r.h - 0.01, DAY, glow=7.0)
        r.lamp(0, y, r.h - 0.08, 46, DAY, 0.2, 3.2)
    r.box(-1.3, 4.6, 0, 1.3, 5.2, 1.05, (0.045, 0.045, 0.05), rough=0.15)
    r.box(-1.3, 4.57, 0.08, 1.3, 4.6, 0.13, DAY, glow=5.0)
    r.screen(-0.55, 4.55, 0.40, 0.55, 0.85, (1.0, 0.62, 0.30), 1.2)
    for side in (-1, 1):
        r.box(side * 1.75 - 0.42, 1.5, 0.12, side * 1.75 + 0.42, 2.7, 0.44, (0.20, 0.05, 0.035), rough=0.6)
        r.box(side * 2.12 - 0.09, 1.5, 0.12, side * 2.12 + 0.09, 2.7, 0.86, (0.18, 0.045, 0.03), rough=0.6)
    r.plant(-1.95, 3.5, 1.15)
    r.person(0.35, 5.4, (0.04, 0.05, 0.10))
    r.person(-0.75, 3.4, (0.30, 0.27, 0.24))


def hall(r):
    r.shell((0.34, 0.37, 0.42), (0.20, 0.21, 0.22), (0.10, 0.11, 0.13), back=(0.05, 0.07, 0.12))
    for x in (-1.5, -0.5, 0.5, 1.5):
        r.box(x - 0.04, 0.4, r.h - 0.03, x + 0.04, 5.8, r.h - 0.01, COOL, glow=6.0)
        r.lamp(x, 3.0, r.h - 0.08, 34, COOL, 0.1, 0.2)
    for side in (-1, 1):
        for y in (1.2, 2.6, 4.0):
            r.screen(side * 2.24 - 0.02, y, 1.0, side * 2.24 + 0.02, 2.6, (0.10, 0.45, 1.0), 1.0)
    r.screen(-1.7, r.d - 0.08, 1.8, 1.7, 3.3, (0.12, 0.35, 0.95), 1.5)
    r.box(-1.7, r.d - 0.10, 2.2, 0.4, r.d - 0.085, 2.3, (0.9, 0.95, 1.0), glow=3.0)
    r.box(-1.7, r.d - 0.10, 2.6, 1.1, r.d - 0.085, 2.75, (0.9, 0.95, 1.0), glow=3.0)
    for x in (-1.5, -0.75, 0.0, 0.75, 1.5):
        r.box(x - 0.09, 2.6, 0, x + 0.09, 3.8, 1.0, (0.40, 0.42, 0.44), rough=0.25, metal=0.6)
        r.box(x - 0.05, 2.62, 1.0, x + 0.05, 2.9, 1.03, (0.05, 0.9, 0.35), glow=3.0)
    r.person(-0.35, 2.0, (0.09, 0.10, 0.13))
    r.person(0.4, 4.6, (0.35, 0.08, 0.06))
    r.person(1.1, 1.6, (0.10, 0.16, 0.20))


def laundry(r):
    r.shell((0.24, 0.40, 0.46), (0.16, 0.17, 0.18), (0.30, 0.34, 0.36), back=(0.10, 0.24, 0.32))
    for y in (1.3, 3.6):
        r.box(-1.8, y - 0.06, r.h - 0.05, 1.8, y + 0.06, r.h - 0.01, COOL, glow=6.0)
        r.lamp(0, y, r.h - 0.10, 55, COOL, 0.2, 3.4)
    steel, port = (0.42, 0.44, 0.46), (0.02, 0.03, 0.04)
    for row in range(2):
        for i in range(5):
            x, z = -1.78 + i * 0.89, 0.12 + row * 1.12
            r.box(x - 0.41, 5.2, z, x + 0.41, 6.1, z + 1.06, steel, rough=0.3, metal=0.4)
            r.ball(x, 5.20, z + 0.46, 0.31, (0.60, 0.62, 0.64), rough=0.25, metal=0.7)
            r.ball(x, 5.14, z + 0.46, 0.275, port, rough=0.08)
            r.ball(x + 0.05, 5.02, z + 0.38, 0.17, random.choice([(0.55, 0.06, 0.08), (0.08, 0.20, 0.50), (0.65, 0.58, 0.45), (0.10, 0.36, 0.26)]), rough=0.9)
            r.box(x - 0.30, 5.17, z + 0.88, x + 0.02, 5.2, z + 0.98, (0.08, 0.75, 1.0), glow=2.0)
    r.box(-1.9, 6.05, 2.75, 1.9, 6.10, 3.35, (0.02, 0.30, 0.55), glow=1.1)
    for x in (-1.3, -0.5, 0.3, 1.1):
        r.ball(x, 6.0, 3.05, 0.18, (0.75, 0.95, 1.0), glow=1.6)
    for side in (-1, 1):
        r.box(side * 1.95 - 0.28, 1.0, 0.42, side * 1.95 + 0.28, 4.2, 0.50, (0.30, 0.18, 0.09), rough=0.4)
        r.box(side * 1.95 - 0.24, 1.2, 0, side * 1.95 + 0.24, 1.3, 0.42, (0.12, 0.12, 0.13))
        r.box(side * 1.95 - 0.24, 3.9, 0, side * 1.95 + 0.24, 4.0, 0.42, (0.12, 0.12, 0.13))
    r.box(-0.45, 2.2, 0.35, 0.45, 2.9, 0.85, (0.80, 0.55, 0.12), rough=0.8)
    r.person(1.75, 2.4, (0.42, 0.10, 0.09), z=0.0, sit=True)
    r.person(-0.7, 4.3, (0.55, 0.52, 0.46))


def pharmacy(r):
    r.shell((0.42, 0.55, 0.50), (0.32, 0.36, 0.35), (0.40, 0.44, 0.43))
    for y in (1.2, 3.2):
        r.box(-1.6, y - 0.10, r.h - 0.05, 1.6, y + 0.10, r.h - 0.01, COOL, glow=5.0)
        r.lamp(0, y, r.h - 0.10, 62, COOL, 0.2, 3.0)
    pills = [(0.75, 0.76, 0.74), (0.08, 0.45, 0.30), (0.10, 0.30, 0.55), (0.70, 0.20, 0.12), (0.75, 0.62, 0.15), (0.55, 0.60, 0.62)]
    r.shelf(-2.2, 2.2, r.d - 0.02, 0.9, 3.3, 7, pills, deep=0.3, frame=(0.45, 0.50, 0.48), glow=0.10)
    for side in (-1, 1):
        for level in range(5):
            r.box(side * 2.1 - 0.18, 1.4, 0.5 + level * 0.45, side * 2.1 + 0.18, 4.4, 0.53 + level * 0.45, (0.5, 0.54, 0.52))
            y = 1.45
            while y < 4.3:
                r.box(side * 2.1 - 0.12, y, 0.53 + level * 0.45, side * 2.1 + 0.12, y + 0.13, 0.75 + level * 0.45, random.choice(pills))
                y += random.uniform(0.15, 0.24)
    r.box(-1.7, 3.8, 0, 1.7, 4.4, 1.0, (0.50, 0.56, 0.54), rough=0.3)
    r.box(-1.7, 3.76, 0.55, 1.7, 3.80, 0.75, (0.03, 0.60, 0.25), glow=1.6)
    r.box(-0.10, r.d - 0.10, 3.55, 0.10, r.d - 0.05, 4.25, (0.05, 0.95, 0.35), glow=3.5)
    r.box(-0.35, r.d - 0.10, 3.80, 0.35, r.d - 0.05, 4.00, (0.05, 0.95, 0.35), glow=3.5)
    r.person(0.5, 4.9, (0.80, 0.82, 0.80))
    r.person(-0.7, 3.0, (0.12, 0.13, 0.17))


def barber(r):
    r.shell((0.30, 0.11, 0.08), (0.05, 0.045, 0.045), (0.12, 0.10, 0.09), back=(0.16, 0.055, 0.045))
    for i in range(8):
        for j in range(8):
            if (i + j) % 2:
                r.box(-2.3 + i * 0.575, j * 0.8, 0.0, -1.725 + i * 0.575, (j + 1) * 0.8, 0.012, (0.55, 0.53, 0.50), rough=0.2)
    for i, x in enumerate((-1.4, 0.0, 1.4)):
        r.box(x - 0.50, r.d - 0.10, 1.05, x + 0.50, r.d - 0.04, 2.75, (0.30, 0.36, 0.40), rough=0.08, metal=0.9)
        for side in (-1, 1):
            r.box(x + side * 0.56 - 0.03, r.d - 0.12, 1.05, x + side * 0.56 + 0.03, r.d - 0.06, 2.75, DAY, glow=5.0)
        r.lamp(x, r.d - 0.6, 2.6, 26, DAY, 0.4)
        r.box(x - 0.55, r.d - 0.45, 0.92, x + 0.55, r.d - 0.05, 0.98, (0.12, 0.06, 0.03))
        r.limb((x, 4.3, 0.06), (x, 4.3, 0.42), 0.07, 0.07, (0.6, 0.6, 0.6), metal=0.9, rough=0.2)
        r.box(x - 0.30, 4.0, 0.45, x + 0.30, 4.6, 0.60, (0.28, 0.02, 0.02), rough=0.35)
        r.box(x - 0.28, 3.95, 0.60, x + 0.28, 4.05, 1.25, (0.28, 0.02, 0.02), rough=0.35)
        r.ball(x, 2.6, r.h - 0.55, 0.20, (1.0, 0.78, 0.5), squash=0.6, glow=5.0)
        r.lamp(x, 2.6, r.h - 0.85, 28, WARM, 0.3)
    r.person(-1.4, 4.35, (0.70, 0.70, 0.68), z=0.12, sit=True)
    r.person(-1.75, 3.5, (0.05, 0.05, 0.06))
    r.person(1.0, 3.3, (0.50, 0.42, 0.30))


def bakery(r):
    r.shell((0.36, 0.23, 0.13), (0.14, 0.085, 0.05), (0.13, 0.08, 0.05), back=(0.20, 0.10, 0.05))
    bread = [(0.62, 0.34, 0.10), (0.48, 0.22, 0.06), (0.72, 0.48, 0.20), (0.38, 0.15, 0.05)]
    for row in range(3):
        z = 1.35 + row * 0.62
        r.box(-2.0, 5.75, z, 2.0, 6.35, z + 0.04, (0.32, 0.18, 0.08))
        r.box(-2.0, 5.74, z + 0.50, 2.0, 5.78, z + 0.54, DAY, glow=4.0)
        x = -1.85
        while x < 1.85:
            r.ball(x, 6.0, z + 0.14, random.uniform(0.10, 0.15), random.choice(bread), squash=0.7)
            x += 0.27
    r.lamp(0, 5.4, 3.3, 60, DAY, 0.4, 3.6)
    r.box(-1.7, 2.9, 0, 1.7, 3.7, 0.55, (0.10, 0.055, 0.03), rough=0.4)
    r.box(-1.7, 2.9, 0.55, 1.7, 3.7, 0.60, (0.9, 0.75, 0.5), glow=0.5)
    for row in range(3):
        for i in range(11):
            r.ball(-1.5 + i * 0.30, 3.05 + row * 0.24, 0.68 + row * 0.12, 0.10, random.choice(bread + [(0.75, 0.70, 0.62), (0.55, 0.08, 0.10)]), squash=0.75)
    for x in (-1.3, 0, 1.3):
        r.limb((x, 2.9, r.h - 0.9), (x, 2.9, r.h - 1.05), 0.06, 0.24, (0.05, 0.05, 0.05), rough=0.3)
        r.ball(x, 2.9, r.h - 1.16, 0.11, (1.0, 0.75, 0.42), glow=9.0)
        r.lamp(x, 2.9, r.h - 1.25, 34, WARM, 0.25)
        r.box(x - 0.006, 2.895, r.h - 0.9, x + 0.006, 2.905, r.h, (0.02, 0.02, 0.02))
    r.person(-0.6, 4.6, (0.72, 0.68, 0.60))
    r.person(1.2, 2.2, (0.10, 0.20, 0.18))
    for x in (-1.75,):
        r.box(x - 0.35, 1.2, 0.70, x + 0.35, 1.9, 0.74, (0.30, 0.17, 0.08))
        r.box(x - 0.03, 1.5, 0, x + 0.03, 1.56, 0.70, (0.04, 0.04, 0.04))


def tyres(r):
    r.shell((0.17, 0.19, 0.22), (0.11, 0.11, 0.115), (0.10, 0.10, 0.11))
    for y in (1.4, 3.6):
        for x in (-1.1, 1.1):
            r.box(x - 0.75, y - 0.05, r.h - 0.30, x + 0.75, y + 0.05, r.h - 0.26, COOL, glow=8.0)
            r.lamp(x, y, r.h - 0.36, 44, COOL, 0.2, 1.5)
    def ring(x, y, z, radius, tone):
        rubber, points, faces, n = 0.085, [], [], 26
        for i in range(n):
            a = i / n * math.tau
            for j in range(8):
                b = j / 8 * math.tau
                q = radius + math.cos(b) * rubber
                points.append((x + math.cos(a) * q, y + math.sin(b) * 0.11, z + math.sin(a) * q))
        for i in range(n):
            for j in range(8):
                faces.append((i * 8 + j, (i + 1) % n * 8 + j, (i + 1) % n * 8 + (j + 1) % 8, i * 8 + (j + 1) % 8))
        r.mesh(points, faces, r.paint((0.018, 0.018, 0.02), rough=0.55), smooth=True)
        for k in range(5):
            a = k / 5 * math.tau + 0.3
            r.limb((x, y - 0.05, z), (x + math.cos(a) * radius * 0.80, y - 0.05, z + math.sin(a) * radius * 0.80), 0.035, 0.028, tone, metal=0.9, rough=0.25)
    rims = [(0.60, 0.60, 0.62), (0.45, 0.30, 0.08), (0.10, 0.10, 0.11), (0.55, 0.05, 0.04)]
    for row in range(4):
        r.box(-2.0, 5.9, 0.28 + row * 0.86, 2.0, 6.3, 0.33 + row * 0.86, (0.42, 0.20, 0.02))
        for i in range(5):
            ring(-1.6 + i * 0.8, 5.9, 0.72 + row * 0.86, 0.31, rims[(i + row * 2) % 4])
    for side in (-1, 1):
        for level in range(5):
            r.limb((side * 1.75, 2.3, 0.12 + level * 0.22), (side * 1.75, 2.3, 0.13 + level * 0.22), 0.34, 0.34, (0.018, 0.018, 0.02), sides=22)
    r.box(-0.5, 3.4, 0, 0.5, 4.2, 0.9, (0.62, 0.05, 0.03), rough=0.35)
    r.box(-0.3, 3.6, 0.9, 0.1, 4.0, 1.5, (0.10, 0.10, 0.11))
    r.person(0.95, 3.4, (0.62, 0.24, 0.03), trousers=(0.62, 0.24, 0.03))


def gadgets(r):
    r.shell((0.14, 0.17, 0.24), (0.10, 0.11, 0.13), (0.06, 0.07, 0.09), back=(0.03, 0.05, 0.12))
    tones = [(0.08, 0.45, 1.0), (0.9, 0.95, 1.0), (1.0, 0.25, 0.45), (0.1, 0.9, 0.7), (1.0, 0.55, 0.1)]
    for row in range(3):
        for i in range(5):
            x, z = -1.72 + i * 0.86, 1.1 + row * 0.72
            r.screen(x - 0.36, r.d - 0.08, z, x + 0.36, z + 0.50, tones[(i + row * 2) % 5], 1.5)
    r.lamp(0, r.d - 0.7, 2.2, 40, (0.45, 0.65, 1.0), 0.6, 3.8)
    for i in range(3):
        y = 1.3 + i * 1.3
        r.box(-1.9, y - 0.03, r.h - 0.04, 1.9, y + 0.03, r.h - 0.01, COOL, glow=8.0)
        r.lamp(0, y, r.h - 0.08, 30, COOL, 0.1, 3.4)
    for x in (-1.2, 1.2):
        r.box(x - 0.62, 1.8, 0.0, x + 0.62, 4.2, 0.88, (0.46, 0.47, 0.50), rough=0.2)
        r.box(x - 0.62, 1.78, 0.70, x + 0.62, 1.80, 0.74, (0.2, 0.6, 1.0), glow=5.0)
        for j in range(5):
            r.box(x - 0.45, 1.95 + j * 0.45, 0.89, x - 0.27, 2.15 + j * 0.45, 0.93, tones[j], glow=1.4)
            r.box(x + 0.05, 1.95 + j * 0.45, 0.89, x + 0.45, 2.20 + j * 0.45, 0.92, tones[(j + 2) % 5], glow=1.0)
    r.person(0.0, 4.7, (0.03, 0.10, 0.30))
    r.person(0.2, 2.6, (0.36, 0.34, 0.32))


def florist(r):
    r.shell((0.17, 0.25, 0.19), (0.13, 0.12, 0.11), (0.09, 0.11, 0.09), back=(0.055, 0.10, 0.07))
    for x in (-1.3, 0.0, 1.3):
        r.ball(x, 2.6, r.h - 0.75, 0.17, (1.0, 0.80, 0.52), squash=0.8, glow=7.0)
        r.lamp(x, 2.6, r.h - 1.0, 40, DAY, 0.3)
    r.lamp(0, 4.8, r.h - 0.5, 60, DAY, 0.4, 3.4)
    blooms = [(0.78, 0.05, 0.14), (0.85, 0.36, 0.48), (0.88, 0.62, 0.08), (0.80, 0.78, 0.72), (0.42, 0.10, 0.60), (0.85, 0.25, 0.05)]
    for row in range(4):
        z, y = 0.25 + row * 0.52, 3.9 + row * 0.55
        r.box(-2.1, y - 0.05, z - 0.06, 2.1, y + 0.45, z - 0.02, (0.24, 0.14, 0.07))
        for i in range(8):
            x, tone = -1.85 + i * 0.53, random.choice(blooms)
            r.limb((x, y + 0.15, z), (x, y + 0.15, z + 0.18), 0.09, 0.12, (0.30, 0.32, 0.34), metal=0.5, rough=0.35)
            for _ in range(15):
                a, q = random.uniform(0, math.tau), random.uniform(0, 0.17)
                r.ball(x + math.cos(a) * q, y + 0.13 + math.sin(a) * q * 0.7, z + 0.34 + random.uniform(0, 0.13), random.uniform(0.035, 0.06), tone if random.random() < 0.72 else (0.04, 0.16, 0.05))
    r.plant(-1.8, 1.4, 1.2, (0.40, 0.20, 0.11))
    r.plant(1.75, 1.8, 0.9, (0.60, 0.58, 0.54))
    r.box(0.7, 2.9, 0, 1.9, 3.4, 0.95, (0.26, 0.15, 0.08))
    r.person(1.2, 3.75, (0.30, 0.42, 0.34))


def arcade(r):
    r.shell((0.07, 0.06, 0.16), (0.08, 0.06, 0.12), (0.03, 0.03, 0.06))
    tones = [(1.0, 0.12, 0.35), (0.10, 0.75, 1.0), (1.0, 0.65, 0.08), (0.45, 0.2, 1.0), (0.15, 1.0, 0.4)]
    for row, y in enumerate((2.0, 3.9, 5.6)):
        for i in range(5):
            x, tone = -1.9 + i * 0.95, tones[(i + row * 2) % 5]
            r.box(x - 0.34, y - 0.3, 0, x + 0.34, y + 0.35, 1.05, (0.04, 0.04, 0.07))
            r.box(x - 0.34, y + 0.1, 1.05, x + 0.34, y + 0.35, 2.0, (0.04, 0.04, 0.07))
            r.box(x - 0.27, y + 0.08, 1.1, x + 0.27, y + 0.1, 1.55, tone, glow=2.6)
            r.box(x - 0.33, y + 0.02, 1.7, x + 0.33, y + 0.1, 1.98, tones[(i + row + 1) % 5], glow=4.0)
            r.lamp(x, y - 0.1, 1.5, 9, tone, 0.4)
    for y in (1.0, 3.0, 5.0):
        r.box(-2.2, y, r.h - 0.05, 2.2, y + 0.05, r.h - 0.02, tones[int(y) % 5], glow=7.0)
        r.lamp(0, y, r.h - 0.1, 26, tones[int(y) % 5], 0.3, 4.0)
    r.person(-0.95, 1.5, (0.5, 0.5, 0.5))
    r.person(0.95, 1.5, (0.6, 0.3, 0.1))


def main():
    out = sys.argv[sys.argv.index("--") + 1]
    scene, camera, eye = start()
    small = [lambda r, k=k: office(r, k) for k in range(4)] + [lambda r, k=k: flat(r, k) for k in range(6)] + [lambda r, k=k: veiled(r, k) for k in range(4)] + [lambda r: stairs(r, 0), lambda r: storage(r, 0)]
    large = [mart, noodles, tea, workshop, lounge, boutique, lobby, arcade, laundry, pharmacy, barber, bakery, tyres, gadgets, florist, hall]
    sheet = np.zeros((2560, 2048, 3), np.float32)
    only = [int(v) for v in sys.argv[sys.argv.index("--") + 2:]]
    for index, make in enumerate(small + large):
        if only and index not in only:
            continue
        big = index >= len(small)
        wide, tall, deep = (4.6, 4.6, 6.4) if big else (3.2, 3.2, 5.0)
        pixels = 512
        room = Room(scene, wide, tall, deep)
        make(room)
        eye.location = (0, -deep, tall / 2)
        eye.rotation_euler = (math.pi / 2, 0, 0)
        camera.angle = 2 * math.atan(wide / 2 / deep)
        camera.clip_start = deep * 0.999
        scene.render.resolution_x = scene.render.resolution_y = pixels
        path = os.path.join(os.path.dirname(out), "room.png")
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        room.clear()
        image = bpy.data.images.load(path)
        image.colorspace_settings.name = "Non-Color"
        data = np.array(image.pixels[:], np.float32).reshape(pixels, pixels, -1)[::-1, :, :3]
        bpy.data.images.remove(image)
        os.remove(path)
        slot = index - len(small) if big else index
        if big:
            row, column = 1 + slot // 4, slot % 4
        else:
            row, column = slot // 8, slot % 8
            data = data.reshape(256, 2, 256, 2, 3).mean((1, 3))
        size = data.shape[0]
        top = row * 512 if big else row * 256
        sheet[top:top + size, column * size:column * size + size] = data
    for name, final in ((out, sheet[:512]), (os.path.join(os.path.dirname(out), "halls.png"), sheet[512:])):
        image = bpy.data.images.new("rooms", 2048, final.shape[0])
        image.colorspace_settings.name = "Non-Color"
        image.pixels.foreach_set(np.concatenate([final[::-1], np.ones((*final.shape[:2], 1), np.float32)], 2).ravel())
        image.filepath_raw = name
        image.file_format = "PNG"
        image.save()


main()
