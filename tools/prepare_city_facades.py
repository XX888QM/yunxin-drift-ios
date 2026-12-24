import math
import os
import random
import sys

import bpy
import numpy as np

random.seed(20261)
BAY = 3.2
SHOP = 4.6


def reset(samples=64):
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
    scene.cycles.use_denoising = True
    scene.view_settings.view_transform = "Standard"
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.world = bpy.data.worlds.new("Dome")
    scene.world.use_nodes = True
    dome(0.9)
    return scene


def dome(strength, color=(1, 1, 1, 1)):
    for node in bpy.context.scene.world.node_tree.nodes:
        if node.type == "BACKGROUND":
            node.inputs[0].default_value = color
            node.inputs[1].default_value = strength


class Skin:
    cache = {}

    def __init__(self, name, color, rough=0.7, metal=0.0, pattern=None, second=None, mask=(0, 0, 0), glow=0.0, bump=0.0, scale=1.0, wear=0.25):
        material = bpy.data.materials.new(name)
        material.use_nodes = True
        tree = material.node_tree
        nodes, links = tree.nodes, tree.links
        body = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
        out = next(n for n in nodes if n.type == "OUTPUT_MATERIAL")
        body.inputs["Roughness"].default_value = rough
        body.inputs["Metallic"].default_value = metal
        place = nodes.new("ShaderNodeNewGeometry")
        spot = place.outputs["Position"]
        base = nodes.new("ShaderNodeRGB")
        base.outputs[0].default_value = (*color, 1)
        tone, height = base.outputs[0], None
        turned = nodes.new("ShaderNodeMapping")
        turned.vector_type = "POINT"
        turned.inputs["Rotation"].default_value = (math.pi / 2, 0, 0)
        links.new(spot, turned.inputs["Vector"])
        if pattern == "brick":
            brick = nodes.new("ShaderNodeTexBrick")
            links.new(turned.outputs[0], brick.inputs["Vector"])
            brick.inputs["Color1"].default_value = (*color, 1)
            brick.inputs["Color2"].default_value = (*second, 1)
            brick.inputs["Mortar"].default_value = (0.36, 0.34, 0.31, 1)
            brick.inputs["Scale"].default_value = scale
            brick.inputs["Mortar Size"].default_value = 0.012
            brick.inputs["Brick Width"].default_value = 0.24
            brick.inputs["Row Height"].default_value = 0.08
            tone, height = brick.outputs["Color"], brick.outputs["Fac"]
        elif pattern == "tile":
            brick = nodes.new("ShaderNodeTexBrick")
            links.new(turned.outputs[0], brick.inputs["Vector"])
            brick.offset = 0
            brick.inputs["Color1"].default_value = (*color, 1)
            brick.inputs["Color2"].default_value = (*second, 1)
            brick.inputs["Mortar"].default_value = (0.42, 0.42, 0.40, 1)
            brick.inputs["Scale"].default_value = scale
            brick.inputs["Mortar Size"].default_value = 0.006
            brick.inputs["Brick Width"].default_value = 0.1
            brick.inputs["Row Height"].default_value = 0.1
            tone, height = brick.outputs["Color"], brick.outputs["Fac"]
        elif pattern == "stone":
            brick = nodes.new("ShaderNodeTexBrick")
            links.new(turned.outputs[0], brick.inputs["Vector"])
            brick.inputs["Color1"].default_value = (*color, 1)
            brick.inputs["Color2"].default_value = (*second, 1)
            brick.inputs["Mortar"].default_value = (color[0] * 0.45, color[1] * 0.45, color[2] * 0.45, 1)
            brick.inputs["Scale"].default_value = 1
            brick.inputs["Mortar Size"].default_value = 0.012
            brick.inputs["Brick Width"].default_value = 1.6
            brick.inputs["Row Height"].default_value = 0.533333
            tone, height = brick.outputs["Color"], brick.outputs["Fac"]
        elif pattern == "ribs":
            wave = nodes.new("ShaderNodeTexWave")
            wave.wave_type = "BANDS"
            wave.bands_direction = "X"
            wave.inputs["Scale"].default_value = scale
            links.new(spot, wave.inputs["Vector"])
            height = wave.outputs["Fac"]
        elif pattern == "slats":
            wave = nodes.new("ShaderNodeTexWave")
            wave.wave_type = "BANDS"
            wave.bands_direction = "Z"
            wave.inputs["Scale"].default_value = scale
            links.new(spot, wave.inputs["Vector"])
            height = wave.outputs["Fac"]
        if wear > 0:
            for size, stretch, amount, dark in [(1.1, 1.0, wear, 0.55), (2.6, 0.12, wear * 1.1, 0.42), (14.0, 1.0, wear * 0.55, 0.65)]:
                squash = nodes.new("ShaderNodeMapping")
                squash.inputs["Scale"].default_value = (1, 1, stretch)
                links.new(spot, squash.inputs["Vector"])
                noise = nodes.new("ShaderNodeTexNoise")
                noise.inputs["Scale"].default_value = size
                noise.inputs["Detail"].default_value = 6
                links.new(squash.outputs[0], noise.inputs["Vector"])
                ramp = nodes.new("ShaderNodeMapRange")
                ramp.inputs["From Min"].default_value = 0.42
                ramp.inputs["From Max"].default_value = 0.72
                links.new(noise.outputs["Fac"], ramp.inputs["Value"])
                gain = nodes.new("ShaderNodeMath")
                gain.operation = "MULTIPLY"
                gain.inputs[1].default_value = amount
                links.new(ramp.outputs[0], gain.inputs[0])
                blend = nodes.new("ShaderNodeMix")
                blend.data_type = "RGBA"
                blend.blend_type = "MULTIPLY"
                links.new(gain.outputs[0], blend.inputs[0])
                links.new(tone, blend.inputs[6])
                blend.inputs[7].default_value = (dark, dark * 0.96, dark * 0.9, 1)
                tone = blend.outputs[2]
        links.new(tone, body.inputs["Base Color"])
        if height is not None and bump > 0:
            relief = nodes.new("ShaderNodeBump")
            relief.inputs["Strength"].default_value = 1
            relief.inputs["Distance"].default_value = bump
            relief.invert = pattern in ("brick", "tile", "stone")
            links.new(height, relief.inputs["Height"])
            links.new(relief.outputs[0], body.inputs["Normal"])
        if glow > 0:
            body.inputs["Emission Color"].default_value = (*color, 1)
            body.inputs["Emission Strength"].default_value = glow
        flat = nodes.new("ShaderNodeEmission")
        flat.inputs[0].default_value = (*mask, 1)
        material["mask"] = flat.name
        self.material, self.flat, self.body, self.out = material, flat, body, out

    def show_mask(self, on):
        source = self.flat if on else self.body
        self.material.node_tree.links.new(source.outputs[0], self.out.inputs[0])


SKINS = {}


def skin(name, *args, **kwargs):
    if name not in SKINS:
        SKINS[name] = Skin(name, *args, **kwargs)
    return SKINS[name]


class Sheet:
    def __init__(self):
        self.parts = {}

    def add(self, skin_, points, faces):
        entry = self.parts.setdefault(skin_, ([], []))
        first = len(entry[0])
        entry[0].extend(points)
        entry[1].extend([tuple(i + first for i in f) for f in faces])

    def box(self, skin_, x0, z0, x1, z1, y0, y1):
        p = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0), (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]
        self.add(skin_, p, [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7), (3, 2, 1, 0)])

    def quad(self, skin_, x0, z0, x1, z1, y):
        self.add(skin_, [(x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1)], [(0, 1, 2, 3)])

    def disc(self, skin_, x, z, r, y, sides=20):
        points = [(x + math.cos(a / sides * math.tau) * r, y, z + math.sin(a / sides * math.tau) * r) for a in range(sides)]
        self.add(skin_, points, [tuple(range(sides))])

    def tube(self, skin_, a, b, r, sides=8):
        ax, bx = np.array(a, float), np.array(b, float)
        d = bx - ax
        d /= np.linalg.norm(d)
        hint = np.array([0, 1, 0]) if abs(d[1]) < 0.9 else np.array([1, 0, 0])
        u = np.cross(hint, d)
        u /= np.linalg.norm(u)
        v = np.cross(d, u)
        ring = [u * math.cos(t / sides * math.tau) * r + v * math.sin(t / sides * math.tau) * r for t in range(sides)]
        points = [tuple(ax + q) for q in ring] + [tuple(bx + q) for q in ring]
        self.add(skin_, points, [(i, (i + 1) % sides, (i + 1) % sides + sides, i + sides) for i in range(sides)])

    def wall(self, skin_, x0, z0, x1, z1, openings, depth=0.22, reveal=None):
        xs = sorted({x0, x1, *[o[0] for o in openings], *[o[2] for o in openings]})
        zs = sorted({z0, z1, *[o[1] for o in openings], *[o[3] for o in openings]})
        for i in range(len(xs) - 1):
            for j in range(len(zs) - 1):
                cx, cz = (xs[i] + xs[i + 1]) / 2, (zs[j] + zs[j + 1]) / 2
                if not any(o[0] < cx < o[2] and o[1] < cz < o[3] for o in openings):
                    self.quad(skin_, xs[i], zs[j], xs[i + 1], zs[j + 1], 0)
        for a, b, c, d in openings:
            side = reveal or skin_
            self.add(side, [(a, 0, b), (a, depth, b), (a, depth, d), (a, 0, d)], [(0, 1, 2, 3)])
            self.add(side, [(c, 0, b), (c, depth, b), (c, depth, d), (c, 0, d)], [(3, 2, 1, 0)])
            self.add(side, [(a, 0, b), (c, 0, b), (c, depth, b), (a, depth, b)], [(0, 1, 2, 3)])
            self.add(side, [(a, 0, d), (c, 0, d), (c, depth, d), (a, depth, d)], [(3, 2, 1, 0)])

    def frame(self, skin_, x0, z0, x1, z1, y=0.10, bar=0.05, columns=1, rows=1, deep=0.06):
        for i in range(columns + 1):
            x = x0 + (x1 - x0) * i / columns
            w = bar if i in (0, columns) else bar * 0.8
            low = min(max(x - w / 2, x0), x1 - w)
            self.box(skin_, low, z0, low + w, z1, y - deep / 2, y + deep / 2)
        for j in range(rows + 1):
            z = z0 + (z1 - z0) * j / rows
            w = bar if j in (0, rows) else bar * 0.8
            low = min(max(z - w / 2, z0), z1 - w)
            self.box(skin_, x0, low, x1, low + w, y - deep / 2 + 0.002, y + deep / 2 - 0.002)

    def build(self, name):
        for number, (skin_, (points, faces)) in enumerate(self.parts.items()):
            mesh = bpy.data.meshes.new(f"{name}.{number}")
            mesh.from_pydata(points, [], faces)
            mesh.materials.append(skin_.material)
            item = bpy.data.objects.new(mesh.name, mesh)
            bpy.context.scene.collection.objects.link(item)


