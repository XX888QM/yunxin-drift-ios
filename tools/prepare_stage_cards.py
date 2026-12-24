import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector

random.seed(4127)


class Sheet:
    def __init__(self):
        self.points, self.faces, self.colors = [], [], []

    def face(self, corners, color):
        start = len(self.points)
        self.points += [tuple(c) for c in corners]
        self.faces.append(tuple(range(start, start + len(corners))))
        self.colors += [color] * len(corners)

    def build(self, name, material, smooth=False):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.points, [], self.faces)
        layer = mesh.color_attributes.new("Tone", "FLOAT_COLOR", "POINT")
        for index, color in enumerate(self.colors):
            layer.data[index].color = (*color, 1)
        mesh.materials.append(material)
        if smooth:
            solid = bmesh.new()
            solid.from_mesh(mesh)
            bmesh.ops.remove_doubles(solid, verts=solid.verts, dist=0.0004)
            solid.to_mesh(mesh)
            solid.free()
            mesh.shade_smooth()
        item = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(item)
        return item


def reset(width, height, span_x, span_y, sky, sun):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 96
    scene.cycles.use_denoising = False
    scene.render.film_transparent = True
    scene.render.resolution_x, scene.render.resolution_y = width, height
    scene.view_settings.view_transform = "Standard"
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    world = bpy.data.worlds.new("Sky")
    scene.world = world
    world.use_nodes = True
    for node in world.node_tree.nodes:
        if node.type == "BACKGROUND":
            node.inputs[0].default_value = (1, 1, 1, 1)
            node.inputs[1].default_value = sky
    lamp = bpy.data.lights.new("Sun", "SUN")
    lamp.energy, lamp.angle = sun, 0.6
    holder = bpy.data.objects.new("Sun", lamp)
    holder.rotation_euler = (math.radians(38), math.radians(12), 0)
    scene.collection.objects.link(holder)
    camera = bpy.data.cameras.new("Eye")
    camera.type = "ORTHO"
    camera.ortho_scale = max(span_x, span_y)
    eye = bpy.data.objects.new("Eye", camera)
    eye.location = (span_x / 2, -20, span_y / 2)
    eye.rotation_euler = (math.pi / 2, 0, 0)
    scene.collection.objects.link(eye)
    scene.camera = eye
    return scene


def tone_material(name, through):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    tree = material.node_tree
    tree.nodes.clear()
    attribute = tree.nodes.new("ShaderNodeAttribute")
    attribute.attribute_name = "Tone"
    diffuse = tree.nodes.new("ShaderNodeBsdfDiffuse")
    glow = tree.nodes.new("ShaderNodeBsdfTranslucent")
    mix = tree.nodes.new("ShaderNodeMixShader")
    mix.inputs[0].default_value = through
    output = tree.nodes.new("ShaderNodeOutputMaterial")
    tree.links.new(attribute.outputs["Color"], diffuse.inputs["Color"])
    tree.links.new(attribute.outputs["Color"], glow.inputs["Color"])
    tree.links.new(diffuse.outputs[0], mix.inputs[1])
    tree.links.new(glow.outputs[0], mix.inputs[2])
    tree.links.new(mix.outputs[0], output.inputs["Surface"])
    return material


def shade(color, low=0.7, high=1.25):
    k = random.uniform(low, high)
    return tuple(min(1, max(0, c * k * random.uniform(0.93, 1.07))) for c in color)