class Bay:
    def __init__(self, sheet, x, z, size):
        self.sheet, self.x, self.z, self.size = sheet, x, z, size

    def box(self, s, x0, z0, x1, z1, y0, y1): self.sheet.box(s, self.x + x0, self.z + z0, self.x + x1, self.z + z1, y0, y1)
    def quad(self, s, x0, z0, x1, z1, y): self.sheet.quad(s, self.x + x0, self.z + z0, self.x + x1, self.z + z1, y)
    def disc(self, s, x, z, r, y): self.sheet.disc(s, self.x + x, self.z + z, r, y)
    def tube(self, s, a, b, r): self.sheet.tube(s, (self.x + a[0], a[1], self.z + a[2]), (self.x + b[0], b[1], self.z + b[2]), r)
    def frame(self, s, x0, z0, x1, z1, **k): self.sheet.frame(s, self.x + x0, self.z + z0, self.x + x1, self.z + z1, **k)
    def wall(self, s, openings, **k):
        moved = [(self.x + a, self.z + b, self.x + c, self.z + d) for a, b, c, d in openings]
        self.sheet.wall(s, self.x, self.z, self.x + self.size, self.z + self.size, moved, **k)

    def window(self, wall, frame, x0, z0, x1, z1, columns=2, rows=1, sill=None, bar=0.055, depth=0.2):
        self.quad(glass(), x0, z0, x1, z1, depth - 0.02)
        self.frame(frame, x0, z0, x1, z1, y=depth - 0.08, columns=columns, rows=rows, bar=bar)
        if sill:
            self.box(sill, x0 - 0.1, z0 - 0.09, x1 + 0.1, z0, -0.09, 0.05)

    def cooler(self, x, z, body=None):
        body = body or skin("cooler", (0.66, 0.66, 0.62), rough=0.5, wear=0.5)
        dark = skin("cooler.dark", (0.05, 0.05, 0.05), wear=0)
        self.box(body, x, z, x + 0.86, z + 0.58, -0.36, 0)
        self.disc(dark, x + 0.32, z + 0.29, 0.235, -0.362)
        for r in (0.07, 0.13, 0.19):
            for a in range(14):
                t0, t1 = a / 14 * math.tau, (a + 1) / 14 * math.tau
                self.tube(body, (x + 0.32 + math.cos(t0) * r, -0.37, z + 0.29 + math.sin(t0) * r), (x + 0.32 + math.cos(t1) * r, -0.37, z + 0.29 + math.sin(t1) * r), 0.007)
        for i in range(6):
            self.box(dark, x + 0.62, z + 0.09 + i * 0.075, x + 0.80, z + 0.12 + i * 0.075, -0.364, -0.35)
        self.box(skin("bracket", (0.12, 0.12, 0.12), wear=0), x + 0.04, z - 0.05, x + 0.82, z, -0.34, 0)

    def pipe(self, x, z0, z1, r=0.045, color=(0.42, 0.42, 0.40)):
        s = skin("pipe.%s" % (color,), color, rough=0.5, wear=0.4)
        self.tube(s, (x, -0.07, z0), (x, -0.07, z1), r)
        z = z0 + 0.4
        while z < z1:
            self.box(skin("bracket", (0.12, 0.12, 0.12), wear=0), x - r - 0.02, z, x + r + 0.02, z + 0.035, -0.13, 0)
            z += 1.1


def glass():
    return skin("glass", (0.004, 0.005, 0.007), rough=0.1, mask=(1, 0, 0), wear=0)


def metal(name="alloy", color=(0.55, 0.57, 0.58)):
    return skin("metal." + name, color, rough=0.45, metal=0.0, wear=0.2, mask=(0, 0, 0.5))


def panel_flat(bay, kind):
    wall = skin("panel", (0.60, 0.58, 0.53), wear=0.75)
    trim = skin("panel.trim", (0.46, 0.45, 0.42), wear=0.6)
    alloy, dark = metal(), metal("bronze", (0.10, 0.09, 0.08))
    clothes = [skin("cloth.%d" % i, c, wear=0, rough=0.95) for i, c in enumerate([(0.55, 0.08, 0.07), (0.08, 0.2, 0.42), (0.7, 0.68, 0.62), (0.62, 0.42, 0.08), (0.1, 0.32, 0.24)])]
    if kind == 6:
        bay.wall(wall, [(1.25, 1.35, 1.95, 1.95)])
        bay.quad(skin("vent.back", (0.02, 0.02, 0.02), wear=0), 1.25, 1.35, 1.95, 1.95, 0.16)
        for i in range(7):
            bay.box(alloy, 1.25, 1.37 + i * 0.085, 1.95, 1.41 + i * 0.085, 0.0, 0.1)
        bay.pipe(0.55, 0, BAY)
        bay.pipe(0.72, 0, BAY, 0.03, (0.3, 0.3, 0.32))
        bay.pipe(2.6, 0, BAY, 0.05, (0.52, 0.5, 0.44))
        return bay.box(trim, 0, 0, BAY, 0.14, -0.05, 0)
    if kind == 7:
        bay.wall(wall, [(1.1, 0.2, 2.1, 3.0)])
        bay.window(wall, dark, 1.1, 0.2, 2.1, 3.0, columns=2, rows=5)
        return bay.box(trim, 0, 0, BAY, 0.14, -0.05, 0)
    x0, x1, z0, z1 = [(0.7, 2.5, 0.95, 2.45), (0.45, 2.05, 0.95, 2.45), (0.8, 2.4, 0.95, 2.45), (0.6, 2.6, 0.95, 2.55), (0.7, 2.5, 0.95, 2.4), (0.45, 2.75, 0.9, 2.5)][kind]
    bay.wall(wall, [(x0, z0, x1, z1)])
    bay.window(wall, alloy if kind % 2 == 0 else dark, x0, z0, x1, z1, columns=[2, 2, 4, 3, 2, 3][kind], rows=[1, 2, 1, 1, 2, 1][kind], sill=trim)
    bay.box(trim, 0, 0, BAY, 0.14, -0.05, 0)
    if kind == 1:
        bay.cooler(2.2, 0.32)
        bay.pipe(2.95, 0, BAY, 0.028, (0.62, 0.6, 0.56))
    if kind == 2:
        cage = metal("cage", (0.30, 0.31, 0.31))
        for i in range(11):
            x = x0 - 0.1 + (x1 - x0 + 0.2) * i / 10
            bay.tube(cage, (x, -0.42, z0 - 0.12), (x, -0.42, z1 + 0.1), 0.013)
        for z in (z0 - 0.12, (z0 + z1) / 2, z1 + 0.1):
            bay.box(cage, x0 - 0.12, z - 0.015, x1 + 0.12, z + 0.015, -0.44, -0.40)
        green = skin("pots", (0.05, 0.16, 0.04), wear=0.5)
        for i in range(7):
            bay.disc(green, x0 + 0.1 + i * 0.25, z0 + random.uniform(0.02, 0.16), random.uniform(0.1, 0.18), -0.3 + i * 0.01)
        bay.box(skin("trough", (0.35, 0.14, 0.08), wear=0.3), x0, z0 - 0.12, x1, z0 + 0.03, -0.4, -0.2)
    if kind == 3:
        hood = skin("hood", (0.10, 0.28, 0.25), wear=0.5, pattern="ribs", scale=2.4, bump=0.03)
        bay.box(hood, x0 - 0.15, z1 + 0.08, x1 + 0.15, z1 + 0.26, -0.62, 0)
    if kind == 4:
        bay.cooler(0.75, 0.3)
        bay.pipe(0.3, 0, BAY, 0.05)
    if kind == 5:
        rail = metal("cage", (0.30, 0.31, 0.31))
        for y in (-0.45, -0.60):
            bay.tube(rail, (x0 - 0.1, y, z0 + 0.95), (x1 + 0.1, y, z0 + 0.95), 0.012)
        x = x0
        while x < x1 - 0.3:
            w, h = random.uniform(0.26, 0.5), random.uniform(0.45, 0.85)
            bay.quad(random.choice(clothes), x, z0 + 0.94 - h, x + w, z0 + 0.94, -0.45 - random.uniform(0, 0.14))
            x += w + random.uniform(0.04, 0.22)


def brickwork(bay, kind):
    wall = skin("brick", (0.36, 0.13, 0.085), second=(0.24, 0.085, 0.06), pattern="brick", bump=0.008, wear=0.55)
    stone = skin("brick.stone", (0.56, 0.52, 0.45), wear=0.6)
    frame = skin("sash", (0.055, 0.075, 0.075), rough=0.5, wear=0.2)
    pale = skin("sash.pale", (0.62, 0.60, 0.54), rough=0.5, wear=0.5)
    if kind == 6:
        bay.wall(wall, [])
        bay.pipe(0.9, 0, BAY, 0.055, (0.09, 0.09, 0.09))
        bay.box(metal("cage", (0.30, 0.31, 0.31)), 1.7, 1.2, 2.3, 2.1, -0.16, 0)
        return
    if kind == 7:
        bay.wall(wall, [(0.95, 0.7, 2.25, 2.5)])
        bay.box(skin("infill", (0.30, 0.15, 0.11), second=(0.34, 0.2, 0.15), pattern="brick", bump=0.006, wear=0.6), 0.95, 0.7, 2.25, 2.5, 0.08, 0.2)
        return bay.box(stone, 0.85, 2.5, 2.35, 2.76, -0.05, 0.02)
    holes = [[(0.95, 0.7, 2.25, 2.6)], [(0.35, 0.7, 1.4, 2.6), (1.8, 0.7, 2.85, 2.6)], [(0.95, 0.7, 2.25, 2.6)], [(0.6, 0.7, 2.6, 2.6)],
             [(0.35, 0.7, 1.4, 2.6), (1.8, 0.7, 2.85, 2.6)], [(0.95, 0.7, 2.25, 2.6)]][kind]
    bay.wall(wall, holes)
    for x0, z0, x1, z1 in holes:
        bay.window(wall, pale if kind in (2, 4) else frame, x0, z0, x1, z1, columns=[1, 1, 2, 3, 2, 2][kind], rows=[2, 2, 3, 2, 4, 2][kind], sill=stone)
        bay.box(stone, x0 - 0.12, z1, x1 + 0.12, z1 + 0.24, -0.045, 0.02)
        bay.box(stone, (x0 + x1) / 2 - 0.12, z1 - 0.01, (x0 + x1) / 2 + 0.12, z1 + 0.30, -0.08, 0.02)
    if kind == 5:
        bay.cooler(1.15, 0.72, skin("cooler.old", (0.5, 0.47, 0.4), wear=0.7))


def mosaic(bay, kind):
    wall = skin("mosaic", (0.34, 0.46, 0.40), second=(0.42, 0.52, 0.45), pattern="tile", bump=0.003, wear=0.6, rough=0.35, mask=(0, 0, 0.25))
    band = skin("mosaic.band", (0.62, 0.58, 0.48), second=(0.55, 0.50, 0.41), pattern="tile", bump=0.003, wear=0.6, rough=0.35)
    alloy, dark = metal(), metal("bronze", (0.10, 0.09, 0.08))
    if kind == 6:
        bay.wall(wall, [])
        bay.pipe(1.0, 0, BAY, 0.05, (0.55, 0.52, 0.44))
        bay.pipe(1.16, 0, BAY, 0.05, (0.55, 0.52, 0.44))
        bay.cooler(1.7, 0.6)
        bay.cooler(1.7, 1.8)
        return bay.box(band, 0, 0, BAY, 0.3, -0.03, 0)
    if kind == 7:
        bay.wall(wall, [(0.5, 0.5, 2.7, 2.7)])
        block = skin("block", (0.45, 0.5, 0.5), wear=0.5)
        bay.quad(glass(), 0.5, 0.5, 2.7, 2.7, 0.18)
        for i in range(9):
            for j in range(9):
                if (i + j) % 2 == 0:
                    bay.box(block, 0.5 + i * 0.2444, 0.5 + j * 0.2444, 0.5 + (i + 1) * 0.2444, 0.5 + (j + 1) * 0.2444, 0.0, 0.12)
        return bay.box(band, 0, 0, BAY, 0.3, -0.03, 0)
    x0, x1 = [(0.4, 2.8), (0.4, 2.8), (0.7, 2.5), (0.4, 2.8), (0.3, 2.0), (0.4, 2.8)][kind]
    z0, z1 = 0.95, 2.6
    bay.wall(wall, [(x0, z0, x1, z1)])
    bay.window(wall, dark if kind in (1, 4) else alloy, x0, z0, x1, z1, columns=[3, 4, 2, 2, 2, 4][kind], rows=[1, 2, 2, 1, 1, 1][kind], sill=band)
    bay.box(band, 0, 0, BAY, 0.3, -0.03, 0)
    if kind == 1:
        cage = metal("cage", (0.30, 0.31, 0.31))
        for i in range(13):
            x = x0 + (x1 - x0) * i / 12
            bay.tube(cage, (x, -0.14, z0), (x, -0.14, z1), 0.012)
        for z in (z0 + 0.02, 1.5, 2.05, z1 - 0.02):
            bay.box(cage, x0 - 0.05, z - 0.014, x1 + 0.05, z + 0.014, -0.16, -0.12)
    if kind == 3:
        bay.box(skin("hood.red", (0.42, 0.06, 0.05), wear=0.5, pattern="ribs", scale=2.4, bump=0.03), x0 - 0.1, z1 + 0.05, x1 + 0.1, z1 + 0.2, -0.55, 0)
    if kind == 4:
        bay.cooler(2.18, 1.0)
        bay.pipe(2.12, 0, BAY, 0.03)


def ribbon(bay, kind):
    steel = skin("ribbon", (0.48, 0.50, 0.52), rough=0.4, wear=0.35, mask=(0, 0, 0.45))
    seam = skin("ribbon.seam", (0.10, 0.11, 0.12), wear=0)
    dark = metal("bronze", (0.10, 0.09, 0.08))
    if kind == 7:
        bay.wall(steel, [])
        for i in range(24):
            bay.box(skin("louvre", (0.24, 0.25, 0.27), wear=0.4), 0.15, 0.3 + i * 0.11, 3.05, 0.35 + i * 0.11, -0.07, 0.0)
        return
    z0, z1 = (1.05, 2.85) if kind != 5 else (0.75, 2.95)
    bay.wall(steel, [(0, z0, BAY, z1)], depth=0.16)
    bay.quad(glass(), 0, z0, BAY, z1, 0.14)
    columns = [3, 2, 3, 2, 4, 2, 3][kind]
    for i in range(columns):
        x = BAY * i / columns
        bay.box(dark, max(0, x - 0.035), z0, x + 0.035, z1, -0.02, 0.12)
    bay.box(dark, BAY - 0.035, z0, BAY, z1, -0.02, 0.12)
    for z in (z0, z1 - 0.06):
        bay.box(dark, 0, z, BAY, z + 0.06, 0.02, 0.12)
    if kind in (4, 6):
        bay.box(dark, 0, z1 - 0.5, BAY, z1 - 0.45, 0.02, 0.12)
    if kind in (1, 2, 4):
        blind = skin("blind", (0.60, 0.58, 0.52), wear=0.2, mask=(0, 0.35, 0))
        for i in range(columns):
            drop = [0.0, 0.55, 1.1, 0.3][(i + kind) % 4]
            a, b = BAY * i / columns + 0.05, BAY * (i + 1) / columns - 0.05
            k = 0
            while k * 0.06 < drop:
                bay.box(blind, a, z1 - 0.10 - k * 0.06, b, z1 - 0.062 - k * 0.06, 0.125, 0.135)
                k += 1
    for z in (0.02, 0.98):
        bay.box(seam, 0, z, BAY, z + 0.025, -0.004, 0.01)
    bay.box(seam, 1.59, 0.0, 1.61, z0, -0.004, 0.01)
    if kind == 5:
        bay.box(skin("strip.white", (1.0, 0.82, 0.58), glow=1.2, mask=(0, 1, 0), wear=0), 0, 0.30, BAY, 0.37, -0.03, 0)


def curtain(bay, kind):
    spandrel = skin("spandrel", (0.050, 0.065, 0.080), rough=0.2, wear=0.1, mask=(0, 0, 1))
    rib = metal("graphite", (0.16, 0.17, 0.185))
    bright = metal("alloy", (0.55, 0.57, 0.58))
    low = 0.62
    bay.quad(spandrel, 0, 0, BAY, low, 0)
    if kind == 7:
        bay.quad(spandrel, 0, low, BAY, BAY, 0)
        for i in range(17):
            bay.box(rib, 0.04, low + 0.05 + i * 0.15, BAY - 0.04, low + 0.10 + i * 0.15, -0.05, 0)
    else:
        bay.quad(glass(), 0, low, BAY, BAY, 0.0)
    columns = [2, 2, 3, 4, 2, 1, 3, 2][kind]
    for i in range(columns + 1):
        x = BAY * i / columns
        deep = -0.24 if kind == 3 else -0.07
        bay.box(bright if kind in (1, 3) else rib, max(0, x - 0.03), 0, min(BAY, x + 0.03), BAY, deep, 0.01)
    bay.box(rib, 0, low - 0.03, BAY, low + 0.03, -0.06, 0.01)
    bay.box(rib, 0, 0, BAY, 0.04, -0.05, 0.01)
    if kind == 4:
        bay.box(skin("strip.cyan", (0.25, 0.85, 1.0), glow=1.2, mask=(0, 1, 0), wear=0), 0, 0.26, BAY, 0.34, -0.09, 0)
    if kind == 5:
        bay.box(skin("strip.white", (1.0, 0.82, 0.58), glow=1.2, mask=(0, 1, 0), wear=0), 0, 0.10, BAY, 0.18, -0.09, 0)
    if kind == 6:
        bay.box(rib, 0, 2.35, BAY, 2.40, -0.05, 0.01)


def terrace(bay, kind):
    render = skin("render", (0.66, 0.65, 0.62), wear=0.45)
    wood = skin("wood", (0.27, 0.135, 0.065), wear=0.4, pattern="ribs", scale=3.6, bump=0.02)
    dark = metal("bronze", (0.10, 0.09, 0.08))
    if kind in (6, 7):
        bay.wall(render, [] if kind == 6 else [(1.2, 0.5, 2.0, 2.8)])
        if kind == 7:
            bay.window(render, dark, 1.2, 0.5, 2.0, 2.8, columns=1, rows=2)
        else:
            bay.box(wood, 0.9, 0, 2.3, BAY, -0.05, 0)
        return
    x0, x1 = [(0.2, 3.0), (0.2, 2.1), (1.1, 3.0), (0.2, 3.0), (0.2, 2.1), (0.5, 2.7)][kind]
    z1 = 2.65
    bay.wall(render, [(x0, 0.06, x1, z1)], depth=0.3)
    bay.window(render, dark, x0, 0.06, x1, z1, columns=[3, 2, 2, 4, 2, 3][kind], rows=1, depth=0.28)
    if kind in (1, 4):
        bay.box(wood, 2.15, 0, 3.15, BAY, -0.05, 0)
    if kind == 2:
        bay.box(wood, 0.05, 0, 1.05, BAY, -0.05, 0)
    lamp = skin("sconce", (1.0, 0.72, 0.42), glow=2.0, mask=(0, 1, 0), wear=0)
    if kind in (1, 2, 5):
        x = {1: 2.62, 2: 0.55, 5: 0.25}[kind]
        bay.box(lamp, x - 0.05, 1.9, x + 0.05, 2.15, -0.13, -0.05)


def masonry(bay, kind):
    stone = skin("ashlar", (0.50, 0.44, 0.34), second=(0.45, 0.39, 0.30), pattern="stone", bump=0.015, wear=0.6)
    trim = skin("ashlar.trim", (0.58, 0.51, 0.40), wear=0.5)
    dark = metal("bronze", (0.10, 0.09, 0.08))
    if kind == 7:
        bay.wall(stone, [])
    else:
        holes = [[(0.95, 0.45, 2.25, 2.85)], [(0.45, 0.45, 1.35, 2.85), (1.85, 0.45, 2.75, 2.85)], [(0.95, 0.45, 2.25, 2.85)], [(0.7, 0.45, 2.5, 2.85)],
                 [(0.95, 0.9, 2.25, 2.5)], [(0.45, 0.45, 1.35, 2.85), (1.85, 0.45, 2.75, 2.85)], [(0.7, 0.45, 2.5, 2.85)]][kind]
        bay.wall(stone, holes, depth=0.3)
        for x0, z0, x1, z1 in holes:
            bay.window(stone, dark, x0, z0, x1, z1, columns=[2, 1, 2, 3, 2, 2, 3][kind], rows=[3, 3, 4, 3, 2, 4, 4][kind], sill=trim, depth=0.28)
            bay.box(trim, x0 - 0.14, z1, x1 + 0.14, z1 + 0.16, -0.09, 0)
            for side in (x0 - 0.12, x1):
                bay.box(trim, side, z0, side + 0.12, z1, -0.05, 0.02)
        if kind in (2, 5):
            bronze = skin("spandrel.bronze", (0.13, 0.17, 0.13), wear=0.5)
            for x0, z0, x1, z1 in holes:
                for i in range(5):
                    x = x0 + (x1 - x0) * (i + 0.2) / 5
                    bay.box(bronze, x, 0.03, x + (x1 - x0) / 9, 0.33, -0.03, 0)
    for x in (0, BAY - 0.2):
        bay.box(trim, x, 0, x + 0.2, BAY, -0.12, 0)


def works(bay, kind):
    ribs = skin("corrugated", (0.36, 0.40, 0.42), wear=0.7, pattern="ribs", scale=2.0, bump=0.04)
    raw = skin("raw", (0.40, 0.39, 0.37), wear=0.8)
    dark = metal("bronze", (0.10, 0.09, 0.08))
    void = skin("void", (0.02, 0.02, 0.022), wear=0)
    if kind == 0:
        bay.wall(ribs, [(0.4, 0.9, 2.8, 2.7)])
        bay.window(ribs, dark, 0.4, 0.9, 2.8, 2.7, columns=5, rows=3, bar=0.045)
    elif kind == 1:
        bay.wall(ribs, [])
    elif kind == 2:
        bay.wall(raw, [(0, 1.05, BAY, 2.75)], depth=0.4)
        bay.quad(void, 0, 1.05, BAY, 2.75, 1.6)
        bay.box(raw, 0, 2.75, BAY, 2.8, 0, 1.6)
        lamp = skin("deck.lamp", (0.85, 0.95, 1.0), glow=3.0, mask=(0, 1, 0), wear=0)
        bay.box(lamp, 0.9, 2.66, 2.3, 2.72, 0.7, 0.8)
        bay.box(raw, 1.5, 1.05, 1.75, 2.75, 0.9, 1.1)
    elif kind == 3:
        bay.wall(raw, [])
        for x in (0.8, 2.4):
            for z in (0.8, 2.4):
                bay.disc(void, x, z, 0.035, -0.004)
        bay.box(skin("raw.seam", (0.2, 0.2, 0.19), wear=0), 0, 1.59, BAY, 1.61, -0.003, 0.01)
    elif kind == 4:
        bay.wall(raw, [(0.5, 0.4, 2.7, 2.8)])
        bay.quad(void, 0.5, 0.4, 2.7, 2.8, 0.18)
        for i in range(20):
            bay.box(metal("cage", (0.30, 0.31, 0.31)), 0.5, 0.42 + i * 0.12, 2.7, 0.47 + i * 0.12, 0, 0.12)
    elif kind == 5:
        bay.wall(raw, [(0.4, 0.8, 2.8, 2.6)])
        bay.window(raw, dark, 0.4, 0.8, 2.8, 2.6, columns=4, rows=4, bar=0.04)
    elif kind == 6:
        bay.wall(raw, [])
        for i, x in enumerate((0.5, 0.75, 1.0, 2.5)):
            bay.pipe(x, 0, BAY, 0.05 + 0.02 * (i % 2), (0.34, 0.33, 0.30))
        bay.box(metal("cage", (0.30, 0.31, 0.31)), 1.4, 1.0, 2.1, 2.2, -0.22, 0)
    else:
        bay.wall(skin("plaster", (0.42, 0.40, 0.37), wear=0.9), [])