def blend(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def blade(sheet, root, tip, width, color, bow=0.25, steps=5, twist=None):
    root, tip = Vector(root), Vector(tip)
    axis = tip - root
    side = Vector((math.cos(twist if twist is not None else random.uniform(0, math.pi)), math.sin(random.uniform(0, math.pi)) * 0.5, 0)).normalized()
    drop = Vector((0, 0, -1)) * axis.length * bow
    def at(t):
        return root + axis * t + drop * (t * t - t) * -1.2 + drop * t * t * 0.4
    last = None
    for step in range(steps + 1):
        t = step / steps
        w = width * (1 - t) ** 0.7 * (0.65 + 0.35 * math.sin(min(1, t * 3) * math.pi / 2))
        p = at(t)
        pair = (p - side * w / 2, p + side * w / 2)
        if last:
            tone = blend(tuple(c * 0.55 for c in color), color, min(1, t * 1.5))
            sheet.face([last[0], last[1], pair[1], pair[0]], tone)
        last = pair


def leaf(sheet, centre, direction, normal, length, width, color):
    direction = Vector(direction).normalized()
    normal = Vector(normal)
    side = direction.cross(normal)
    if side.length < 0.01:
        side = direction.orthogonal()
    side.normalize()
    up = side.cross(direction).normalized()
    c = Vector(centre)
    outline = [(0, 0), (0.22, 0.38), (0.5, 0.5), (0.78, 0.33), (1, 0)]
    spine = [c + direction * length * t - up * length * 0.12 * t * t for t, _ in outline]
    for s in (-1, 1):
        edge = [spine[i] + side * s * width * outline[i][1] + up * width * 0.14 * (outline[i][1] > 0) for i in range(5)]
        tone = shade(color, 0.92, 1.08) if s > 0 else tuple(k * 0.86 for k in color)
        for i in range(4):
            corners = [spine[i], spine[i + 1], edge[i + 1], edge[i]] if s > 0 else [spine[i], edge[i], edge[i + 1], spine[i + 1]]
            sheet.face(corners, tone)


def twig(sheet, a, b, radius, color):
    a, b = Vector(a), Vector(b)
    axis = (b - a).normalized()
    u = axis.orthogonal().normalized()
    v = axis.cross(u)
    ring = [(u * math.cos(k * math.tau / 5) + v * math.sin(k * math.tau / 5)) for k in range(5)]
    for k in range(5):
        p, q = ring[k], ring[(k + 1) % 5]
        sheet.face([a + p * radius, a + q * radius, b + q * radius * 0.6, b + p * radius * 0.6], color)


def grass(sheet, ox, oz, green, straw, amount, seeds):
    for _ in range(amount):
        x = random.gauss(0, 0.17)
        lean = x * 1.2 + random.gauss(0, 0.13)
        tall = random.uniform(0.35, 0.93) * (1 - abs(x) * 0.75)
        color = shade(blend(green, straw, random.random() ** 2.2))
        x = max(-0.40, min(0.40, x))
        root = (ox + 0.5 + x, random.uniform(-0.2, 0.2), oz)
        tip = (min(ox + 0.97, max(ox + 0.03, ox + 0.5 + x + lean)), random.uniform(-0.3, 0.3), oz + tall)
        blade(sheet, root, tip, random.uniform(0.011, 0.024), color, bow=random.uniform(0.05, 0.3))
        if seeds and random.random() < 0.16:
            for k in range(9):
                t = 1 - k * 0.022
                p = [r + (e - r) * t for r, e in zip(root, tip)]
                leaf(sheet, p, (random.uniform(-0.6, 0.6), 0, 1), (0, -1, 0), 0.035, 0.014, shade((0.52, 0.38, 0.19)))


def shrub(sheet, ox, oz, base, amount, size, flowers=None):
    stems = []
    for _ in range(26):
        angle, lift = random.uniform(0, math.tau), random.uniform(0.35, 1.45)
        reach = random.uniform(0.32, 0.47)
        tip = (ox + 0.5 + math.cos(angle) * math.cos(lift) * reach, math.sin(angle) * math.cos(lift) * reach, oz + 0.08 + math.sin(lift) * reach * 1.75)
        twig(sheet, (ox + 0.5, 0, oz), tip, 0.007, (0.10, 0.075, 0.05))
        stems.append(tip)
    for _ in range(amount):
        tip = random.choice(stems)
        t = random.uniform(0.35, 1.03)
        p = [r + (e - r) * t + random.gauss(0, 0.035) for r, e in zip((ox + 0.5, 0, oz), tip)]
        p[0] = min(ox + 0.93, max(ox + 0.07, p[0]))
        p[2] = min(oz + 0.93, max(oz + 0.01, p[2]))
        out = Vector((p[0] - ox - 0.5, p[1], p[2] - oz - 0.3))
        depth = min(1, out.length * 2.3)
        color = shade(blend(tuple(c * 0.5 for c in base), base, depth))
        leaf(sheet, p, out + Vector((random.gauss(0, 0.3), random.gauss(0, 0.3), random.gauss(0.05, 0.3))), (random.gauss(0, 0.5), -0.6, 1), size * random.uniform(0.7, 1.2), size * 0.52, color)
    if flowers:
        for _ in range(70):
            tip = random.choice(stems)
            p = [e + random.gauss(0, 0.05) for e in tip]
            p[0] = min(ox + 0.93, max(ox + 0.07, p[0]))
            color = shade(random.choice(flowers), 0.85, 1.1)
            for k in range(5):
                a = k * math.tau / 5
                leaf(sheet, (p[0], p[1] - 0.16, min(oz + 0.94, p[2])), (math.cos(a), -0.25, math.sin(a)), (0, -1, 0.2), 0.034, 0.028, color)


def fern(sheet, ox, oz):
    for index in range(17):
        angle = index * 2.4
        reach, lift = random.uniform(0.30, 0.45), random.uniform(0.45, 0.88)
        last = Vector((ox + 0.5, 0, oz))
        for step in range(1, 27):
            t = step / 26
            p = Vector((ox + 0.5 + math.cos(angle) * reach * t, math.sin(angle) * reach * t, oz + lift * math.sin(t * 2.15) * 0.95))
            axis = p - last
            side = axis.cross(Vector((0, -0.5, 1))).normalized()
            wide = 0.12 * math.sin(min(1, t * 1.5 + 0.1) * math.pi) + 0.012
            color = shade(blend((0.045, 0.085, 0.02), (0.13, 0.24, 0.05), t), 0.85, 1.15)
            for s in (-1, 1):
                leaf(sheet, p, side * s + axis.normalized() * 0.45, (0, -0.4, 1), wide, 0.021, color)
            twig(sheet, last, p, 0.004, (0.10, 0.12, 0.04))
            last = p


def reed(sheet, ox, oz):
    for _ in range(120):
        x = random.gauss(0, 0.13)
        tall = random.uniform(0.4, 0.85)
        blade(sheet, (ox + 0.5 + x, random.uniform(-0.1, 0.1), oz), (min(ox + 0.96, max(ox + 0.04, ox + 0.5 + x * 2.3 + random.gauss(0, 0.07))), 0, oz + tall), random.uniform(0.016, 0.032), shade((0.20, 0.25, 0.09)), bow=random.uniform(0.02, 0.2))
    for _ in range(13):
        x = random.gauss(0, 0.13)
        top = (ox + 0.5 + x * 1.7, -0.1, oz + random.uniform(0.70, 0.94))
        twig(sheet, (ox + 0.5 + x, 0, oz), top, 0.005, (0.40, 0.33, 0.17))
        for k in range(60):
            t = random.random()
            leaf(sheet, (top[0] + random.gauss(0, 0.008), top[1], top[2] - t * 0.2), (random.gauss(0, 0.8), random.gauss(0, 0.5), random.uniform(0.1, 1)), (0, -1, 0), 0.052 * (0.4 + t), 0.010, shade((0.62, 0.52, 0.34)))


def bough(sheet, ox, oz):
    twig(sheet, (ox + 0.5, 0, oz), (ox + 0.5, 0, oz + 0.95), 0.012, (0.13, 0.085, 0.05))
    def needles(a, b, count, size):
        a, b = Vector(a), Vector(b)
        axis = (b - a).normalized()
        for _ in range(count):
            t = random.random()
            p = a + (b - a) * t
            angle = random.uniform(-1, 1)
            side = Vector((axis.z, 0, -axis.x)) * (1 if angle > 0 else -1)
            direction = axis * random.uniform(0.5, 1.0) + side * random.uniform(0.35, 0.9) + Vector((0, random.uniform(-0.5, 0.3), 0))
            tip = p + direction.normalized() * size * random.uniform(0.7, 1.1)
            tone = shade(blend((0.018, 0.045, 0.018), (0.075, 0.135, 0.045), random.random() * 0.6 + t * 0.4), 0.8, 1.2)
            wide = Vector((-direction.z, 0, direction.x)).normalized() * 0.0042
            sheet.face([p - wide, p + wide, tip + wide * 0.4, tip - wide * 0.4], tone)
    needles((ox + 0.5, 0, oz + 0.02), (ox + 0.5, 0, oz + 0.95), 700, 0.052)
    for k in range(19):
        t = k / 18
        base = oz + 0.03 + 0.80 * t
        reach = 0.45 * (1 - t) ** 0.8 + 0.05
        for s in (-1, 1):
            tip = (ox + 0.5 + s * reach * random.uniform(0.9, 1.02), random.uniform(-0.03, 0.03), base + reach * random.uniform(0.42, 0.62))
            root = (ox + 0.5, 0, base)
            twig(sheet, root, tip, 0.006, (0.12, 0.08, 0.045))
            needles(root, tip, int(620 * reach + 80), 0.05)
            for j in range(1, 6):
                u = j / 6
                mid = [r + (e - r) * u for r, e in zip(root, tip)]
                small = reach * 0.30 * (1 - u * 0.6)
                end = (mid[0] + s * small * 0.5, 0, mid[2] + small)
                needles(mid, end, int(380 * small + 40), 0.042)


def clump(sheet, ox, oz):
    for _ in range(17):
        angle = random.uniform(0, math.tau)
        twig(sheet, (ox + 0.5, 0, oz + 0.48), (ox + 0.5 + math.cos(angle) * 0.36, random.uniform(-0.1, 0.1), oz + 0.5 + math.sin(angle) * 0.36), 0.006, (0.12, 0.09, 0.06))
    hubs = [(random.uniform(0.2, 0.8), random.uniform(0.2, 0.8)) for _ in range(15)]
    hubs = [h for h in hubs if (h[0] - 0.5) ** 2 + (h[1] - 0.5) ** 2 < 0.14]
    for _ in range(1250):
        hx, hy = random.choice(hubs)
        x, y = hx + random.gauss(0, 0.075), hy + random.gauss(0, 0.075)
        if (x - 0.5) ** 2 + (y - 0.5) ** 2 > 0.205:
            continue
        deep = random.uniform(-0.2, 0.2)
        light = 0.45 + 0.55 * (0.5 - deep) + 0.25 * (y - 0.5)
        color = shade(tuple(c * light * 1.25 for c in (0.13, 0.205, 0.045)))
        out = Vector((x - hx, random.gauss(0, 0.05), y - hy + 0.02))
        leaf(sheet, (ox + x, deep, oz + y), out + Vector((random.gauss(0, 0.05), 0, random.gauss(-0.02, 0.05))), (random.gauss(0, 0.4), -1, 0.7), random.uniform(0.045, 0.075), random.uniform(0.026, 0.040), color)


def foliage(target):
    scene = reset(2048, 1024, 4, 2, 0.95, 1.6)
    material = tone_material("Leaf", 0.32)
    sheet = Sheet()
    grass(sheet, 0, 1, (0.115, 0.19, 0.045), (0.36, 0.30, 0.13), 620, False)
    grass(sheet, 1, 1, (0.30, 0.25, 0.10), (0.50, 0.39, 0.19), 520, True)
    shrub(sheet, 2, 1, (0.115, 0.17, 0.055), 2100, 0.062)
    fern(sheet, 3, 1)
    reed(sheet, 0, 0)
    shrub(sheet, 1, 0, (0.10, 0.17, 0.05), 1700, 0.055, [(0.86, 0.16, 0.30), (0.95, 0.42, 0.10), (0.92, 0.80, 0.72)])
    bough(sheet, 2, 0)
    clump(sheet, 3, 0)
    sheet.build("Foliage", material)
    finish(scene, target)


def fabric(name, scale, depth, grain):
    material = tone_material(name, 0.0)
    tree = material.node_tree
    diffuse = next(node for node in tree.nodes if node.type == "BSDF_DIFFUSE")
    attribute = next(node for node in tree.nodes if node.type == "ATTRIBUTE")
    place = tree.nodes.new("ShaderNodeTexCoord")
    stretch = tree.nodes.new("ShaderNodeMapping")
    stretch.inputs["Scale"].default_value = scale
    noise = tree.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 1.0
    noise.inputs["Detail"].default_value = 3.0
    noise.inputs["Distortion"].default_value = 1.4
    bump = tree.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = grain
    bump.inputs["Distance"].default_value = depth
    crease = tree.nodes.new("ShaderNodeAmbientOcclusion")
    crease.inputs["Distance"].default_value = 0.16
    dim = tree.nodes.new("ShaderNodeMix")
    dim.data_type = "RGBA"
    dim.blend_type = "MULTIPLY"
    dim.inputs[0].default_value = 0.85
    tree.links.new(place.outputs["Object"], stretch.inputs["Vector"])
    tree.links.new(stretch.outputs["Vector"], noise.inputs["Vector"])
    tree.links.new(noise.outputs[0], bump.inputs["Height"])
    tree.links.new(bump.outputs["Normal"], diffuse.inputs["Normal"])
    sockets = [socket for socket in dim.inputs if socket.type == "RGBA"]
    tree.links.new(attribute.outputs["Color"], sockets[0])
    tree.links.new(crease.outputs["Color"], sockets[1])
    tree.links.new(next(socket for socket in dim.outputs if socket.type == "RGBA"), diffuse.inputs["Color"])
    return material


def spline(points, t):
    span = t * (len(points) - 1)
    k = min(len(points) - 2, int(span))
    u = span - k
    a, b, c, d = points[max(0, k - 1)], points[k], points[k + 1], points[min(len(points) - 1, k + 2)]
    return [0.5 * (2 * q + (r - p) * u + (2 * p - 5 * q + 4 * r - s) * u * u + (3 * q - p - 3 * r + s) * u ** 3) for p, q, r, s in zip(a, b, c, d)]


def limb(sheet, at, knots, paint, rings=22, sides=18, ruffle=0.0):
    seed = random.uniform(0, 50)
    last = None
    line = [spline(knots, k / rings) for k in range(rings + 1)]
    for k, (x, y, z, wide, deep) in enumerate(line):
        p, q = Vector(line[max(0, k - 1)][:3]), Vector(line[min(rings, k + 1)][:3])
        axis = (q - p).normalized()
        across = axis.cross(Vector((0, 1, 0)))
        across = across.normalized() if across.length > 0.2 else Vector((1, 0, 0))
        out = across.cross(axis).normalized()
        ring = []
        for n in range(sides):
            angle = n * math.tau / sides
            bulge = 1 + ruffle * (math.sin(k * 1.7 + seed + math.cos(angle) * 2.2) + 0.6 * math.sin(angle * 3 + k * 0.9 + seed))
            spot = Vector((x, y, z)) + across * math.cos(angle) * max(0.001, wide) * bulge + out * math.sin(angle) * max(0.001, deep) * bulge
            ring.append((at(*spot), paint(spot, k / rings) if callable(paint) else paint))
        if last:
            for n in range(sides):
                m = (n + 1) % sides
                sheet.face([last[n][0], last[m][0], ring[m][0], ring[n][0]], last[n][1])
        last = ring


def ball(sheet, at, centre, size, paint, rows=30, sides=36):
    def corner(i, j):
        a, b = i / rows * math.pi, j / sides * math.tau
        n = Vector((math.sin(a) * math.cos(b), math.sin(a) * math.sin(b), -math.cos(a)))
        return n
    for i in range(rows):
        for j in range(sides):
            face = [corner(i, j), corner(i, j + 1), corner(i + 1, j + 1), corner(i + 1, j)]
            middle = (face[0] + face[2]) / 2
            tone = paint(middle) if callable(paint) else (1, paint)
            if tone is None:
                continue
            swell, color = tone
            sheet.face([at(*(Vector(centre) + Vector((n.x * size[0], n.y * size[1], n.z * size[2])) * (swell(n) if callable(swell) else swell))) for n in face], color)


SKINS = [(0.62, 0.38, 0.26), (0.68, 0.45, 0.32), (0.50, 0.29, 0.18), (0.30, 0.16, 0.10), (0.72, 0.50, 0.38), (0.58, 0.36, 0.23)]
HAIRS = [(0.016, 0.012, 0.010), (0.03, 0.02, 0.015), (0.075, 0.040, 0.022), (0.22, 0.13, 0.055), (0.30, 0.29, 0.28)]
PLAIN = [(0.055, 0.06, 0.075), (0.62, 0.62, 0.60), (0.045, 0.075, 0.15), (0.17, 0.18, 0.19), (0.30, 0.30, 0.31), (0.085, 0.12, 0.085), (0.30, 0.22, 0.14), (0.34, 0.045, 0.035), (0.11, 0.21, 0.31), (0.50, 0.44, 0.34), (0.03, 0.03, 0.035), (0.40, 0.42, 0.44)]
TEAM = (0.74, 0.17, 0.03)


def outfit(index):
    main = TEAM if index % 4 == 1 else random.choice(PLAIN)
    under = random.choice([(0.62, 0.62, 0.60), (0.05, 0.05, 0.06), TEAM, (0.30, 0.31, 0.33)])
    kind = ["tee", "jacket", "stripes", "hoodie", "tee", "check", "jacket", "polo"][index % 8]
    other = (0.62, 0.62, 0.60) if sum(main) < 1.0 else (0.05, 0.06, 0.08)

    def paint(spot, t):
        x, y, z = spot
        front = y < 0.02
        if kind == "jacket" and front and abs(x) < 0.028 + max(0, z - 0.9) * 0.11:
            return under
        if kind == "jacket" and front and abs(x) < 0.042 + max(0, z - 0.9) * 0.11:
            return tuple(c * 0.55 for c in main)
        if kind == "stripes" and math.sin(z * 62) > 0.1:
            return other
        if kind == "check":
            return blend(main, other, 0.30 * (math.sin(z * 70) > 0.25) + 0.30 * (math.sin(x * 70) > 0.25))
        if kind == "hoodie" and front and abs(abs(x) - 0.03) < 0.006 and z > 1.04:
            return (0.62, 0.62, 0.60)
        if kind == "hoodie" and front and z < 0.93 and abs(x) < 0.10 and z > 0.905:
            return tuple(c * 0.6 for c in main)
        if kind == "tee" and front and index % 3 != 2 and abs(x) < 0.082 and 1.03 < z < 1.10:
            return other if math.sin(x * 130) > -0.45 else main
        if kind == "polo" and front and abs(x) < 0.012 and z > 1.08:
            return other
        return main
    return kind, main, paint


def person(cloth, skin, hair, ox, oz, index):
    flesh, mane = SKINS[(index * 5 + index // 8) % 6], HAIRS[(index * 3 + index // 6) % 5]
    woman, denim = index % 5 in (1, 3), random.choice([(0.035, 0.055, 0.11), (0.02, 0.02, 0.025), (0.24, 0.20, 0.15), (0.10, 0.11, 0.13), (0.06, 0.085, 0.15)])
    if mane[0] > 0.29 and woman:
        mane = HAIRS[3]
    kind, main, paint = outfit(index)
    turn, lean, size = random.uniform(-0.35, 0.35), random.uniform(-0.05, 0.05), random.uniform(0.93, 1.03) * (0.95 if woman else 1)
    cx = ox + 0.5

    def at(x, y, z):
        return (cx + (x * math.cos(turn) - y * math.sin(turn)) * size + lean * z, x * math.sin(turn) + y * math.cos(turn), oz + z * size)
    broad, waist, hips = (0.158, 0.118, 0.158) if woman else (0.182, 0.150, 0.150)
    loose = 1.12 if kind in ("jacket", "hoodie") else 1.03
    for side in (-1, 1):
        limb(cloth, at, [(side * 0.082, 0, 0.0, 0.055, 0.06), (side * 0.088, -0.01, 0.40, 0.062, 0.07), (side * 0.085, 0, 0.78, 0.085, 0.095)], denim, ruffle=0.02)
    limb(cloth, at, [(0, 0, 0.66, 0.12, 0.09), (0, 0, 0.74, hips, 0.108), (0, 0, 0.86, waist * 1.06, 0.105), (0, 0, 0.90, waist, 0.10)], denim)
    limb(cloth, at, [(0, 0, 0.745, hips * 0.9, 0.09), (0, 0, 0.76, hips * loose, 0.118), (0, 0, 0.90, waist * loose, 0.112 * loose), (0, -0.008, 1.05, (waist + broad) / 2 * loose, 0.122 * loose),
                     (0, 0, 1.17, broad, 0.112), (0, 0.008, 1.235, broad * 0.74, 0.085), (0, 0.012, 1.275, 0.062, 0.062)], paint, rings=52, sides=44, ruffle=0.014 if loose > 1.05 else 0.009)
    limb(skin, at, [(0, 0.012, 1.24, 0.052, 0.054), (0, 0.006, 1.31, 0.047, 0.050), (0, -0.002, 1.38, 0.048, 0.052)], flesh, rings=8)
    if kind == "hoodie":
        limb(cloth, at, [(-0.10, 0.045, 1.25, 0.03, 0.04), (0, 0.085, 1.29, 0.045, 0.05), (0.10, 0.045, 1.25, 0.03, 0.04)], main, rings=14)
    elif kind in ("jacket", "polo"):
        limb(cloth, at, [(-0.055, -0.055, 1.25, 0.012, 0.022), (-0.072, 0.02, 1.285, 0.014, 0.024), (0, 0.072, 1.295, 0.014, 0.024), (0.072, 0.02, 1.285, 0.014, 0.024), (0.055, -0.055, 1.25, 0.012, 0.022)], tuple(c * 0.8 for c in main), rings=22)
    nod = random.uniform(-0.02, 0.02)
    centre = (nod, -0.012, 1.475)
    beard = not woman and index % 3 == 0
    glasses = index % 4 == 2

    def face(n):
        jaw = 1 - 0.17 * max(0, -n.z) ** 1.4
        tone, swell = flesh, lambda v: 1 - 0.17 * max(0, -v.z) ** 1.4 + (0.10 * max(0, 1 - (abs(v.x) / 0.16) ** 2) * max(0, 1 - ((v.z + 0.14) / 0.24) ** 2) if v.y < -0.7 else 0)
        if n.y < -0.25:
            x, z = abs(n.x), n.z
            if glasses and 0.02 < z < 0.24 and x < 0.66:
                tone = (0.012, 0.013, 0.016)
            elif ((x - 0.36) / 0.17) ** 2 + ((z - 0.10) / 0.085) ** 2 < 1:
                tone = tuple(c * 0.34 for c in flesh) if ((x - 0.36) / 0.10) ** 2 + ((z - 0.09) / 0.05) ** 2 > 1 else (0.02, 0.015, 0.012)
            elif abs(z - 0.27) < 0.035 and 0.16 < x < 0.56:
                tone = blend(mane, flesh, 0.25)
            elif abs(z + 0.47) < 0.055 and x < 0.27:
                tone = (0.30, 0.09, 0.075) if index % 2 else (0.62, 0.55, 0.50)
            elif beard and (z < -0.33 or x > 0.62 and z < 0.0):
                tone = blend(mane, flesh, 0.35)
            elif 0.45 < x < 0.7 and -0.35 < z < -0.05:
                tone = tuple(c * k for c, k in zip(flesh, (1.05, 0.92, 0.90)))
        return swell, tone
    ball(skin, at, centre, (0.079, 0.092, 0.116), face, rows=56, sides=72)
    for side in (-1, 1):
        ball(skin, at, (nod + side * 0.080, 0.004, 1.470), (0.012, 0.020, 0.030), flesh, rows=8, sides=10)
    style = index % 6
    cap = style in (0, 4)
    if cap:
        tint = TEAM if style == 0 and index % 4 != 1 else random.choice([(0.04, 0.045, 0.055), (0.60, 0.60, 0.58), (0.05, 0.09, 0.17)])
        ball(cloth, at, (nod, -0.006, 1.500), (0.092, 0.106, 0.104), lambda n: (1, tint) if n.z > 0.02 else None, rows=24)
        ball(cloth, at, (nod, -0.105, 1.507), (0.066, 0.070, 0.011), tuple(c * 0.8 for c in tint), rows=8, sides=20)
    rough = random.uniform(0, 40)

    def crown(n):
        line = 0.50 if n.y < -0.55 else (0.16 if n.y < 0.05 else -0.55)
        if n.z < line + 0.09 * math.sin(n.x * 11 + rough) or cap and n.z > 0.10:
            return None
        lump = 1.10 + (0.10 if style == 2 else 0.03) * max(0, n.z)
        return (lambda v: lump + 0.022 * math.sin(v.x * 17 + rough) + 0.018 * math.sin(v.y * 23 + v.z * 19 + rough)), shade(mane, 0.8, 1.3)
    ball(hair, at, centre, (0.080, 0.096, 0.114), crown, rows=30, sides=44)
    if woman:
        fall = random.uniform(1.08, 1.26)
        for side in (-1, 1):
            limb(hair, at, [(nod + side * 0.055, 0.012, 1.56, 0.035, 0.05), (nod + side * 0.086, 0.030, 1.44, 0.026, 0.055), (nod + side * 0.092, 0.024, (1.44 + fall) / 2, 0.026, 0.05), (nod + side * 0.082, 0.0, fall, 0.010, 0.02)], mane, rings=16, sides=12, ruffle=0.05)
        limb(hair, at, [(nod, 0.05, 1.56, 0.07, 0.05), (nod, 0.080, 1.42, 0.085, 0.04), (nod, 0.09, fall, 0.05, 0.02)], mane, rings=14, sides=14, ruffle=0.04)
    pose = index % 8
    bare = kind in ("tee", "polo", "stripes")

    def arm(side, elbow, hand, open_hand=False):
        shoulder, elbow, hand = (side * (broad - 0.012), 0.004, 1.185), Vector(elbow), Vector(hand)
        upper, lower = 0.050 * loose, 0.040 * loose
        middle = Vector(shoulder).lerp(elbow, 0.62)
        if bare:
            limb(skin, at, [(*Vector(shoulder).lerp(elbow, 0.3), 0.040, 0.040), (*elbow, 0.036, 0.036), (*elbow.lerp(hand, 0.4), 0.036, 0.035), (*hand, 0.024, 0.026)], flesh, rings=18, sides=14)
            limb(cloth, at, [(side * (broad - 0.075), 0.004, 1.185, 0.050, 0.060), (*shoulder, 0.062, 0.064), (*Vector(shoulder).lerp(elbow, 0.35), 0.058, 0.058), (*middle, 0.060, 0.058)], main, rings=16, sides=18, ruffle=0.03)
        else:
            limb(cloth, at, [(side * (broad - 0.075), 0.004, 1.185, 0.052, 0.062), (*shoulder, 0.062, 0.066), (*Vector(shoulder).lerp(elbow, 0.5), upper, upper), (*elbow, upper, upper), (*elbow.lerp(hand, 0.5), lower * 1.1, lower * 1.1), (*hand, lower * 0.82, lower * 0.82)], main, rings=30, sides=20, ruffle=0.045)
        reach = (hand - elbow).normalized()
        palm = hand + reach * 0.045
        ball(skin, at, palm, (0.030, 0.020, 0.044), flesh, rows=10, sides=12)
        if open_hand:
            for finger in range(4):
                root = palm + Vector(((finger - 1.5) * 0.014, 0, 0.030))
                limb(skin, at, [(*root, 0.0075, 0.0075), (*(root + Vector(((finger - 1.5) * 0.006, -0.004, 0.045))), 0.006, 0.006)], flesh, rings=4, sides=7)
            limb(skin, at, [(*(palm + Vector((-side * 0.022, 0, 0.0))), 0.009, 0.009), (*(palm + Vector((-side * 0.050, -0.006, 0.030))), 0.007, 0.007)], flesh, rings=4, sides=7)
        return palm
    for side in (-1, 1):
        sway = random.uniform(0, 0.07)
        if pose in (0, 5) or pose == 1 and side > 0 or pose == 6 and side < 0:
            arm(side, (side * (0.275 + sway * 0.4), -0.03, 1.33 + sway), (side * (0.225 + sway), -0.07, 1.585), pose != 5)
        elif pose in (2, 7):
            arm(side, (side * 0.255, -0.06, 0.985), (side * 0.045, -0.225, 1.10 + 0.03 * (pose == 7)), False)
        elif pose == 3:
            arm(side, (side * 0.245, -0.12, 1.10), (side * 0.060, -0.23, 1.375), False)
        elif pose == 4 and side > 0:
            arm(side, (side * 0.26, -0.05, 0.97), (side * 0.13, -0.24, 1.15), False)
        else:
            arm(side, (side * 0.245, 0.015, 0.95), (side * 0.225, -0.05, 0.735), False)
    if pose == 3:
        for x0, x1, tone in ((-0.052, 0.052, (0.014, 0.015, 0.018)),):
            cloth.face([at(x0, -0.262, 1.385), at(x1, -0.262, 1.385), at(x1, -0.262, 1.455), at(x0, -0.262, 1.455)], tone)
    if pose == 4:
        limb(cloth, at, [(0.12, -0.27, 1.13, 0.026, 0.026), (0.12, -0.27, 1.25, 0.034, 0.034)], TEAM, rings=6)
    if pose == 5:
        for k in range(24):
            a, b = -0.36 + k * 0.03, -0.33 + k * 0.03
            tone = TEAM if (k // 3) % 2 else (0.70, 0.70, 0.68)
            def hang(x, low):
                return at(x, -0.10 + math.sin(x * 21) * 0.012, (1.60 if low else 1.735) - 0.030 * (1 - (x / 0.36) ** 2) + math.sin(x * 13) * 0.008)
            cloth.face([hang(a, True), hang(b, True), hang(b, False), hang(a, False)], tone)


def crowd(target):
    scene = reset(1024, 1024, 8 * 1.0, 4 * 2.0, 0.62, 2.7)
    cloth, skin, hair = Sheet(), Sheet(), Sheet()
    for index in range(32):
        person(cloth, skin, hair, index % 8, (3 - index // 8) * 2.0 + 0.04, index)
    cloth.build("Cloth", fabric("Cloth", (16, 16, 7), 0.030, 0.85), smooth=True)
    skin.build("Skin", fabric("Skin", (30, 30, 30), 0.004, 0.25), smooth=True)
    hair.build("Hair", fabric("Hair", (90, 90, 12), 0.012, 0.9), smooth=True)
    finish(scene, target)


def finish(scene, target):
    raw = target + ".raw.png"
    scene.render.filepath = raw
    bpy.ops.render.render(write_still=True)
    image = bpy.data.images.load(raw)
    image.alpha_mode = "CHANNEL_PACKED"
    width, height = image.size
    data = np.empty(width * height * 4, dtype=np.float32)
    image.pixels.foreach_get(data)
    data = data.reshape(height, width, 4)
    alpha = data[..., 3:4]
    color = np.where(alpha > 0.02, data[..., :3], 0)
    known = (alpha[..., 0] > 0.35).astype(np.float32)[..., None]
    fill, weight = color * known, known.copy()
    for _ in range(28):
        total, count = fill.copy(), weight.copy()
        for axis in (0, 1):
            for shift in (-1, 1):
                total += np.roll(fill, shift, axis)
                count += np.roll(weight, shift, axis)
        spread = np.where(count > 0, total / np.maximum(count, 1e-4), 0)
        fresh = (weight < 0.5) & (count > 0)
        fill = np.where(fresh, spread, fill)
        weight = np.where(fresh, 1, weight)
    mean = (color * known).sum((0, 1)) / max(1, known.sum())
    fill = np.where(weight > 0.5, fill, mean)
    data[..., :3] = np.where(known > 0.5, color, fill)
    out = bpy.data.images.new("Out", width, height, alpha=True)
    out.alpha_mode = "CHANNEL_PACKED"
    out.pixels.foreach_set(data.ravel())
    out.filepath_raw = target
    out.file_format = "PNG"
    out.save()
    os.remove(raw)


if __name__ == "__main__":
    folder, kinds = sys.argv[sys.argv.index("--") + 1], sys.argv[sys.argv.index("--") + 2:]
    if not kinds or "foliage" in kinds:
        foliage(os.path.join(folder, "kit_foliage.png"))
    if not kinds or "crowd" in kinds:
        crowd(os.path.join(folder, "kit_crowd.png"))