def storefront(bay, kind):
    S = SHOP
    alloy, dark = metal(), metal("bronze", (0.10, 0.09, 0.08))
    stone = skin("plinth", (0.20, 0.19, 0.18), wear=0.5)
    fascia_low = 3.35
    colors = [(0.62, 0.62, 0.60), (0.20, 0.09, 0.045), (0.10, 0.17, 0.12), (0.34, 0.33, 0.31), (0.36, 0.36, 0.35), (0.04, 0.035, 0.05), (0.60, 0.55, 0.48), (0.50, 0.55, 0.52),
              (0.30, 0.05, 0.045), (0.06, 0.055, 0.12), (0.50, 0.55, 0.60), (0.24, 0.24, 0.25), (0.40, 0.29, 0.14), (0.10, 0.17, 0.30), (0.42, 0.40, 0.37), (0.33, 0.33, 0.32)]
    face = skin("shop.%d" % kind, colors[kind], wear=0.45 if kind not in (5, 9) else 0.2, rough=0.5)
    pier = 0.22
    bay.box(face, 0, fascia_low, S, S, -0.10, 0.02)
    bay.box(dark, 0, fascia_low - 0.06, S, fascia_low, -0.14, 0.02)
    bay.box(face, 0, 0, pier, fascia_low, -0.06, 0.1)
    bay.box(face, S - pier, 0, S, fascia_low, -0.06, 0.1)
    a, b, top = pier, S - pier, fascia_low - 0.06
    bay.quad(skin("behind", (0.012, 0.012, 0.014), wear=0), 0, 0, S, fascia_low, 0.7)

    def pane(x0, z0, x1, z1, columns=1, rows=1, frame=alloy, y=0.1):
        bay.quad(glass(), x0, z0, x1, z1, y + 0.03)
        bay.frame(frame, x0, z0, x1, z1, y=y, columns=columns, rows=rows, bar=0.055)

    def shutter(x0, z0, x1, z1, tone):
        slats = skin("shutter.%s" % (tone,), tone, wear=0.6, rough=0.45)
        z = z0
        while z < z1 - 0.01:
            bay.box(slats, x0, z, x1, min(z + 0.085, z1), 0.02, 0.06)
            bay.box(dark, x0, z + 0.085, x1, min(z + 0.10, z1), 0.045, 0.06)
            z += 0.10

    def poster(x0, z0, x1, z1, color, second, y=0.06):
        bay.quad(skin("poster.%s" % (color,), color, wear=0.05, mask=(0, 0.3, 0)), x0, z0, x1, z1, y)
        w, h = x1 - x0, z1 - z0
        bay.quad(skin("poster.%s" % (second,), second, wear=0.05, mask=(0, 0.3, 0)), x0 + w * 0.12, z0 + h * 0.45, x1 - w * 0.12, z1 - h * 0.1, y - 0.003)
        for i in range(3):
            bay.quad(skin("poster.ink", (0.85, 0.85, 0.82), wear=0, mask=(0, 0.3, 0)), x0 + w * 0.12, z0 + h * (0.09 + i * 0.11), x0 + w * (0.5 + 0.15 * i), z0 + h * (0.14 + i * 0.11), y - 0.003)

    if kind == 0:
        bay.box(stone, a, 0, b, 0.28, 0.02, 0.1)
        pane(a, 0.28, 1.55, top, 1, 1)
        pane(1.55, 0.02, 3.05, top - 0.55, 2, 1)
        pane(1.55, top - 0.55, 3.05, top, 2, 1)
        pane(3.05, 0.28, b, top, 1, 1)
        poster(0.36, 0.5, 0.92, 1.3, (0.75, 0.12, 0.05), (0.95, 0.75, 0.2))
        poster(3.5, 0.5, 4.2, 1.1, (0.05, 0.35, 0.6), (0.9, 0.9, 0.88))
        bay.box(skin("strip.shop", (0.9, 0.95, 1.0), glow=1.6, mask=(0, 1, 0), wear=0), a, top - 0.03, b, top + 0.03, -0.12, -0.02)
    elif kind == 1:
        timber = skin("timber", (0.23, 0.11, 0.05), wear=0.4)
        bay.box(timber, a, 0, b, 0.75, 0.0, 0.1)
        for i in range(14):
            bay.box(dark, a + 0.05 + i * 0.3, 0.06, a + 0.09 + i * 0.3, 0.70, -0.015, 0.0)
        pane(a, 0.75, 2.75, top, 5, 3, timber)
        pane(2.75, 0.02, b, top - 0.5, 1, 1, timber)
        pane(2.75, top - 0.5, b, top, 3, 1, timber)
        cloth = skin("noren", (0.42, 0.045, 0.035), wear=0.1, mask=(0, 0.25, 0))
        for i in range(4):
            bay.quad(cloth, 2.80 + i * 0.395, 1.75, 3.17 + i * 0.395, 2.5, -0.04)
    elif kind == 2:
        green = skin("tea.frame", (0.045, 0.10, 0.07), wear=0.25)
        bay.box(green, a, 0, b, 0.55, 0.0, 0.1)
        for x0 in (0.35, 1.55, 3.3):
            bay.box(face, x0, 0.12, x0 + 0.9, 0.44, -0.02, 0)
        pane(a, 0.55, 1.95, top, 2, 2, green)
        pane(1.95, 0.02, 2.9, top, 1, 1, green)
        pane(2.9, 0.55, b, top, 2, 2, green)
    elif kind == 3:
        shutter(a, 0, b, top, (0.36, 0.38, 0.39))
        paper = [(0.62, 0.58, 0.48), (0.60, 0.16, 0.08), (0.12, 0.24, 0.42), (0.62, 0.46, 0.10)]
        for i in range(9):
            x, z, w = random.uniform(a, b - 0.5), random.uniform(0.7, 1.9), random.uniform(0.18, 0.36)
            bay.quad(skin("paste.%d" % (i % 4), paper[i % 4], wear=0.5), x, z, x + w, z + w * 1.35, 0.012 - i * 0.0006)
            bay.quad(skin("paste.ink", (0.05, 0.05, 0.055), wear=0.3), x + w * 0.15, z + w * 0.9, x + w * 0.85, z + w * 1.15, 0.011 - i * 0.0006)
    elif kind == 4:
        shutter(a, 2.75, b, top, (0.42, 0.42, 0.40))
        bay.quad(glass(), a, 0, b, 2.75, 0.6)
        for x in (a, b - 0.08):
            bay.box(skin("hazard", (0.75, 0.5, 0.03), wear=0.4), x, 0, x + 0.08, 2.75, -0.02, 0.3)
    elif kind == 5:
        bay.box(face, a, 0, 1.35, top, 0.0, 0.1)
        bay.box(face, 3.2, 0, b, top, 0.0, 0.1)
        pane(1.35, 0.02, 3.2, top - 0.6, 2, 1, dark)
        neon = skin("bar.neon", (1.0, 0.10, 0.42), glow=3.0, mask=(0, 1, 0), wear=0)
        for x0, z0, x1, z1 in [(1.22, 0.05, 1.27, 2.85), (3.28, 0.05, 3.33, 2.85), (1.22, 2.85, 3.33, 2.90)]:
            bay.box(neon, x0, z0, x1, z1, -0.05, -0.01)
        blue = skin("bar.blue", (0.10, 0.45, 1.0), glow=3.0, mask=(0, 1, 0), wear=0)
        for i in range(3):
            bay.box(blue, 0.45 + i * 0.2, 0.6, 0.48 + i * 0.2, 2.6 - i * 0.4, -0.05, -0.01)
            bay.box(blue, 4.12 - i * 0.2, 0.6, 4.15 - i * 0.2, 2.6 - i * 0.4, -0.05, -0.01)
    elif kind == 6:
        bay.box(face, a, 0, b, 0.3, 0.0, 0.1)
        pane(a, 0.3, 2.95, top, 1, 1, dark)
        pane(2.95, 0.02, b, top - 0.45, 1, 1, dark)
        pane(2.95, top - 0.45, b, top, 1, 1, dark)
    elif kind == 7:
        pane(a, 0.02, 1.6, top, 1, 2)
        pane(1.6, 0.02, 3.0, top, 2, 2)
        pane(3.0, 0.02, b, top, 1, 2)
        cross = skin("cross", (0.05, 0.85, 0.30), glow=2.2, mask=(0, 1, 0), wear=0)
        bay.box(cross, 0.62, 1.5, 0.82, 2.2, -0.02, 0.0)
        bay.box(cross, 0.37, 1.75, 1.07, 1.95, -0.021, 0.0)
    elif kind == 8:
        bay.box(face, a, 0, 1.0, top, 0.0, 0.1)
        pane(1.0, 0.7, 3.1, top, 1, 1, dark)
        bay.box(face, 1.0, 0, 3.1, 0.7, 0.0, 0.1)
        pane(3.1, 0.02, b, top, 1, 1, dark)
        for i in range(7):
            tone = [(0.75, 0.05, 0.04), (0.85, 0.85, 0.85), (0.05, 0.12, 0.6)][i % 3]
            bay.box(skin("pole.%d" % (i % 3), tone, glow=0.9, mask=(0, 0.8, 0), wear=0), 0.52, 1.1 + i * 0.2, 0.72, 1.3 + i * 0.2, -0.26, -0.06)
    elif kind == 9:
        pane(a, 0.02, b, top - 0.4, 4, 1, dark)
        for i in range(12):
            tone = [(1.0, 0.12, 0.35), (0.15, 0.8, 1.0), (1.0, 0.72, 0.1), (0.5, 0.25, 1.0)][i % 4]
            bay.box(skin("arcade.%d" % (i % 4), tone, glow=2.4, mask=(0, 1, 0), wear=0), a + 0.04 + i * 0.345, top - 0.36, a + 0.32 + i * 0.345, top - 0.04, -0.05, 0.0)
    elif kind == 10:
        bay.box(stone, a, 0, b, 0.45, 0.0, 0.1)
        pane(a, 0.45, 3.25, top, 3, 1)
        pane(3.25, 0.02, b, top, 1, 1)
        poster(0.4, 0.6, 1.2, 1.0, (0.1, 0.45, 0.75), (0.85, 0.9, 0.95))
    elif kind in (11, 12):
        frame = dark if kind == 11 else skin("brass", (0.52, 0.34, 0.10), rough=0.3, wear=0.2, mask=(0, 0, 0.7))
        pane(a, 0.02, 1.35, top, 1, 3, frame)
        pane(1.35, 0.02, 3.25, 2.55, 2, 1, frame)
        pane(1.35, 2.55, 3.25, top, 2, 1, frame)
        pane(3.25, 0.02, b, top, 1, 3, frame)
        bay.box(frame, 1.15, 2.60, 3.45, 2.76, -0.9, 0.1)
        bay.box(skin("canopy.light", (1.0, 0.84, 0.6), glow=1.4, mask=(0, 1, 0), wear=0), 1.2, 2.585, 3.4, 2.60, -0.86, 0.0)
    elif kind == 13:
        bay.box(face, a, 0, 2.2, top, 0.0, 0.1)
        bay.box(dark, 0.7, 0.75, 1.7, 2.1, -0.04, 0.0)
        bay.box(skin("atm", (0.25, 0.65, 1.0), glow=1.6, mask=(0, 1, 0), wear=0), 0.85, 1.35, 1.55, 1.85, -0.05, 0)
        pane(2.2, 0.02, b, top, 2, 1)
    elif kind == 14:
        bay.wall(face, [], depth=0.1)
        door = skin("door", (0.10, 0.17, 0.17), wear=0.5)
        bay.box(door, 0.7, 0, 1.75, 2.25, -0.03, 0.02)
        bay.box(alloy, 1.58, 1.0, 1.66, 1.12, -0.07, -0.02)
        for i in range(3):
            bay.box(metal("cage", (0.30, 0.31, 0.31)), 2.4 + i * 0.55, 1.1, 2.85 + i * 0.55, 1.75, -0.16, 0)
        bay.pipe(2.2, 0, top, 0.04)
        bay.box(skin("sconce", (1.0, 0.72, 0.42), glow=2.0, mask=(0, 1, 0), wear=0), 1.1, 2.4, 1.35, 2.55, -0.14, 0)
    else:
        bay.wall(face, [(0.55, 0, 4.05, 3.0)], depth=0.1)
        shutter(0.55, 1.75, 4.05, 3.0, (0.18, 0.24, 0.30))
        bay.quad(glass(), 0.55, 0, 4.05, 1.75, 0.5)
        for x in (0.45, 4.05):
            bay.box(skin("hazard", (0.75, 0.5, 0.03), wear=0.4), x, 0, x + 0.1, 3.0, -0.04, 0.05)


    def note(x, z, w, h, color, mark=(0.92, 0.90, 0.84)):
        bay.quad(skin("note.%s" % (color,), color, wear=0.05, mask=(0, 0.16, 0)), x, z, x + w, z + h, 0.045)
        for i in range(3):
            bay.quad(skin("note.%s" % (mark,), mark, wear=0, mask=(0, 0.16, 0)), x + w * 0.12, z + h * (0.16 + 0.27 * i), x + w * (0.88 - 0.18 * (i % 2)), z + h * (0.28 + 0.27 * i), 0.042)

    chrome = skin("handle", (0.55, 0.55, 0.56), rough=0.2, metal=0.6, wear=0, mask=(0, 0, 1))
    red, gold, teal = (0.62, 0.04, 0.03), (0.75, 0.46, 0.05), (0.03, 0.28, 0.34)
    doors = {0: (2.3, 0.10), 1: (4.0, 0.0), 2: (2.75, 0.0), 6: (3.12, 0.0), 7: (2.3, 0.10), 8: (3.25, 0.0), 10: (3.4, 0.0), 11: (2.3, 0.10), 12: (2.3, 0.10), 13: (3.29, 0.10)}
    if kind in doors:
        x, gap = doors[kind]
        for side in ((-1, 1) if gap else (0,)):
            bay.box(chrome, x + side * gap - 0.015, 0.85, x + side * gap + 0.015, 1.45, 0.0, 0.03)
    if kind == 0:
        for i in range(4):
            note(3.12 + i * 0.30, 2.55, 0.25, 0.36, [red, gold, teal, red][i])
        note(0.98, 0.55, 0.34, 0.5, teal)
    elif kind == 1:
        for i in range(6):
            note(0.42 + i * 0.36, 2.72, 0.28, 0.40, [red, (0.70, 0.62, 0.44)][i % 2], (0.12, 0.02, 0.01) if i % 2 else (0.92, 0.9, 0.84))
    elif kind == 2:
        note(0.40, 0.72, 0.42, 0.62, gold, (0.10, 0.03, 0.01))
        note(3.62, 0.72, 0.52, 0.40, red)
    elif kind == 6:
        for i in range(3):
            note(0.42 + i * 0.52, 2.55, 0.42, 0.42, red)
        note(2.32, 0.42, 0.46, 0.66, (0.70, 0.68, 0.62), (0.05, 0.05, 0.06))
    elif kind == 7:
        note(3.25, 1.75, 0.44, 0.62, teal)
        note(3.78, 1.75, 0.44, 0.62, red)
        note(1.12, 0.30, 0.36, 0.5, gold, (0.1, 0.04, 0.01))
    elif kind == 8:
        note(1.12, 0.82, 0.40, 0.56, (0.70, 0.68, 0.62), (0.05, 0.05, 0.06))
        note(2.52, 2.42, 0.46, 0.60, gold, (0.1, 0.03, 0.01))
    elif kind == 9:
        note(0.40, 1.9, 0.44, 0.66, red)
        note(3.80, 1.9, 0.44, 0.66, teal)
    elif kind == 10:
        note(2.62, 2.40, 0.44, 0.56, red)
        note(3.52, 2.30, 0.50, 0.36, teal)
    elif kind == 13:
        note(0.55, 2.35, 1.3, 0.55, teal)


TILE = 2.56


def striped(bay, tones, width=0.32, sag=True):
    count = int(TILE / width)
    for i in range(count):
        bay.quad(skin("stripe.%s" % (tones[i % len(tones)],), tones[i % len(tones)], wear=0.35, rough=0.9), i * width, 0, (i + 1) * width, TILE, 0)
    if sag:
        bay.box(skin("hem", (0.7, 0.68, 0.6), wear=0.3), 0, 0, TILE, 0.05, -0.02, 0)


def vending(bay, body, light):
    bay.quad(skin("vend.%s" % (body,), body, wear=0.15, glow=0.10), 0, 0, TILE, TILE, 0)
    bay.quad(skin("vend.cold", (0.10, 0.16, 0.20), glow=0.6, wear=0), 0.14, 0.86, TILE - 0.14, TILE - 0.42, -0.01)
    drinks = [(0.62, 0.05, 0.03), (0.04, 0.24, 0.55), (0.75, 0.42, 0.03), (0.05, 0.34, 0.13), (0.70, 0.70, 0.66), (0.35, 0.10, 0.03), (0.50, 0.08, 0.28)]
    for row in range(4):
        z = 0.92 + row * 0.31
        bay.box(skin("vend.rail", (0.75, 0.85, 0.92), glow=1.2, wear=0), 0.14, z - 0.035, TILE - 0.14, z - 0.015, -0.03, 0)
        for i in range(11):
            tone, x = drinks[(i // 2 + row * 3) % 7], 0.21 + i * 0.198
            bay.box(skin("bottle.%s" % (tone,), tone, glow=0.42, wear=0.1), x, z, x + 0.125, z + 0.165, -0.04, -0.012)
            bay.box(skin("bottle.%s" % (tone,), tone, glow=0.42, wear=0.1), x + 0.035, z + 0.165, x + 0.09, z + 0.225, -0.035, -0.012)
            bay.quad(skin("bottle.label", (0.85, 0.84, 0.78), glow=0.4, wear=0), x + 0.012, z + 0.055, x + 0.113, z + 0.105, -0.042)
            bay.quad(skin("price", (0.95, 0.35, 0.10), glow=0.8, wear=0), x + 0.02, z - 0.03, x + 0.07, z - 0.018, -0.032)
    bay.quad(skin("vend.title.%s" % (light,), light, glow=1.0, wear=0), 0.14, TILE - 0.34, TILE - 0.14, TILE - 0.08, -0.01)
    for i in range(3):
        bay.sheet.disc(skin("vend.%s" % (body,), body, wear=0.15, glow=0.10), bay.x + 0.36 + i * 0.26, bay.z + TILE - 0.21, 0.085, -0.014)
    bay.box(skin("vend.dark", (0.012, 0.012, 0.015), wear=0), 0.22, 0.18, 1.55, 0.52, -0.02, 0)
    bay.box(skin("vend.coin", (0.30, 0.30, 0.32), wear=0.1), 1.78, 0.26, 2.32, 0.76, -0.03, 0)
    bay.quad(skin("vend.lcd", (0.05, 0.9, 0.45), glow=1.2, wear=0), 1.86, 0.56, 2.24, 0.68, -0.034)
    bay.box(skin("vend.slot", (0.02, 0.02, 0.02), wear=0), 1.96, 0.34, 2.0, 0.48, -0.034, 0)


def lettering(bay, body, cx, cz, size, color, glow=0.0, y=-0.02, font="cjk", fit=None, wear=0.0, slant=0.0):
    folder = os.path.join(bpy.utils.resource_path("LOCAL"), "datafiles", "fonts")
    curve = bpy.data.curves.new("text", "FONT")
    curve.font = bpy.data.fonts.load(os.path.join(folder, "Noto Sans CJK Regular.woff2" if font == "cjk" else "Inter.woff2"), check_existing=True)
    curve.body, curve.size, curve.align_x, curve.align_y, curve.offset, curve.shear = body, size, "CENTER", "CENTER", size * 0.012, slant
    curve.materials.append(skin("ink.%s.%s" % (color, glow), color, glow=glow, wear=wear).material)
    item = bpy.data.objects.new("text", curve)
    bpy.context.scene.collection.objects.link(item)
    item.rotation_euler = (math.pi / 2, 0, 0)
    bpy.context.view_layer.update()
    wide = max(c[0] for c in item.bound_box) - min(c[0] for c in item.bound_box)
    grow = size * 0.90 / max(0.01, max(c[1] for c in item.bound_box) - min(c[1] for c in item.bound_box)) if font == "cjk" else 1
    scale = min(grow, fit / wide) if fit else grow
    item.scale = (scale, scale, 1)
    middle = (max(c[0] for c in item.bound_box) + min(c[0] for c in item.bound_box)) / 2, (max(c[1] for c in item.bound_box) + min(c[1] for c in item.bound_box)) / 2
    item.location = (bay.x + cx - middle[0] * scale, y, bay.z + cz - middle[1] * scale)


def poster(bay, back, ring, kind):
    ground = skin("ad.%s" % (back,), back, glow=0.75, wear=0)
    bay.quad(ground, 0, 0, TILE, TILE, 0)
    tone = skin("ad.ring.%s" % (ring,), ring, glow=0.95, wear=0)
    if kind == 0:
        for i in range(7):
            bay.sheet.add(skin("ad.stripe.%d" % (i % 2), [(0.70, 0.18, 0.04), (0.80, 0.34, 0.05)][i % 2], glow=0.8, wear=0), [(bay.x + max(0, min(TILE, x)), -0.004, bay.z + z) for x, z in [(i * 0.5 - 0.8, 0), (i * 0.5 - 0.55, 0), (i * 0.5 + 0.35, TILE), (i * 0.5 + 0.1, TILE)]], [(0, 1, 2, 3)])
        bay.disc(tone, TILE / 2, 1.42, 0.62, -0.01)
        bay.disc(skin("ad.cup", (0.30, 0.09, 0.02), glow=0.6, wear=0), TILE / 2, 1.42, 0.50, -0.012)
        lettering(bay, "热茶", TILE / 2, 1.42, 0.52, (1.0, 0.90, 0.72), 1.0, -0.03)
        lettering(bay, "HOT TEA TONIGHT", TILE / 2, 0.42, 0.26, (1.0, 0.92, 0.80), 1.0, -0.03, "latin", 2.1)
    else:
        for i in range(9):
            bay.box(skin("ad.tower.%d" % (i % 3), [(0.02, 0.06, 0.13), (0.03, 0.09, 0.18), (0.015, 0.045, 0.10)][i % 3], glow=0.6, wear=0), i * 0.285, 0.0, i * 0.285 + 0.27, 0.62 + 0.42 * abs(math.sin(i * 2.1)), -0.008 - 0.002 * (i % 3), 0)
        bay.disc(tone, 1.72, 1.86, 0.36, -0.006)
        lettering(bay, "慢一点", 1.05, 1.72, 0.50, (0.9, 0.98, 1.0), 1.0, -0.03, fit=1.6)
        lettering(bay, "THE RAIN WILL WAIT", TILE / 2, 0.30, 0.22, (0.9, 0.98, 1.0), 1.0, -0.03, "latin", 2.2)


def street(index, bay):
    T = TILE
    if index in (0, 1):
        bay.quad(skin("paver", (0.30, 0.29, 0.28), second=(0.21, 0.205, 0.20), pattern="brick", scale=0.5, bump=0.006, wear=0.55), 0, 0, T, T, 0)
        if index == 1:
            tactile = skin("tactile", (0.62, 0.42, 0.05), wear=0.5)
            bay.quad(tactile, 0.96, 0, 1.60, T, -0.004)
            for i in range(8):
                bay.box(tactile, 1.02 + (i % 4) * 0.15, (i // 4) * 1.28 + 0.06, 1.07 + (i % 4) * 0.15, (i // 4) * 1.28 + 1.22, -0.03, 0)
    elif index == 2:
        bay.quad(skin("granite", (0.42, 0.41, 0.40), second=(0.36, 0.355, 0.35), pattern="stone", bump=0.01, wear=0.5), 0, 0, T, T, 0)
    elif index in (3, 4):
        bay.quad(skin("tar", (0.055, 0.056, 0.060), wear=0.6), 0, 0, T, T, 0)
        if index == 4:
            for x in (0.0, 1.28):
                bay.quad(skin("zebra", (0.62, 0.62, 0.60), wear=0.7), x + 0.32, 0, x + 0.96, T, -0.003)
    elif index == 5:
        bay.quad(skin("raw", (0.40, 0.39, 0.37), wear=0.8), 0, 0, T, T, 0)
    elif index == 6:
        bay.quad(skin("enamel", (0.035, 0.055, 0.055), wear=0.5), 0, 0, T, T, 0)
    elif index == 7:
        bay.quad(skin("zinc", (0.42, 0.44, 0.46), wear=0.6), 0, 0, T, T, 0)
    elif index == 8:
        striped(bay, [(0.52, 0.03, 0.02), (0.72, 0.69, 0.62)])
    elif index == 9:
        striped(bay, [(0.03, 0.22, 0.12), (0.72, 0.69, 0.62)])
    elif index == 10:
        striped(bay, [(0.025, 0.07, 0.20), (0.03, 0.08, 0.22)])
    elif index == 11:
        bay.quad(skin("planks", (0.30, 0.17, 0.08), pattern="slats", scale=1.2, bump=0.02, wear=0.6), 0, 0, T, T, 0)
    elif index == 12:
        bay.quad(skin("roofing", (0.13, 0.13, 0.135), wear=0.9), 0, 0, T, T, 0)
        bay.box(skin("raw.seam", (0.2, 0.2, 0.19), wear=0), 0, 1.26, T, 1.30, -0.01, 0)
    elif index == 13:
        bay.quad(skin("sheeting", (0.38, 0.40, 0.42), wear=0.8, pattern="ribs", scale=2.5, bump=0.05), 0, 0, T, T, 0)
    elif index == 14:
        fruit = [(0.75, 0.12, 0.03), (0.85, 0.42, 0.02), (0.75, 0.62, 0.05), (0.18, 0.42, 0.05), (0.45, 0.03, 0.10), (0.55, 0.45, 0.25)]
        for row in range(4):
            for column in range(4):
                x, z = column * 0.64, row * 0.64
                bay.box(skin("crate", (0.32, 0.20, 0.10), wear=0.4), x + 0.01, z + 0.01, x + 0.63, z + 0.63, -0.04, 0.1)
                bay.quad(skin("crate.in", (0.05, 0.03, 0.02), wear=0), x + 0.05, z + 0.05, x + 0.59, z + 0.59, -0.045)
                tone = fruit[(row * 5 + column * 3) % 6]
                for i in range(5):
                    for j in range(5):
                        bay.disc(skin("fruit.%s" % (tone,), tone, wear=0.35), x + 0.11 + i * 0.105, z + 0.11 + j * 0.105, 0.056, -0.05 - 0.002 * ((i + j) % 2))
    elif index == 15:
        for i in range(16):
            tone = (0.95, 0.06, 0.02) if i % 2 else (0.70, 0.03, 0.012)
            bay.quad(skin("lantern.%d" % (i % 2), tone, glow=0.65, wear=0), i * 0.16, 0.26, (i + 1) * 0.16, 2.30, 0)
        for z in (0, 2.30):
            bay.quad(skin("lantern.gold", (0.75, 0.42, 0.06), glow=0.3, wear=0.1), 0, z, T, z + 0.26, -0.01)
    elif index == 16:
        vending(bay, (0.70, 0.04, 0.03), (1.0, 0.9, 0.7))
    elif index == 17:
        vending(bay, (0.03, 0.16, 0.45), (0.5, 0.9, 1.0))
    elif index == 18:
        poster(bay, (0.55, 0.10, 0.03), (0.95, 0.62, 0.10), 0)
    elif index == 19:
        poster(bay, (0.02, 0.14, 0.26), (0.15, 0.80, 0.85), 1)
    elif index == 20:
        bay.quad(skin("menu", (0.90, 0.72, 0.42), glow=0.7, wear=0), 0, 0, T, T, 0)
        for i in range(4):
            for j in range(6):
                bay.quad(skin("menu.ink", (0.25, 0.04, 0.02), wear=0), 0.14 + i * 0.62, 0.18 + j * 0.38, 0.14 + i * 0.62 + random.uniform(0.25, 0.48), 0.34 + j * 0.38, -0.01)
    elif index == 21:
        for row in range(4):
            for column in range(6):
                tone = random.choice([(0.6, 0.08, 0.05), (0.08, 0.2, 0.45), (0.75, 0.70, 0.55), (0.65, 0.45, 0.06), (0.1, 0.35, 0.25), (0.5, 0.15, 0.4)])
                bay.quad(skin("mag.%s" % (tone,), tone, wear=0.1), column * 0.427 + 0.02, row * 0.64 + 0.03, column * 0.427 + 0.40, row * 0.64 + 0.60, 0)
                bay.quad(skin("mag.ink", (0.9, 0.88, 0.8), wear=0), column * 0.427 + 0.05, row * 0.64 + 0.47, column * 0.427 + 0.36, row * 0.64 + 0.55, -0.005)
        bay.quad(skin("mag.back", (0.03, 0.03, 0.03), wear=0), 0, 0, T, T, 0.02)
    elif index == 22:
        bay.quad(skin("hazard.black", (0.02, 0.02, 0.02), wear=0.3), 0, 0, T, T, 0.01)
        for i in range(-4, 5):
            x = i * 0.64
            points = [(bay.x + max(0, min(T, x + a)), 0, bay.z + b) for a, b in [(0, 0), (0.32, 0), (0.32 + T, T), (T, T)]]
            clipped = [(x + 0.0, 0.0), (x + 0.32, 0.0), (x + 0.32 + T, T), (x + T, T)]
            inside = []
            for step in range(9):
                z = step / 8 * T
                inside.append((max(0, min(T, x + z)), max(0, min(T, x + 0.32 + z)), z))
            for (a, b, z), (c, d, w) in zip(inside, inside[1:]):
                if b - a > 0.001 or d - c > 0.001:
                    bay.sheet.add(skin("hazard", (0.75, 0.5, 0.03), wear=0.4), [(bay.x + a, 0, bay.z + z), (bay.x + b, 0, bay.z + z), (bay.x + d, 0, bay.z + w), (bay.x + c, 0, bay.z + w)], [(0, 1, 2, 3)])
    elif index == 23:
        bay.quad(skin("iron.back", (0.012, 0.012, 0.013), wear=0), 0, 0, T, T, 0.05)
        for i in range(16):
            bay.box(skin("iron", (0.16, 0.16, 0.165), wear=0.5), i * 0.16, 0, i * 0.16 + 0.07, T, -0.03, 0)
        for z in (0, 0.8, 1.7, T - 0.08):
            bay.box(skin("iron", (0.16, 0.16, 0.165), wear=0.5), 0, z, T, z + 0.08, -0.035, 0)
    elif index == 24:
        tones = [(0.62, 0.60, 0.56), (0.02, 0.02, 0.022), (0.16, 0.17, 0.18), (0.30, 0.02, 0.015), (0.02, 0.05, 0.15), (0.50, 0.30, 0.03), (0.02, 0.12, 0.07), (0.38, 0.38, 0.40),
                 (1.0, 0.80, 0.52), (0.75, 0.90, 1.0), (1.0, 0.03, 0.015), (0.03, 1.0, 0.35), (1.0, 0.42, 0.03), (0.03, 0.55, 1.0), (1.0, 0.05, 0.38), (0.45, 0.10, 1.0),
                 (0.10, 0.10, 0.11), (0.012, 0.014, 0.018), (0.45, 0.42, 0.36), (0.20, 0.11, 0.06), (0.55, 0.36, 0.10), (0.05, 0.16, 0.04), (0.70, 0.68, 0.64), (0.28, 0.14, 0.08)]
        for i in range(64):
            tone = tones[i % 24]
            bay.quad(skin("swatch.%d" % (i % 24), (0, 0, 0), rough=1, wear=0), i % 8 * 0.32, T - (i // 8 + 1) * 0.32, (i % 8 + 1) * 0.32, T - i // 8 * 0.32, 0)
            body = SKINS["swatch.%d" % (i % 24)].body
            body.inputs["Emission Color"].default_value = (*tone, 1)
            body.inputs["Emission Strength"].default_value = 1
            body.inputs["Specular IOR Level"].default_value = 0
    elif index == 25:
        bay.quad(skin("bark", (0.16, 0.11, 0.075), wear=0.8, pattern="ribs", scale=3.0, bump=0.06), 0, 0, T, T, 0)
    elif index == 26:
        red, gold = skin("lacquer", (0.40, 0.025, 0.015), wear=0.3), skin("gilt", (0.62, 0.36, 0.06), wear=0.3)
        bay.quad(red, 0, 0, T, T, 0)
        for z in (0.0, T - 0.16):
            bay.box(gold, 0, z, T, z + 0.16, -0.04, 0)
        for i in range(4):
            x = i * 0.64
            bay.box(gold, x + 0.08, 0.32, x + 0.56, 0.40, -0.03, 0)
            bay.box(gold, x + 0.08, T - 0.40, x + 0.56, T - 0.32, -0.03, 0)
            bay.box(gold, x + 0.08, 0.32, x + 0.15, T - 0.32, -0.03, 0)
            bay.box(gold, x + 0.49, 0.32, x + 0.56, T - 0.32, -0.03, 0)
            for j in range(4):
                bay.disc(gold, x + 0.32, 0.64 + j * 0.42, 0.10, -0.02)
                bay.disc(red, x + 0.32, 0.64 + j * 0.42, 0.055, -0.024)
    elif index == 27:
        glazed = skin("glazed", (0.03, 0.17, 0.11), wear=0.4, rough=0.25)
        bay.quad(skin("glazed.dark", (0.008, 0.03, 0.02), wear=0), 0, 0, T, T, 0.1)
        for i in range(12):
            bay.tube(glazed, (0.107 + i * 0.2133, 0.02, 0), (0.107 + i * 0.2133, 0.02, T), 0.075)
        for j in range(8):
            bay.box(glazed, 0, j * 0.32, T, j * 0.32 + 0.025, -0.075, 0.05)
    elif index == 28:
        bay.quad(skin("brick", (0.36, 0.13, 0.085), second=(0.24, 0.085, 0.06), pattern="brick", bump=0.008, wear=0.55), 0, 0, T, T, 0)
    elif index == 29:
        bay.quad(skin("train", (0.55, 0.57, 0.60), wear=0.15), 0, 0, T, T, 0)
        bay.quad(skin("train.band", (0.03, 0.30, 0.62), wear=0.1), 0, 0.36, T, 0.62, -0.002)
        bay.quad(skin("train.dark", (0.03, 0.03, 0.035), wear=0), 0, 1.02, T, 2.10, -0.004)
        for x0, x1, z0, z1 in [(0.10, 1.05, 1.10, 2.02), (1.32, 1.82, 0.95, 2.05), (1.90, 2.40, 0.95, 2.05)]:
            bay.quad(skin("train.lit", (0.95, 0.90, 0.78), glow=0.6, wear=0.1), x0, z0, x1, z1, -0.008)
        for x in (0.3, 0.55, 0.85, 1.5, 2.1):
            bay.disc(skin("train.head", (0.05, 0.04, 0.05), wear=0), x, 1.32 + 0.06 * math.sin(x * 9), 0.09, -0.012)
            bay.quad(skin("train.head", (0.05, 0.04, 0.05), wear=0), x - 0.14, 1.0, x + 0.14, 1.22, -0.012)
        for x in (1.26, 1.86, 2.46):
            bay.box(skin("train.dark", (0.03, 0.03, 0.035), wear=0), x - 0.012, 0.1, x + 0.012, 2.25, -0.014, 0)
    elif index == 30:
        bay.quad(skin("train", (0.55, 0.57, 0.60), wear=0.15), 0, 0, T, T, 0)
        bay.quad(skin("train.glass", (0.02, 0.03, 0.04), wear=0), 0.2, 1.15, T - 0.2, 2.2, -0.004)
        bay.quad(skin("train.dest", (1.0, 0.45, 0.05), glow=1.0, wear=0), 0.75, 2.27, T - 0.75, 2.45, -0.006)
        bay.quad(skin("train.band", (0.03, 0.30, 0.62), wear=0.1), 0, 0.55, T, 0.85, -0.002)
        for x in (0.35, T - 0.35):
            bay.disc(skin("train.lamp", (1.0, 0.95, 0.85), glow=1.2, wear=0), x, 0.70, 0.13, -0.01)
    elif index == 31:
        bay.quad(skin("white.lit", (1.0, 0.92, 0.80), glow=1.0, wear=0), 0, 0, T, T, 0)
    else:
        yard(index - 32, bay)


def stains(bay, count, tone, long=(0.5, 1.9), y=-0.004, wide=(0.03, 0.12), top=TILE):
    for i in range(count):
        x, w = random.uniform(0.02, TILE - 0.16), random.uniform(*wide)
        z = top - random.uniform(0, 0.25)
        low = max(0.0, z - random.uniform(*long))
        bay.sheet.add(skin("stain.%s" % (tone,), tone, wear=0.6), [(bay.x + x, y - i * 0.0002, bay.z + z), (bay.x + x + w * 0.35, y - i * 0.0002, bay.z + low), (bay.x + x + w * 0.65, y - i * 0.0002, bay.z + low), (bay.x + x + w, y - i * 0.0002, bay.z + z)], [(0, 1, 2, 3)])


def yard(index, bay):
    T = TILE
    paper = [(0.62, 0.58, 0.48), (0.60, 0.14, 0.06), (0.06, 0.24, 0.42), (0.66, 0.46, 0.08), (0.06, 0.30, 0.22), (0.45, 0.10, 0.30)]
    if index in (0, 1):
        bay.quad(skin("barrier", (0.155, 0.165, 0.185), wear=0.95, rough=0.35), 0, 0, T, T, 0)
        stains(bay, 26, (0.085, 0.092, 0.108))
        stains(bay, 9, (0.21, 0.225, 0.25), wide=(0.015, 0.04))
        for i in range(11):
            z, x, w, t = random.uniform(0.35, 1.5), random.uniform(0, 1.3), random.uniform(0.5, 1.2), random.uniform(0.012, 0.045)
            bay.sheet.add(skin("scuff", (0.075, 0.078, 0.088), wear=0.95), [(bay.x + x, -0.01 - i * 0.0003, bay.z + z), (bay.x + x + w * 0.5, -0.01 - i * 0.0003, bay.z + z + 0.02), (bay.x + x + w, -0.01 - i * 0.0003, bay.z + z + 0.07), (bay.x + x + w * 0.5, -0.01 - i * 0.0003, bay.z + z + 0.02 + t)], [(0, 1, 2, 3)])
        if index == 1:
            bay.quad(skin("sticker.a", (0.80, 0.20, 0.02), wear=0.35), 0.18, 0.95, 1.42, 1.75, -0.014)
            lettering(bay, "YUNXIN", 0.80, 1.35, 0.42, (0.95, 0.92, 0.86), 0, -0.02, "latin", 1.08, 0.2, 0.15)
            bay.quad(skin("sticker.b", (0.02, 0.24, 0.34), wear=0.35), 1.58, 1.02, 2.38, 1.70, -0.014)
            lettering(bay, "FM 98.4", 1.98, 1.36, 0.30, (0.90, 0.94, 0.95), 0, -0.02, "latin", 0.66, 0.2)
    elif index == 2:
        bay.quad(skin("soffit", (0.060, 0.063, 0.074), wear=0.9), 0, 0, T, T, 0)
        for x in (0.0, 1.28):
            bay.quad(skin("soffit.seam", (0.018, 0.018, 0.022), wear=0), x, 0, x + 0.022, T, -0.004)
        for i in range(12):
            bay.sheet.disc(skin("soffit.damp", (0.026, 0.028, 0.036), wear=0.8), bay.x + random.uniform(0.2, 2.3), bay.z + random.uniform(0.2, 2.3), random.uniform(0.05, 0.19), -0.003 - i * 0.0001)
    elif index == 3:
        bay.quad(skin("subway", (0.05, 0.17, 0.24), second=(0.04, 0.13, 0.20), pattern="tile", scale=0.55, bump=0.004, wear=0.3, rough=0.2), 0, 0, T, T, 0)
        for z in (0.45, 1.95):
            bay.quad(skin("subway.band", (0.60, 0.58, 0.50), second=(0.52, 0.50, 0.43), pattern="tile", scale=0.55, bump=0.004, wear=0.3, rough=0.2), 0, z, T, z + 0.18, -0.004)
    elif index == 4:
        bay.quad(skin("raw", (0.40, 0.39, 0.37), wear=0.8), 0, 0, T, T, 0)
        bay.quad(skin("pillar.paint", (0.62, 0.36, 0.02), wear=0.6), 0, 0.55, T, 2.05, -0.004)
        lettering(bay, "B2", T / 2, 1.30, 1.45, (0.02, 0.02, 0.025), 0, -0.012, "latin", 2.0, 0.4)
        stains(bay, 14, (0.16, 0.15, 0.14), y=-0.02)
    elif index == 5:
        bay.quad(skin("mural.back", (0.02, 0.05, 0.11), wear=0.5), 0, 0, T, T, 0)
        for i, tone in enumerate([(0.55, 0.04, 0.16), (0.80, 0.24, 0.03), (0.85, 0.58, 0.08), (0.03, 0.38, 0.42)]):
            for k in range(7):
                x = -0.8 + k * 0.62 + i * 0.13
                pts = [(x, 0), (x + 0.12, 0), (x + 1.35, T), (x + 1.23, T)]
                bay.sheet.add(skin("mural.%d" % i, tone, wear=0.45), [(bay.x + max(0, min(T, px)), -0.003 - i * 0.001, bay.z + pz) for px, pz in pts], [(0, 1, 2, 3)])
        for grow, tone, y in [(0.055, (0.01, 0.01, 0.015), -0.02), (0.0, (0.90, 0.88, 0.80), -0.03)]:
            lettering(bay, "DRIFT", T / 2 + (0.03 if grow else 0), T / 2 - (0.05 if grow else 0), 1.05, tone, 0, y, "latin", 2.35, 0.3, 0.3)
    elif index == 6:
        bay.quad(skin("koi.back", (0.03, 0.11, 0.15), wear=0.5), 0, 0, T, T, 0)
        for i in range(7):
            for k in range(5):
                bay.sheet.disc(skin("wave.%d" % (i % 2), [(0.05, 0.22, 0.28), (0.42, 0.52, 0.52)][i % 2], wear=0.45), bay.x + 0.31 + (k * 0.5 + (i % 2) * 0.25) % 1.95, bay.z + 1.35 - i * 0.17, 0.30, -0.002 - i * 0.002)
                bay.sheet.disc(skin("koi.back", (0.03, 0.11, 0.15), wear=0.5), bay.x + 0.31 + (k * 0.5 + (i % 2) * 0.25) % 1.95, bay.z + 1.35 - i * 0.17, 0.24, -0.003 - i * 0.002)
        bay.sheet.disc(skin("koi.sun", (0.78, 0.12, 0.05), wear=0.4), bay.x + 1.55, bay.z + 1.85, 0.48, -0.004)
        lettering(bay, "雨", 0.72, 1.85, 0.85, (0.85, 0.80, 0.68), 0, -0.02, wear=0.3)
    elif index == 7:
        bay.quad(skin("paste.wall", (0.17, 0.16, 0.155), wear=0.8), 0, 0, T, T, 0)
        for i in range(26):
            w, h = random.uniform(0.36, 0.62), random.uniform(0.5, 0.85)
            x, z, tone = random.uniform(0, T - w), random.uniform(0, T - h), paper[i % 6]
            y = -0.002 - i * 0.0012
            bay.quad(skin("bill.%d" % (i % 6), tone, wear=0.6), x, z, x + w, z + h, y)
            bay.quad(skin("bill.ink.%d" % (i % 2), [(0.03, 0.03, 0.035), (0.80, 0.76, 0.66)][(i + i // 6) % 2], wear=0.5), x + w * 0.1, z + h * 0.55, x + w * 0.9, z + h * 0.88, y - 0.0005)
            for k in range(3):
                bay.quad(skin("bill.ink.%d" % (i % 2), [(0.03, 0.03, 0.035), (0.80, 0.76, 0.66)][(i + i // 6) % 2], wear=0.5), x + w * 0.1, z + h * (0.12 + k * 0.13), x + w * (0.6 + 0.12 * k), z + h * (0.17 + k * 0.13), y - 0.0005)
    elif index == 8:
        bay.quad(skin("easel", (0.20, 0.11, 0.05), wear=0.3), 0, 0, T, T, 0)
        bay.quad(skin("slate", (0.018, 0.024, 0.024), wear=0.3), 0.18, 0.18, T - 0.18, T - 0.18, -0.004)
        lettering(bay, "今日特价", T / 2, 2.0, 0.42, (0.95, 0.70, 0.20), 0.3, fit=1.9)
        for i, (word, tone) in enumerate([("牛肉面  18", (0.85, 0.84, 0.78)), ("小笼包  12", (0.85, 0.84, 0.78)), ("冰豆花   8", (0.90, 0.45, 0.50))]):
            lettering(bay, word, T / 2, 1.45 - i * 0.44, 0.32, tone, 0.2, fit=1.7)
    elif index == 9:
        for i in range(4):
            for j in range(4):
                tone = [(0.68, 0.05, 0.03), (0.80, 0.56, 0.06)][(i + j) % 2]
                bay.quad(skin("sale.%d" % ((i + j) % 2), tone, glow=0.15, wear=0.1), i * 0.64 + 0.03, j * 0.64 + 0.03, i * 0.64 + 0.61, j * 0.64 + 0.61, 0)
                lettering(bay, ["特价", "5折", "19", "买一送一"][(i + j * 3) % 4], i * 0.64 + 0.32, j * 0.64 + 0.32, 0.26, (0.95, 0.90, 0.75) if (i + j) % 2 == 0 else (0.45, 0.02, 0.01), 0.2, fit=0.48)
        bay.quad(skin("sale.back", (0.05, 0.05, 0.05), wear=0), 0, 0, T, T, 0.02)
    elif index in (10, 11):
        back = [(0.02, 0.09, 0.13), (0.15, 0.015, 0.05)][index - 10]
        bay.quad(skin("lightbox.%d" % index, back, glow=0.9, wear=0), 0, 0, T, T, 0)
        if index == 10:
            for i in range(5):
                bay.sheet.disc(skin("moon.%d" % i, (0.10 + i * 0.09, 0.28 + i * 0.12, 0.32 + i * 0.12), glow=0.8, wear=0), bay.x + 1.28, bay.z + 1.50, 0.82 - i * 0.11, -0.003 - i * 0.002)
            lettering(bay, "夜跑", 1.28, 1.50, 0.62, (0.02, 0.08, 0.12), 0.0, -0.03)
            lettering(bay, "RUN AFTER DARK", 1.28, 0.36, 0.26, (0.9, 1.0, 1.0), 1.0, -0.03, "latin", 2.1)
        else:
            for i in range(10):
                bay.sheet.disc(skin("bokeh.%d" % (i % 3), [(0.85, 0.12, 0.30), (0.95, 0.45, 0.10), (0.50, 0.10, 0.60)][i % 3], glow=0.7, wear=0), bay.x + 0.3 + (i * 0.71) % 2.0, bay.z + 0.9 + (i * 0.47) % 1.4, 0.10 + 0.05 * (i % 4), -0.003 - i * 0.001)
            lettering(bay, "爵士夜", 1.28, 1.55, 0.62, (1.0, 0.92, 0.80), 1.0, -0.03, fit=2.0)
            lettering(bay, "LIVE JAZZ 21:00", 1.28, 0.36, 0.26, (1.0, 0.92, 0.80), 1.0, -0.03, "latin", 2.1)
    elif index == 12:
        for i in range(3):
            for j in range(3):
                x, z = i * 0.853, j * 0.853
                bay.quad(skin("carton.%d" % ((i + j) % 2), [(0.30, 0.19, 0.095), (0.26, 0.155, 0.075)][(i + j) % 2], wear=0.4), x + 0.012, z + 0.012, x + 0.841, z + 0.841, 0)
                bay.quad(skin("tape", (0.45, 0.33, 0.18), wear=0.2), x + 0.012, z + 0.37, x + 0.841, z + 0.47, -0.003)
                bay.quad(skin("carton.label", (0.58, 0.56, 0.50), wear=0.2), x + 0.52, z + 0.12, x + 0.76, z + 0.28, -0.004)
        bay.quad(skin("sale.back", (0.05, 0.05, 0.05), wear=0), 0, 0, T, T, 0.02)
    elif index == 13:
        bay.quad(skin("leafy", (0.018, 0.075, 0.025), wear=0.6), 0, 0, T, T, 0)
        for i in range(230):
            tone = [(0.72, 0.04, 0.10), (0.80, 0.34, 0.45), (0.82, 0.58, 0.06), (0.74, 0.72, 0.66), (0.40, 0.09, 0.55), (0.04, 0.20, 0.05), (0.03, 0.14, 0.04)][i % 7]
            bay.sheet.disc(skin("bloom.%d" % (i % 7), tone, wear=0.3), bay.x + random.uniform(0.08, T - 0.08), bay.z + random.uniform(0.08, T - 0.08), random.uniform(0.05, 0.10), -0.002 - i * 0.0004)
    elif index == 14:
        bay.quad(skin("bottlecrate", (0.06, 0.16, 0.34), wear=0.4), 0, 0, T, T, 0)
        for i in range(8):
            for j in range(4):
                bay.box(skin("bottlecrate.dark", (0.012, 0.02, 0.04), wear=0.2), i * 0.32 + 0.05, j * 0.64 + 0.10, i * 0.32 + 0.27, j * 0.64 + 0.46, 0.0, -0.003)
    elif index == 15:
        bay.quad(skin("umbrella.a", (0.52, 0.045, 0.03), wear=0.25), 0, 0, T, T, 0)
        for i in range(8):
            if i % 2:
                bay.quad(skin("umbrella.b", (0.66, 0.62, 0.54), wear=0.25), i * 0.32, 0, (i + 1) * 0.32, T, -0.003)
        bay.box(skin("hem", (0.7, 0.68, 0.6), wear=0.3), 0, 0, T, 0.10, -0.02, 0)
    elif index in (16, 17):
        vending(bay, [(0.52, 0.50, 0.46), (0.02, 0.24, 0.20)][index - 16], [(1.0, 0.42, 0.06), (0.3, 1.0, 0.75)][index - 16])
    elif index == 18:
        bay.quad(skin("metro.back", (0.012, 0.06, 0.20), glow=0.7, wear=0), 0, 0, T, T, 0)
        bay.sheet.disc(skin("metro.ring", (0.95, 0.97, 1.0), glow=1.0, wear=0), bay.x + T / 2, bay.z + 1.5, 0.78, -0.004)
        bay.sheet.disc(skin("metro.core", (0.80, 0.22, 0.02), glow=0.9, wear=0), bay.x + T / 2, bay.z + 1.5, 0.64, -0.006)
        lettering(bay, "站", T / 2, 1.5, 0.80, (1.0, 0.97, 0.92), 1.0, -0.02)
        lettering(bay, "METRO", T / 2, 0.36, 0.40, (0.95, 0.97, 1.0), 1.0, -0.02, "latin", 1.9)
    elif index == 19:
        bay.quad(skin("booth", (0.55, 0.58, 0.62), wear=0.35), 0, 0, T, T, 0)
        bay.quad(skin("booth.band", (0.02, 0.08, 0.34), wear=0.2), 0, 0.95, T, 1.45, -0.003)
        lettering(bay, "岗亭 PATROL", T / 2, 1.20, 0.34, (0.92, 0.94, 0.96), 0.2, fit=2.1)
        bay.quad(skin("booth.glass", (0.02, 0.03, 0.045), wear=0), 0.12, 1.55, T - 0.12, 2.42, -0.004)
        bay.quad(skin("booth.lit", (0.85, 0.72, 0.45), glow=0.5, wear=0), 1.30, 1.62, T - 0.22, 2.35, -0.006)
    elif index == 20:
        bay.quad(skin("wetpaver", (0.085, 0.088, 0.100), second=(0.060, 0.063, 0.074), pattern="stone", bump=0.006, wear=0.5, rough=0.2), 0, 0, T, T, 0)
    elif index == 21:
        bay.quad(skin("wetgranite", (0.13, 0.135, 0.15), wear=0.7, rough=0.25), 0, 0, T, T, 0)
        for i in range(20):
            bay.quad(skin("soffit.seam", (0.018, 0.018, 0.022), wear=0), i * 0.128 + 0.03, 0.95, i * 0.128 + 0.085, 1.60, -0.004)
    elif index == 22:
        bay.quad(skin("gauge.back", (0.78, 0.46, 0.02), wear=0.35), 0, 0, T, T, 0)
        for i in range(5):
            bay.sheet.add(skin("gauge.ink", (0.02, 0.02, 0.022), wear=0.3), [(bay.x + max(0, min(T, x)), -0.003, bay.z + z) for x, z in [(i * 0.64, 0), (i * 0.64 + 0.32, 0), (i * 0.64 + 0.02, 0.42), (i * 0.64 - 0.30, 0.42)]], [(0, 1, 2, 3)])
        lettering(bay, "限高 4.5 m", T / 2, 1.45, 0.72, (0.02, 0.02, 0.022), 0, fit=2.3)
    elif index == 23:
        bay.quad(skin("park.back", (0.006, 0.010, 0.018), wear=0), 0, 0, T, T, 0)
        bay.quad(skin("park.sign", (0.02, 0.14, 0.55), glow=0.9, wear=0), 0.16, 1.30, 1.26, 2.40, -0.004)
        lettering(bay, "P", 0.71, 1.85, 1.0, (0.95, 0.97, 1.0), 1.0, -0.02, "latin")
        lettering(bay, "空位", 1.90, 2.08, 0.46, (0.95, 0.97, 1.0), 1.0, -0.02)
        lettering(bay, "128", 1.90, 1.55, 0.58, (0.10, 1.0, 0.35), 1.0, -0.02, "latin")
        lettering(bay, "入口 IN", T / 2, 0.62, 0.52, (1.0, 0.45, 0.05), 1.0, -0.02, fit=2.1)
    elif index == 24:
        bay.quad(skin("map.back", (0.72, 0.74, 0.72), glow=0.5, wear=0.1), 0, 0, T, T, 0)
        for i, tone in enumerate([(0.75, 0.10, 0.06), (0.05, 0.28, 0.60), (0.08, 0.42, 0.20)]):
            z = 0.62 + i * 0.52
            bay.quad(skin("map.line.%d" % i, tone, glow=0.4, wear=0), 0.25, z, T - 0.25, z + 0.07, -0.004)
            for k in range(8):
                bay.sheet.disc(skin("map.stop", (0.95, 0.95, 0.93), glow=0.5, wear=0), bay.x + 0.35 + k * 0.27, bay.z + z + 0.035, 0.065, -0.006)
        lettering(bay, "公交站", 0.80, 2.24, 0.36, (0.05, 0.06, 0.08), 0)
    elif index == 25:
        bay.quad(skin("bus", (0.03, 0.26, 0.28), wear=0.15), 0, 0, T, T, 0)
        bay.quad(skin("bus.band", (0.70, 0.70, 0.66), wear=0.15), 0, 0.72, T, 0.86, -0.002)
        bay.quad(skin("bus.dark", (0.015, 0.018, 0.022), wear=0), 0, 1.02, T, 2.20, -0.004)
        for x0, x1 in [(0.08, 1.20), (1.34, 2.48)]:
            bay.quad(skin("bus.lit", (0.90, 0.82, 0.62), glow=0.45, wear=0.3), x0, 1.10, x1, 2.12, -0.008)
        for i, x in enumerate((0.35, 0.80, 1.62, 2.12)):
            bay.sheet.disc(skin("train.head", (0.05, 0.04, 0.05), wear=0), bay.x + x, bay.z + 1.42 + 0.05 * (i % 2), 0.095, -0.012)
            bay.quad(skin("train.head", (0.05, 0.04, 0.05), wear=0), x - 0.15, 1.10, x + 0.15, 1.32, -0.012)
    elif index == 26:
        for i in range(16):
            tone = [(0.45, 0.05, 0.06), (0.05, 0.09, 0.20), (0.48, 0.40, 0.28), (0.07, 0.20, 0.15), (0.55, 0.53, 0.48), (0.24, 0.08, 0.20)][(i * 5) % 6]
            bay.box(skin("cloth.%d" % ((i * 5) % 6), tone, wear=0.4), i * 0.16 + 0.012, 0.15 + 0.12 * (i % 3), i * 0.16 + 0.148, 2.36, -0.03 - 0.02 * (i % 2), 0)
        bay.box(skin("cloth.rail", (0.35, 0.35, 0.36), wear=0), 0, 2.36, T, 2.42, -0.05, 0)
        bay.quad(skin("sale.back", (0.05, 0.05, 0.05), wear=0), 0, 0, T, T, 0.02)
    elif index == 27:
        bay.quad(skin("cabinet", (0.20, 0.235, 0.23), wear=0.55), 0, 0, T, T, 0)
        for x in (0.10, 1.32):
            bay.box(skin("cabinet.door", (0.23, 0.27, 0.265), wear=0.55), x, 0.12, x + 1.14, T - 0.12, -0.03, 0)
            for i in range(7):
                bay.box(skin("soffit.seam", (0.018, 0.018, 0.022), wear=0), x + 0.25, 1.75 + i * 0.07, x + 0.90, 1.78 + i * 0.07, -0.034, 0)
        bay.quad(skin("bill.1", paper[1], wear=0.6), 0.36, 0.75, 0.72, 1.25, -0.036)
        bay.quad(skin("bill.3", paper[3], wear=0.6), 1.62, 0.55, 2.0, 1.02, -0.036)
    elif index == 28:
        bay.quad(skin("ink.film", (0.02, 0.05, 0.10), glow=0.4, wear=0), 0, 0, T, T, 0)
        bay.quad(skin("lane.back", (0.012, 0.12, 0.06), glow=0.7, wear=0), 0.10, 0.10, T - 0.10, T - 0.10, -0.002)
        lettering(bay, "出口", T / 2, 1.72, 0.80, (0.92, 1.0, 0.94), 1.0, -0.02)
        lettering(bay, "EXIT 7", T / 2, 0.74, 0.62, (0.92, 1.0, 0.94), 1.0, -0.02, "latin", 2.0)
    elif index == 29:
        bay.quad(skin("reel.back", (0.16, 0.008, 0.012), wear=0.2), 0, 0, T, T, 0)
        for i in range(9):
            for j in range(9):
                if i in (0, 8) or j in (0, 8):
                    bay.sheet.disc(skin("reel.bulb", (1.0, 0.72, 0.36), glow=1.2, wear=0), bay.x + 0.16 + i * 0.28, bay.z + 0.16 + j * 0.28, 0.06, -0.006)
        lettering(bay, "正在放映", T / 2, 1.62, 0.52, (1.0, 0.92, 0.78), 1.0, -0.02, fit=1.9)
        lettering(bay, "NOW SHOWING", T / 2, 0.92, 0.32, (1.0, 0.60, 0.18), 1.0, -0.02, "latin", 1.9)
    elif index == 30:
        bay.quad(skin("ramp", (0.10, 0.105, 0.12), wear=0.7), 0, 0, T, T, 0)
        for k in range(2):
            for dx in (0, 1):
                pts = [(0.30 + k * 1.28, 0.25), (0.50 + k * 1.28, 0.25), (0.94 + k * 1.28, 1.28), (0.50 + k * 1.28, 2.31), (0.30 + k * 1.28, 2.31), (0.74 + k * 1.28, 1.28)]
            bay.sheet.add(skin("ramp.mark", (0.62, 0.42, 0.03), wear=0.5), [(bay.x + x, -0.004, bay.z + z) for x, z in pts], [(0, 1, 2, 5), (5, 2, 3, 4)])
    else:
        bay.quad(skin("taxi", (0.72, 0.42, 0.02), glow=0.9, wear=0), 0, 0, T, T, 0)
        lettering(bay, "TAXI", T / 2, 1.70, 0.86, (0.02, 0.02, 0.02), 0, -0.02, "latin", 2.1)
        lettering(bay, "出租车", T / 2, 0.76, 0.62, (0.02, 0.02, 0.02), 0, -0.02, fit=2.1)


def shoot(scene, width, height, size_x, size_z, path):
    camera = bpy.data.cameras.new("Eye")
    camera.type = "ORTHO"
    camera.ortho_scale = max(size_x, size_z)
    eye = bpy.data.objects.new("Eye", camera)
    eye.location = (size_x / 2, -30, size_z / 2)
    eye.rotation_euler = (math.pi / 2, 0, 0)
    scene.collection.objects.link(eye)
    scene.camera = eye
    scene.render.resolution_x, scene.render.resolution_y = width, height
    key = bpy.data.lights.new("Key", "SUN")
    key.energy, key.angle = 1.5, 0.5
    holder = bpy.data.objects.new("Key", key)
    holder.rotation_euler = (math.radians(42), math.radians(-24), 0)
    scene.collection.objects.link(holder)
    scene.render.filepath = path + ".png"
    bpy.ops.render.render(write_still=True)
    for item in SKINS.values():
        item.show_mask(True)
    scene.cycles.samples = 16
    scene.cycles.use_denoising = False
    dome(0)
    scene.view_settings.view_transform = "Raw"
    scene.render.filepath = path + "_mask.png"
    bpy.ops.render.render(write_still=True)


def main():
    kind, out = sys.argv[sys.argv.index("--") + 1:][:2]
    scene = reset(96)
    sheet = Sheet()
    if kind == "walls":
        makers = [panel_flat, brickwork, mosaic, ribbon, curtain, terrace, masonry, works]
        for row, make in enumerate(makers):
            for column in range(8):
                make(Bay(sheet, column * BAY, (7 - row) * BAY, BAY), column)
        sheet.build("walls")
        shoot(scene, 2048, 2048, BAY * 8, BAY * 8, out)
    elif kind == "street":
        for index in range(64):
            street(index, Bay(sheet, index % 8 * TILE, (7 - index // 8) * TILE, TILE))
        sheet.build("street")
        shoot(scene, 2048, 2048, TILE * 8, TILE * 8, out)
    else:
        for index in range(16):
            storefront(Bay(sheet, index % 4 * SHOP, (3 - index // 4) * SHOP, SHOP), index)
        sheet.build("shops")
        shoot(scene, 2048, 2048, SHOP * 4, SHOP * 4, out)


main()
