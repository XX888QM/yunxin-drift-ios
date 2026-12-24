import math
import os
import random
import sys

import bpy
import numpy as np
import OpenImageIO as oiio

W, H = 12.0, 9.0
FONT = "/System/Library/Fonts/Supplemental/Arial Black.ttf"
dice = random.Random(77)
lamps, glows = [], []


def clean():
    for item in list(bpy.data.objects):
        bpy.data.objects.remove(item)


def paint(name, colour, rough=0.6, metal=0.0, dirt=0.35, rust=0.0, streak=0.0):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    tree = made.node_tree
    shader = next(n for n in tree.nodes if n.type == "BSDF_PRINCIPLED")
    shader.inputs["Roughness"].default_value = rough
    shader.inputs["Metallic"].default_value = metal
    place = tree.nodes.new("ShaderNodeNewGeometry")

    def noise(scale, detail, stretch):
        warp = tree.nodes.new("ShaderNodeMapping")
        warp.inputs["Scale"].default_value = stretch
        tree.links.new(place.outputs["Position"], warp.inputs["Vector"])
        cloud = tree.nodes.new("ShaderNodeTexNoise")
        cloud.inputs["Scale"].default_value = scale
        cloud.inputs["Detail"].default_value = detail
        cloud.inputs["Roughness"].default_value = 0.62
        tree.links.new(warp.outputs[0], cloud.inputs["Vector"])
        return cloud.outputs[0]

    def span(value, low, high, top):
        fit = tree.nodes.new("ShaderNodeMapRange")
        fit.interpolation_type = "SMOOTHSTEP"
        tree.links.new(value, fit.inputs["Value"])
        fit.inputs["From Min"].default_value = low
        fit.inputs["From Max"].default_value = high
        fit.inputs["To Max"].default_value = top
        return fit.outputs[0]

    def blend(base, over, amount):
        mix = tree.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        sockets = [s for s in mix.inputs if s.type == "RGBA"]
        factor = next(s for s in mix.inputs if s.type == "VALUE" and s.name.startswith("Factor"))
        tree.links.new(amount, factor)
        if hasattr(base, "links"):
            tree.links.new(base, sockets[0])
        else:
            sockets[0].default_value = (*base, 1)
        sockets[1].default_value = (*over, 1)
        return next(s for s in mix.outputs if s.type == "RGBA")

    tone = blend(colour, tuple(c * 0.35 for c in colour), span(noise(0.55, 6, (1, 1, 1)), 0.42, 0.72, dirt))
    if streak:
        tone = blend(tone, (0.05, 0.045, 0.04), span(noise(1.6, 5, (1.6, 1, 0.12)), 0.50, 0.74, streak))
    if rust:
        tone = blend(tone, (0.13, 0.045, 0.014), span(noise(2.1, 8, (1, 1, 0.5)), 0.60, 0.68, rust))
    tree.links.new(tone, shader.inputs["Base Color"])
    return made


def light(name, colour, power):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    shader = next(n for n in made.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    shader.inputs["Base Color"].default_value = (*[min(1, c) * 0.8 for c in colour], 1)
    shader.inputs["Emission Color"].default_value = (*colour, 1)
    shader.inputs["Emission Strength"].default_value = 0
    glows.append((shader.inputs["Emission Strength"], power))
    return made


def mesh(name, points, faces, material):
    data = bpy.data.meshes.new(name)
    data.from_pydata(points, [], faces)
    data.update()
    item = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(item)
    data.materials.append(material)
    return item


def box(centre, size, material, turn=0.0, bevel=0.0):
    x, y, z = [s / 2 for s in size]
    corners = [(sx * x, sy * y, sz * z) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
    item = mesh("box", corners, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)], material)
    item.location = centre
    item.rotation_euler = (0, 0, turn)
    if bevel:
        soft = item.modifiers.new("bevel", "BEVEL")
        soft.width = bevel
        soft.segments = 2
    return item


def pipe(a, b, radius, material, sides=16):
    from mathutils import Vector
    a, b = Vector(a), Vector(b)
    bpy.ops.mesh.primitive_cylinder_add(vertices=sides, radius=radius, depth=(b - a).length, location=(a + b) / 2)
    item = bpy.context.object
    item.rotation_euler = (b - a).to_track_quat("Z", "Y").to_euler()
    item.data.materials.append(material)
    for face in item.data.polygons:
        face.use_smooth = len(face.vertices) == 4
    return item


def words(text, centre, size, material, depth=0.05, font=FONT):
    curve = bpy.data.curves.new("text", "FONT")
    curve.body = text
    curve.size = size
    curve.extrude = depth
    curve.align_x = "CENTER"
    curve.align_y = "CENTER"
    curve.font = bpy.data.fonts.load(font, check_existing=True)
    item = bpy.data.objects.new("text", curve)
    bpy.context.collection.objects.link(item)
    item.location = centre
    item.rotation_euler = (math.pi / 2, 0, 0)
    curve.materials.append(material)
    return item


def lamp(centre, colour, power, size=0.12):
    data = bpy.data.lights.new("lamp", "POINT")
    data.color = colour
    data.energy = 0
    data.shadow_soft_size = size
    item = bpy.data.objects.new("lamp", data)
    bpy.context.collection.objects.link(item)
    item.location = centre
    lamps.append((data, power))


def ribbed(x0, x1, z0, z1, material, period=0.32, depth=0.05, y=0.0, across=False):
    points, faces = [], []
    length = (z1 - z0) if across else (x1 - x0)
    marks, spot = [], 0.0
    while spot < length:
        for share, level in ((0, 0), (0.42, 0), (0.55, 1), (0.87, 1)):
            place = spot + share * period
            if place < length:
                marks.append((place, level))
        spot += period
    marks.append((length, 0))
    for place, level in marks:
        for end in (0, 1):
            if across:
                points.append((x0 if end == 0 else x1, y + level * depth, z0 + place))
            else:
                points.append((x0 + place, y + level * depth, z0 if end == 0 else z1))
    for index in range(len(marks) - 1):
        a = index * 2
        faces.append((a, a + 1, a + 3, a + 2) if across else (a, a + 2, a + 3, a + 1))
    return mesh("ribbed", points, faces, material)


SODIUM = (1.0, 0.50, 0.16)
WARM = (1.0, 0.74, 0.44)
COOL = (0.72, 0.90, 1.0)


def wall_lamp(x, z, colour=SODIUM, power=150, reach=0.75):
    dark = paint("fixture", (0.03, 0.035, 0.04), 0.5, 0.4)
    pipe((x, 0.1, z), (x, -reach, z + 0.12), 0.035, dark)
    box((x, -reach - 0.08, z + 0.08), (0.42, 0.34, 0.10), dark)
    box((x, -reach - 0.08, z + 0.02), (0.34, 0.26, 0.03), light("lens.%s" % str(colour), colour, 26))
    lamp((x, -reach - 0.08, z - 0.12), colour, power)


def pallet(x, y, z, tall, kind):
    wood = paint("wood", (0.24, 0.15, 0.075), 0.8)
    box((x, y, z + 0.07), (1.15, 1.0, 0.14), wood)
    goods = [paint("carton", (0.32, 0.21, 0.11), 0.8), paint("wrap", (0.30, 0.36, 0.40), 0.25, 0, 0.2), paint("sack", (0.42, 0.40, 0.36), 0.9),
             paint("drum", (0.03, 0.12, 0.30), 0.4, 0.2)][kind % 4]
    if kind % 4 == 3:
        for dx in (-0.29, 0.29):
            for dy in (-0.25, 0.25):
                pipe((x + dx, y + dy, z + 0.14), (x + dx, y + dy, z + 1.02), 0.27, goods, 20)
        return
    rows = max(1, int(tall / 0.42))
    for row in range(rows):
        for column in range(2):
            box((x - 0.29 + column * 0.58 + dice.uniform(-0.02, 0.02), y, z + 0.14 + 0.21 + row * 0.42), (0.55, 0.96, 0.41), goods, bevel=0.015)


def rack(x0, x1, y):
    steel, beam = paint("rack", (0.03, 0.09, 0.28), 0.5, 0.2), paint("beam", (0.72, 0.25, 0.03), 0.5, 0.2)
    count = max(1, int((x1 - x0) / 2.6))
    pitch = (x1 - x0) / count
    for column in range(count + 1):
        for dy in (0, 1.0):
            box((x0 + column * pitch, y + dy, 3.1), (0.1, 0.08, 6.2), steel)
    for level in (0.12, 2.0, 3.9):
        if level > 1:
            for dy in (0, 1.0):
                box(((x0 + x1) / 2, y + dy, level - 0.06), (x1 - x0, 0.06, 0.12), beam)
        for column in range(count):
            for side in (0.27, 0.73):
                if dice.random() < 0.86:
                    pallet(x0 + (column + side) * pitch, y + 0.5, level, dice.uniform(0.8, 1.6), dice.randrange(4))


def interior(x0, x1, top, y1=11.0):
    floor, back = paint("floor", (0.17, 0.17, 0.165), 0.45, 0, 0.5), paint("inside", (0.26, 0.28, 0.28), 0.7, 0, 0.3, streak=0.3)
    tall = 7.6
    box(((x0 + x1) / 2, y1 / 2 + 0.1, -0.05), (x1 - x0 + 4, y1, 0.1), floor)
    box(((x0 + x1) / 2, y1 + 0.1, tall / 2), (x1 - x0 + 4, 0.1, tall), back)
    for x in (x0 - 1.9, x1 + 1.9):
        box((x, y1 / 2 + 0.2, tall / 2), (0.1, y1, tall), back)
    box(((x0 + x1) / 2, y1 / 2 + 0.2, tall), (x1 - x0 + 4, y1, 0.1), paint("roof", (0.10, 0.11, 0.12), 0.7))
    steel = paint("frame", (0.28, 0.07, 0.03), 0.6)
    for y in (3.4, 7.2):
        box(((x0 + x1) / 2, y, tall - 0.5), (x1 - x0 + 4, 0.16, 0.42), steel)
    for y in (2.2, 5.4, 8.6):
        for x in np.linspace(x0 + 0.8, x1 - 0.8, 2):
            box((x, y, 6.5), (1.3, 0.24, 0.08), light("tube", WARM, 22))
            lamp((x, y, 6.25), WARM, 360, 0.4)


def frame(ox, x0, x1, top):
    trim = paint("trim", (0.52, 0.30, 0.02), 0.5, 0.1, 0.3, 0.5)
    for x in (x0 - 0.12, x1 + 0.12):
        box((ox + x, -0.06, top / 2), (0.24, 0.30, top), trim)
    box((ox + (x0 + x1) / 2, -0.06, top + 0.14), (x1 - x0 + 0.48, 0.30, 0.28), trim)
    guard = paint("guard", (0.70, 0.42, 0.02), 0.5, 0.1, 0.3, 0.4)
    for x in (x0 - 0.42, x1 + 0.42):
        pipe((ox + x, -0.55, 0), (ox + x, -0.55, 1.1), 0.11, guard)


def shell(ox, holes, colour, name):
    skin = paint(name, colour, 0.55, 0.15, 0.4, 0.55, 0.5)
    spans, last = [], 0.0
    for x0, x1, z0, z1 in sorted(holes):
        spans.append((last, x0, 0.9, H))
        if z0 > 0.95:
            spans.append((x0, x1, 0.9, z0))
        spans.append((x0, x1, z1, H))
        last = x1
    spans.append((last, W, 0.9, H))
    for x0, x1, z0, z1 in spans:
        if x1 - x0 > 0.02 and z1 - z0 > 0.02:
            ribbed(ox + x0, ox + x1, z0, z1, skin)
    base = paint("plinth", (0.24, 0.235, 0.225), 0.85, 0, 0.5, 0, 0.6)
    last = 0.0
    for x0, x1, z0, _ in sorted(holes):
        if z0 < 0.9:
            box((ox + (last + x0) / 2, 0.03, 0.45), (x0 - last, 0.16, 0.9), base)
            last = x1
    box((ox + (last + W) / 2, 0.03, 0.45), (W - last, 0.16, 0.9), base)
    trim = paint("eaves", (0.10, 0.12, 0.13), 0.5, 0.2)
    box((ox + W / 2, -0.10, H - 0.14), (W, 0.34, 0.28), trim)
    grey = paint("down", (0.20, 0.21, 0.22), 0.5, 0.2, 0.3, 0.3)
    pipe((ox + 0.32, -0.12, 0.1), (ox + 0.32, -0.12, H - 0.2), 0.075, grey)


def shutter(ox, x0, x1, z0, z1, colour):
    ribbed(ox + x0, ox + x1, z0, z1, paint("shutter.%s" % str(colour), colour, 0.45, 0.35, 0.35, 0.3, 0.5), 0.115, 0.03, 0.12, across=True)


def window(ox, x, z, wide, tall, lit, colour=WARM, power=5.0, y=0.12):
    trim = paint("sash", (0.07, 0.08, 0.09), 0.4, 0.3)
    glass = light("pane.%s.%s" % (str(colour), power), colour, power) if lit else paint("pane.dark", (0.015, 0.025, 0.035), 0.08, 0.2, 0)
    box((ox + x, y, z), (wide, 0.05, tall), glass)
    for dx in (-wide / 2, wide / 2):
        box((ox + x + dx, 0.0, z), (0.08, 0.2, tall + 0.08), trim)
    for dz in (-tall / 2, tall / 2):
        box((ox + x, 0.0, z + dz), (wide + 0.08, 0.2, 0.08), trim)
    for step in range(1, max(1, int(wide / 0.7))):
        box((ox + x - wide / 2 + step * wide / max(1, int(wide / 0.7)), 0.04, z), (0.04, 0.1, tall), trim)


def bay_racks(ox):
    shell(ox, [(1.6, 10.4, 0, 6.2)], (0.115, 0.20, 0.215), "clad.teal")
    frame(ox, 1.6, 10.4, 6.2)
    interior(ox + 1.6, ox + 10.4, 6.2)
    rack(ox + 0.6, ox + 11.2, 8.4)
    for x, y, kind in ((2.6, 4.2, 0), (3.9, 5.6, 1), (8.9, 3.9, 3), (9.4, 5.9, 2), (7.7, 6.4, 0)):
        pallet(ox + x, y, 0.0, dice.uniform(0.9, 1.8), kind)
    wall_lamp(ox + 0.95, 6.9)
    wall_lamp(ox + 11.05, 6.9)


def bay_truck(ox):
    shell(ox, [(1.2, 5.6, 0, 5.4), (6.6, 11.0, 0, 5.4)], (0.115, 0.20, 0.215), "clad.teal")
    frame(ox, 1.2, 5.6, 5.4)
    frame(ox, 6.6, 11.0, 5.4)
    interior(ox + 1.2, ox + 11.0, 5.4)
    rack(ox + 0.6, ox + 11.2, 9.0)
    white, dark = paint("trailer", (0.42, 0.44, 0.45), 0.4, 0.1, 0.4, 0.3, 0.4), paint("tyre", (0.015, 0.015, 0.016), 0.8)
    box((ox + 3.4, 4.0, 2.55), (2.5, 6.4, 2.75), white)
    for x in (2.55, 4.25):
        pipe((ox + x - 0.25, 1.4, 0.52), (ox + x + 0.25, 1.4, 0.52), 0.52, dark, 28)
        box((ox + x, 0.77, 1.12), (0.42, 0.06, 0.16), light("tail", (1.0, 0.03, 0.01), 7))
    box((ox + 3.4, 0.78, 1.0), (2.4, 0.08, 0.10), paint("bumper", (0.5, 0.03, 0.02), 0.5))
    for x, y, kind in ((7.6, 4.4, 1), (8.8, 5.0, 0), (10.0, 4.2, 3)):
        pallet(ox + x, y, 0, 1.4, kind)
    for x, label in ((3.4, "07"), (8.8, "08")):
        box((ox + x, -0.12, 6.35), (1.1, 0.06, 0.9), paint("board", (0.72, 0.70, 0.64), 0.6))
        words(label, (ox + x, -0.17, 6.35), 0.72, paint("ink", (0.02, 0.02, 0.025), 0.7), 0.01)
    wall_lamp(ox + 0.55, 6.6)
    wall_lamp(ox + 6.1, 6.6)
    wall_lamp(ox + 11.6, 6.6)


def closed(ox):
    shell(ox, [(1.4, 5.8, 0, 5.2), (8.6, 9.7, 0, 2.3)], (0.115, 0.20, 0.215), "clad.teal")
    frame(ox, 1.4, 5.8, 5.2)
    shutter(ox, 1.4, 5.8, 0, 5.2, (0.30, 0.31, 0.30))
    words("09", (ox + 3.6, 0.09, 3.3), 1.9, paint("mark", (0.66, 0.36, 0.02), 0.6), 0.01)
    box((ox + 9.15, 0.10, 1.15), (1.1, 0.08, 2.3), paint("door", (0.20, 0.05, 0.03), 0.5, 0.1, 0.3, 0.4))
    box((ox + 9.15, 0.05, 1.65), (0.42, 0.05, 0.5), light("doorglass", WARM, 6))
    box((ox + 9.15, -0.42, 2.62), (1.7, 1.0, 0.07), paint("canopy", (0.10, 0.11, 0.12), 0.5))
    wall_lamp(ox + 3.6, 6.4, power=220)
    wall_lamp(ox + 9.15, 3.3, power=90, reach=0.5)
    grey = paint("unit", (0.36, 0.38, 0.38), 0.5, 0.1, 0.4, 0.4)
    for x in (7.0, 11.0):
        box((ox + x, -0.35, 4.9), (1.0, 0.5, 0.8), grey, bevel=0.03)
        pipe((ox + x, -0.62, 4.9), (ox + x, -0.58, 4.9), 0.30, paint("fan", (0.03, 0.03, 0.035), 0.6), 24)
        pipe((ox + x + 0.42, -0.1, 4.5), (ox + x + 0.42, -0.1, 0.9), 0.03, grey)


def windows(ox):
    shell(ox, [(0.8 + i * 2.7, 2.9 + i * 2.7, 5.9, 7.3) for i in range(4)], (0.115, 0.20, 0.215), "clad.teal")
    for index in range(4):
        window(ox, 1.85 + index * 2.7, 6.6, 2.1, 1.4, index != 2, (WARM, SODIUM, WARM, COOL)[index], (1.1, 0.7, 0, 0.55)[index])
    red = paint("riser", (0.45, 0.03, 0.02), 0.45, 0.2, 0.3, 0.3)
    pipe((ox + 0.9, -0.2, 0.2), (ox + 0.9, -0.2, 5.2), 0.09, red)
    pipe((ox + 0.9, -0.2, 5.2), (ox + 11.6, -0.2, 5.2), 0.09, red)
    grey = paint("tray", (0.34, 0.35, 0.36), 0.4, 0.6)
    box((ox + 6, -0.18, 4.75), (12, 0.26, 0.10), grey)
    box((ox + 5.2, -0.22, 1.7), (1.1, 0.4, 1.5), paint("cabinet", (0.24, 0.28, 0.27), 0.5, 0.1, 0.4, 0.4), bevel=0.02)
    box((ox + 6.6, -0.18, 1.5), (0.7, 0.32, 1.1), paint("cabinet", (0.24, 0.28, 0.27), 0.5, 0.1, 0.4, 0.4), bevel=0.02)
    for index in range(4):
        box((ox + 8.6 + index * 0.72, -0.5, 0.55 + (index % 2) * 0.02), (0.6, 0.8, 1.1), paint("bin%d" % (index % 2), ((0.04, 0.16, 0.08), (0.10, 0.10, 0.11))[index % 2], 0.6), bevel=0.04)
    wall_lamp(ox + 3.1, 4.2, power=130)
    wall_lamp(ox + 9.6, 4.2, power=130)


def spill(ox):
    shell(ox, [(1.2, 5.2, 0, 5.2), (6.8, 10.8, 0, 5.2)], (0.115, 0.20, 0.215), "clad.teal")
    frame(ox, 1.2, 5.2, 5.2)
    frame(ox, 6.8, 10.8, 5.2)
    interior(ox + 1.2, ox + 10.8, 5.2)
    shutter(ox, 1.2, 5.2, 1.9, 5.2, (0.30, 0.31, 0.30))
    shutter(ox, 6.8, 10.8, 3.6, 5.2, (0.30, 0.31, 0.30))
    for x, y, kind in ((1.9, 3.0, 0), (3.2, 3.6, 2), (4.5, 2.8, 1), (7.6, 3.6, 3), (9.0, 4.4, 0), (10.1, 3.4, 1)):
        pallet(ox + x, y, 0, 1.5, kind)
    rack(ox + 0.6, ox + 11.2, 7.6)
    wall_lamp(ox + 6.0, 6.2, power=170)
    words("10", (ox + 3.2, 0.09, 3.7), 1.3, paint("mark", (0.66, 0.36, 0.02), 0.6), 0.01)


def sign(ox):
    shell(ox, [], (0.115, 0.20, 0.215), "clad.teal")
    back = paint("signback", (0.02, 0.025, 0.03), 0.4, 0.2, 0.1)
    box((ox + 6, -0.22, 5.4), (10.4, 0.16, 2.9), back)
    words("DOCK 5", (ox + 6.55, -0.36, 5.4), 2.15, light("letters", (1.0, 0.86, 0.66), 9), 0.05)
    for index in range(2):
        x = ox + 1.45 + index * 0.62
        mesh("slash", [(x, -0.36, 4.55), (x + 0.36, -0.36, 4.55), (x + 0.86, -0.36, 6.25), (x + 0.50, -0.36, 6.25)], [(0, 1, 2, 3)], light("accent", (1.0, 0.18, 0.02), 9))
    for x in (2.4, 9.6):
        lamp((ox + x, -1.0, 4.0), (1.0, 0.8, 0.6), 70)
    wall_lamp(ox + 6, 2.9, power=120)


def bridge(ox):
    white = paint("white", (0.62, 0.63, 0.61), 0.45, 0.05, 0.3, 0.35, 0.45)
    box((ox + W / 2, 0.2, H / 2), (W, 0.3, H), white)
    dark = paint("deck", (0.16, 0.18, 0.19), 0.6)
    rail = paint("rail", (0.60, 0.61, 0.60), 0.45, 0.1)
    for deck in range(3):
        z = deck * 3.0
        box((ox + W / 2, -0.45, z + 2.94), (W, 1.2, 0.12), dark)
        for level in (0.55, 1.05):
            pipe((ox, -1.0, z + level + 0.02), (ox + W, -1.0, z + level + 0.02), 0.025, rail, 8)
        for step in range(9):
            pipe((ox + step * 1.5, -1.0, z), (ox + step * 1.5, -1.0, z + 1.05), 0.025, rail, 8)
        doors = (deck * 2 + 1) % 6
        lit = {0: (0, 4), 1: (1, 2, 5), 2: (3,)}[deck]
        for step in range(6):
            x = 1.0 + step * 2.0
            if step == doors:
                box((ox + x, -0.02, z + 1.08), (0.85, 0.16, 2.0), paint("hatch", (0.36, 0.38, 0.37), 0.5, 0.1, 0.3, 0.4), bevel=0.03)
                box((ox + x, -0.24, z + 2.42), (0.30, 0.22, 0.10), paint("fixture", (0.03, 0.035, 0.04), 0.5, 0.4))
                lamp((ox + x, -0.42, z + 2.30), WARM, 22, 0.2)
                continue
            shade = (WARM, COOL)[(step + deck) % 3 == 0]
            window(ox, x, z + 1.65, 0.95, 0.75, step in lit, shade, (2.6, 1.5)[step % 2], 0.04)
            if step in lit and step % 2 == 0:
                box((ox + x, 0.0, z + 1.90), (0.90, 0.05, 0.26), paint("blind", (0.30, 0.27, 0.22), 0.8))


def glazed(ox):
    frame_ = paint("mullion", (0.08, 0.09, 0.10), 0.35, 0.5, 0.1)
    box((ox + W / 2, 4.2, H / 2), (W, 0.1, H), paint("inside", (0.26, 0.28, 0.28), 0.7, 0, 0.3, streak=0.3))
    for floor in range(3):
        z = floor * 3.0
        box((ox + W / 2, 2.0, z), (W, 4.4, 0.34), paint("slab", (0.30, 0.30, 0.29), 0.7))
        box((ox + W / 2, -0.06, z + 0.10), (W, 0.2, 0.62), frame_)
        lit = floor != 0
        for x in (2, 6, 10):
            box((ox + x, 1.8, z + 2.76), (2.4, 0.3, 0.05), light("office", (1.0, 0.86, 0.68), 14))
            lamp((ox + x, 1.8, z + 2.5), (1.0, 0.84, 0.66), 95 if lit else 34, 0.5)
        for x in np.arange(1.0, 12, 1.7):
            box((ox + x + dice.uniform(-0.3, 0.3), 2.2 + dice.uniform(-0.6, 0.8), z + 0.6), (1.2, 0.6, 0.75), paint("desk", (0.22, 0.17, 0.12), 0.6))
            if dice.random() < 0.6:
                box((ox + x, 1.9, z + 1.25), (0.55, 0.05, 0.34), light("screen", (0.3, 0.7, 1.0), 8))
    for step in range(9):
        box((ox + step * 1.5, -0.05, H / 2), (0.09, 0.18, H), frame_)
    for floor in range(3):
        box((ox + W / 2, -0.05, floor * 3.0 + 2.0), (W, 0.16, 0.07), frame_)


def plating(ox, wide, name, base, seam):
    plate = paint(name, base, 0.42, 0.1, 0.40, 0.30, 0.55)
    points, faces = [], []
    columns, rows = 24, 36
    for row in range(rows + 1):
        for column in range(columns + 1):
            x, z = column / columns * wide, row / rows * H
            bow = 0.006 * math.sin(x / 0.75 * math.pi) ** 2 + 0.0042 * math.sin(z / 1.0 * math.pi + 0.4) ** 2
            points.append((ox + x, bow, z))
    for row in range(rows):
        for column in range(columns):
            a = row * (columns + 1) + column
            faces.append((a, a + 1, a + columns + 2, a + columns + 1))
    skin = mesh(name, points, faces, plate)
    for face in skin.data.polygons:
        face.use_smooth = True
    weld = paint(name + ".weld", seam, 0.5, 0.1, 0.5, 0.5)
    for z in (0.0, 3.0, 6.0, 9.0):
        box((ox + wide / 2, 0.0, z), (wide, 0.035, 0.035), weld)
    for row in range(3):
        box((ox + (1.1 + row * 1.9) % wide, 0.0, row * 3.0 + 1.5), (0.03, 0.035, 3.0), weld)
    pipe((ox + 2.6, -0.02, 7.9), (ox + 2.6, 0.05, 7.9), 0.16, paint("hole", (0.01, 0.01, 0.01), 0.9), 20)


def hull(ox):
    plating(ox, 6.0, "hull", (0.022, 0.085, 0.150), (0.014, 0.056, 0.100))
    plating(ox + 6.0, 6.0, "hull.red", (0.36, 0.034, 0.018), (0.23, 0.022, 0.012))


def shells(ox):
    tank = paint("tank", (0.55, 0.56, 0.54), 0.5, 0.05, 0.35, 0.45, 0.55)
    box((ox + 2.95, 0.05, H / 2), (5.9, 0.1, H), tank)
    seam = paint("tankseam", (0.40, 0.41, 0.40), 0.5, 0.05, 0.35, 0.6, 0.3)
    for z in np.arange(0, 9.1, 1.8):
        box((ox + 2.95, -0.005, z), (5.9, 0.03, 0.04), seam)
        for x in np.arange(0.4 + (z * 1.7) % 1.2, 5.9, 2.0):
            box((ox + x, -0.005, z + 0.9), (0.035, 0.03, 1.8), seam)
    silo = paint("silo", (0.44, 0.46, 0.47), 0.38, 0.55, 0.35, 0.35, 0.5)
    ribbed(ox + 6.1, ox + 12, 0, H, silo, 0.24, 0.05, 0.0, across=True)
    for x in np.arange(6.6, 12, 1.0):
        box((ox + x, -0.05, H / 2), (0.10, 0.07, H), silo)


def oddments(ox):
    louvre = paint("house", (0.50, 0.15, 0.02), 0.5, 0.1, 0.35, 0.4, 0.5)
    box((ox + 2.95, 0.2, 2.2), (5.9, 0.3, 4.4), louvre)
    for x in (1.2, 4.7):
        for z in np.arange(1.2, 3.3, 0.14):
            item = box((ox + x, 0.0, z), (1.4, 0.16, 0.05), paint("blade", (0.06, 0.065, 0.07), 0.5, 0.3))
            item.rotation_euler = (0.6, 0, 0)
    window(ox, 2.95, 2.4, 1.1, 0.8, True, WARM, 2.4, 0.03)
    for x in np.arange(0, 5.91, 1.18):
        box((ox + min(x, 5.85), 0.0, 2.2), (0.08, 0.14, 4.4), louvre)
    white, frame_ = paint("cab", (0.55, 0.56, 0.54), 0.4, 0.1, 0.25, 0.25), paint("mullion", (0.08, 0.09, 0.10), 0.35, 0.5, 0.1)
    box((ox + 7.55, 1.4, 2.2), (2.9, 0.1, 4.4), white)
    for x0, x1, z0, z1 in ((6.1, 9.0, 0, 0.6), (6.1, 9.0, 3.9, 4.4), (6.1, 6.25, 0, 4.4), (8.85, 9.0, 0, 4.4)):
        box((ox + (x0 + x1) / 2, 0.05, (z0 + z1) / 2), (x1 - x0, 0.25, z1 - z0), white)
    for x in (7.05, 8.05):
        box((ox + x, 0.0, 2.2), (0.07, 0.12, 3.4), frame_)
    box((ox + 7.55, 0.7, 0.9), (0.7, 0.6, 1.1), paint("seat", (0.03, 0.03, 0.035), 0.7))
    box((ox + 7.55, 0.7, 3.8), (1.6, 0.3, 0.05), light("cab.tube", WARM, 14))
    lamp((ox + 7.55, 0.6, 3.5), WARM, 110, 0.3)
    box((ox + 10.55, 0.05, 1.1), (2.8, 0.1, 2.2), paint("shade", (0.06, 0.065, 0.07), 0.6))
    for step in range(-2, 7):
        x = 9.2 + step * 0.5
        points = [(x, 0.1), (x + 0.25, 0.1), (x + 1.15, 2.1), (x + 0.90, 2.1)]
        points = [(min(11.9, max(9.2, px)), pz) for px, pz in points]
        mesh("hazard", [(ox + px, -0.02, pz) for px, pz in points], [(0, 1, 2, 3)], paint("hazard", (0.80, 0.46, 0.01), 0.5, 0, 0.3, 0.4))
    concrete = paint("plinth", (0.24, 0.235, 0.225), 0.85, 0, 0.5, 0, 0.6)
    box((ox + 10.55, 0.05, 3.3), (2.8, 0.1, 2.2), concrete)
    back = paint("signback", (0.02, 0.025, 0.03), 0.4, 0.2, 0.1)
    box((ox + 3, 0.05, 5.7), (5.9, 0.1, 2.3), back)
    words("YUNXIN DRIFT", (ox + 3, -0.03, 5.7), 0.72, light("letters", (1.0, 0.86, 0.66), 9), 0.02)
    box((ox + 9, 0.05, 5.7), (5.9, 0.1, 2.3), back)
    for step in range(5):
        x = ox + 6.5 + step * 1.08
        mesh("arrow", [(x, -0.03, 4.85), (x + 0.42, -0.03, 4.85), (x + 0.92, -0.03, 5.7), (x + 0.42, -0.03, 6.55), (x, -0.03, 6.55), (x + 0.5, -0.03, 5.7)],
             [(0, 1, 2, 5), (5, 2, 3, 4)], light("arrow", (1.0, 0.36, 0.02), 9))
    planks = paint("planks", (0.21, 0.13, 0.07), 0.85, 0, 0.5)
    for step in range(10):
        box((ox + 0.3 + step * 0.59, 0.05 + dice.uniform(0, 0.02), 8.0), (0.55, 0.1, 1.9), planks)
    mesh_ = paint("grating", (0.20, 0.21, 0.22), 0.5, 0.6)
    for x in np.arange(6.1, 12, 0.14):
        box((ox + x, 0.0, 8.0), (0.03, 0.05, 1.9), mesh_)
    for z in np.arange(7.1, 9.0, 0.47):
        box((ox + 9, 0.0, z), (5.9, 0.05, 0.05), mesh_)
    box((ox + 9, 0.8, 8.0), (5.9, 0.05, 1.9), paint("fixture", (0.03, 0.035, 0.04), 0.5, 0.4))


def brick(ox):
    skin = bpy.data.materials.new("brick")
    skin.use_nodes = True
    tree = skin.node_tree
    shader = next(n for n in tree.nodes if n.type == "BSDF_PRINCIPLED")
    shader.inputs["Roughness"].default_value = 0.85
    place = tree.nodes.new("ShaderNodeNewGeometry")
    turn = tree.nodes.new("ShaderNodeMapping")
    turn.inputs["Rotation"].default_value = (math.pi / 2, 0, 0)
    tree.links.new(place.outputs["Position"], turn.inputs["Vector"])
    course = tree.nodes.new("ShaderNodeTexBrick")
    course.inputs["Scale"].default_value = 1.0
    course.inputs["Brick Width"].default_value = 0.24
    course.inputs["Row Height"].default_value = 0.085
    course.inputs["Mortar Size"].default_value = 0.010
    course.inputs["Color1"].default_value = (0.124, 0.036, 0.019, 1)
    course.inputs["Color2"].default_value = (0.071, 0.0225, 0.0138, 1)
    course.inputs["Mortar"].default_value = (0.105, 0.078, 0.062, 1)
    tree.links.new(turn.outputs[0], course.inputs["Vector"])
    cloud = tree.nodes.new("ShaderNodeTexNoise")
    cloud.inputs["Scale"].default_value = 0.6
    cloud.inputs["Detail"].default_value = 6
    tree.links.new(place.outputs["Position"], cloud.inputs["Vector"])
    fade = tree.nodes.new("ShaderNodeHueSaturation")
    fit = tree.nodes.new("ShaderNodeMapRange")
    tree.links.new(cloud.outputs[0], fit.inputs["Value"])
    fit.inputs["From Min"].default_value, fit.inputs["From Max"].default_value = 0.35, 0.65
    fit.inputs["To Min"].default_value, fit.inputs["To Max"].default_value = 0.55, 1.25
    tree.links.new(fit.outputs[0], fade.inputs["Value"])
    tree.links.new(course.outputs[0], fade.inputs["Color"])
    tree.links.new(fade.outputs[0], shader.inputs["Base Color"])
    holes = [(1.0 + i * 3.6, 3.4 + i * 3.6) for i in range(3)]
    last = 0.0
    for x0, x1 in holes:
        box((ox + (last + x0) / 2, 0.15, H / 2), (x0 - last, 0.3, H), skin)
        box((ox + (x0 + x1) / 2, 0.15, 0.6), (x1 - x0, 0.3, 1.2), skin)
        box((ox + (x0 + x1) / 2, 0.15, 7.4), (x1 - x0, 0.3, 3.2), skin)
        last = x1
    box((ox + (last + W) / 2, 0.15, H / 2), (W - last, 0.3, H), skin)
    stone = paint("stone", (0.32, 0.29, 0.25), 0.8, 0, 0.4, 0, 0.5)
    dark = paint("sash", (0.07, 0.08, 0.09), 0.4, 0.3)
    warm = (1.0, 0.62, 0.28)
    back = paint("hall", (0.20, 0.17, 0.14), 0.8, 0, 0.5, 0, 0.4)
    box((ox + 6, 7.0, H / 2), (13, 0.1, H + 2), back)
    box((ox + 6, 3.6, 0.1), (13, 7, 0.1), back)
    steel = paint("truss", (0.10, 0.045, 0.03), 0.6)
    for y in (2.2, 4.6):
        box((ox + 6, y, 5.35), (13, 0.14, 0.18), steel)
        box((ox + 6, y, 6.6), (13, 0.14, 0.18), steel)
        for step in range(12):
            pipe((ox + step, y, 5.35), (ox + step + (1 if step % 2 else 0), y, 6.6), 0.05, steel, 8)
            pipe((ox + step + 1, y, 5.35), (ox + step, y, 6.6), 0.05, steel, 8)
    for x, y in ((1.6, 2.9), (5.2, 3.6), (9.0, 3.0), (11.2, 4.2)):
        pipe((ox + x, y, 5.6), (ox + x, y, 4.62), 0.02, dark, 6)
        box((ox + x, y, 4.58), (0.62, 0.62, 0.16), dark)
        box((ox + x, y, 4.47), (0.46, 0.46, 0.05), light("pendant", warm, 14))
        lamp((ox + x, y, 4.2), warm, 230, 0.3)
    for x, tall in ((0.8, 1.9), (2.9, 3.1), (6.2, 2.4), (9.6, 3.4), (11.0, 1.7)):
        box((ox + x, 5.6, tall / 2), (1.5, 1.2, tall), paint("carton", (0.32, 0.21, 0.11), 0.8), bevel=0.02)

    def pane(name, clear, colour, glow):
        if name in bpy.data.materials:
            return bpy.data.materials[name]
        made = light(name, colour, glow)
        tree = made.node_tree
        shader = next(n for n in tree.nodes if n.type == "BSDF_PRINCIPLED")
        shader.inputs["Base Color"].default_value = (0.10, 0.085, 0.06, 1)
        shader.inputs["Roughness"].default_value = 0.3
        out = next(n for n in tree.nodes if n.type == "OUTPUT_MATERIAL")
        see, mix = tree.nodes.new("ShaderNodeBsdfTransparent"), tree.nodes.new("ShaderNodeMixShader")
        see.inputs[0].default_value = (0.80, 0.72, 0.58, 1)
        mix.inputs[0].default_value = clear
        tree.links.new(shader.outputs[0], mix.inputs[1])
        tree.links.new(see.outputs[0], mix.inputs[2])
        tree.links.new(mix.outputs[0], out.inputs[0])
        return made

    kinds = [pane("pane.clear", 0.80, warm, 0.35), pane("pane.dusty", 0.55, warm, 0.62), pane("pane.grimy", 0.32, warm, 0.40), paint("pane.board", (0.055, 0.05, 0.045), 0.7), None]
    for index, (x0, x1) in enumerate(holes):
        columns, rows = 4, 6
        wide, tall = (x1 - x0) / columns, 4.6 / rows
        weight = [(34, 40, 16, 5, 5), (14, 18, 34, 24, 10), (48, 30, 12, 4, 6)][index]
        for row in range(rows):
            for column in range(columns):
                skin_ = kinds[dice.choices(range(5), weight)[0]]
                if skin_:
                    box((ox + x0 + (column + 0.5) * wide, 0.40, 1.2 + (row + 0.5) * tall), (wide, 0.012, tall), skin_)
        for column in range(columns + 1):
            box((ox + x0 + column * wide, 0.38, 3.5), (0.07 if column in (0, 2, columns) else 0.035, 0.09, 4.6), dark)
        for row in range(rows + 1):
            box((ox + (x0 + x1) / 2, 0.38, 1.2 + row * tall), (x1 - x0, 0.09, 0.07 if row in (0, 4, rows) else 0.035), dark)
        x = (x0 + x1) / 2
        for side in (x0 + 0.02, x1 - 0.02):
            box((ox + side, 0.36, 3.5), (0.05, 0.5, 4.6), skin)
        box((ox + x, -0.06, 1.16), (2.7, 0.9, 0.16), stone)
        box((ox + x, -0.04, 5.98), (2.8, 0.44, 0.38), stone)
    box((ox + 6, -0.1, 8.5), (12, 0.5, 0.36), stone)
    for x in (0.3, 4.0, 7.6, 11.4):
        wall_lamp(ox + x, 6.7, power=120, reach=0.55)


MODULES = [[bay_racks, closed, windows], [bay_truck, spill, sign], [bridge, glazed, hull], [brick, shells, oddments]]


def main(folder, size, samples):
    clean()
    scene = bpy.context.scene
    collection = bpy.context.collection
    for row, line in enumerate(MODULES):
        for column, build in enumerate(line):
            before = set(bpy.data.objects)
            build(column * (W + 6))
            lift = (3 - row) * (H + 6)
            for item in set(bpy.data.objects) - before:
                item.location.z += lift
    screen = paint("fixture", (0.03, 0.035, 0.04), 0.5, 0.4)
    for column in range(4):
        box((column * (W + 6) - 3, 0, 27), (0.1, 40, 70), screen)
    for row in range(5):
        box((24, 0, row * (H + 6) - 3), (70, 40, 0.1), screen)
    scene.render.engine = "CYCLES"
    preferences = bpy.context.preferences.addons["cycles"].preferences
    preferences.compute_device_type = "METAL"
    preferences.get_devices()
    for device in preferences.devices:
        device.use = device.type == "METAL"
    scene.cycles.device = "GPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 8
    scene.cycles.sample_clamp_indirect = 8
    scene.view_settings.view_transform = "Raw"
    scene.view_layers[0].use_pass_normal = True
    world = bpy.data.worlds.new("flat")
    world.use_nodes = True
    scene.world = world
    backdrop = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
    backdrop.inputs[0].default_value = (1, 1, 1, 1)
    eye = bpy.data.cameras.new("eye")
    eye.type = "ORTHO"
    eye.ortho_scale = W
    eye.clip_end = 100
    body = bpy.data.objects.new("eye", eye)
    body.rotation_euler = (math.pi / 2, 0, 0)
    scene.collection.objects.link(body)
    scene.camera = body
    wide, tall = size // 3, size // 4
    scene.render.resolution_x, scene.render.resolution_y = round(size / 3), tall
    scene.render.resolution_percentage = 100
    settings = scene.render.image_settings
    settings.file_format = "OPEN_EXR"
    sheets = {"lit": np.zeros((size, size, 3), np.float32), "glow": np.zeros((size, size, 3), np.float32), "norm": np.zeros((size, size, 3), np.float32)}
    for mode in ("lit", "norm", "glow"):
        backdrop.inputs[1].default_value = 0.0 if mode == "glow" else 1.0
        for data, power in lamps:
            data.energy = power if mode == "glow" else 0
        for socket, power in glows:
            socket.default_value = power if mode == "glow" else 0
        if mode == "norm":
            facing = bpy.data.materials.new("facing")
            facing.use_nodes = True
            tree = facing.node_tree
            tree.nodes.clear()
            out, emit, place = tree.nodes.new("ShaderNodeOutputMaterial"), tree.nodes.new("ShaderNodeEmission"), tree.nodes.new("ShaderNodeNewGeometry")
            half = tree.nodes.new("ShaderNodeVectorMath")
            half.operation = "MULTIPLY_ADD"
            half.inputs[1].default_value = half.inputs[2].default_value = (0.5, 0.5, 0.5)
            tree.links.new(place.outputs["Normal"], half.inputs[0])
            tree.links.new(half.outputs[0], emit.inputs[0])
            tree.links.new(emit.outputs[0], out.inputs[0])
            scene.view_layers[0].material_override = facing
            scene.cycles.use_denoising = False
            scene.cycles.samples = 16
        else:
            scene.view_layers[0].material_override = None
            scene.cycles.use_denoising = True
            scene.cycles.samples = samples
        for row in range(4):
            for column in range(3):
                left, right = round(size * column / 3), round(size * (column + 1) / 3)
                scene.render.resolution_x = right - left
                eye.ortho_scale = W
                body.location = (column * (W + 6) + W / 2, -10, (3 - row) * (H + 6) + H / 2)
                scene.render.pixel_aspect_x, scene.render.pixel_aspect_y = 1, (H / tall) / (W / (right - left))
                scene.render.filepath = os.path.join(folder, "wall.exr")
                bpy.ops.render.render(write_still=True)
                pixels = oiio.ImageBuf(scene.render.filepath).get_pixels(oiio.FLOAT)[..., :3]
                sheets[mode][row * tall:(row + 1) * tall, left:right] = pixels[:tall, :right - left]
    os.remove(os.path.join(folder, "wall.exr"))

    def keep(name, linear, quality):
        value = np.clip(linear, 0, 1)
        value = np.where(value <= 0.0031308, value * 12.92, 1.055 * np.maximum(value, 1e-6) ** (1 / 2.4) - 0.055).astype(np.float32)
        picture = oiio.ImageBuf(oiio.ImageSpec(size, size, 3, oiio.FLOAT))
        picture.set_pixels(oiio.ROI(), value)
        picture.specmod().attribute("Compression", "jpeg:%d" % quality)
        picture.write(os.path.join(folder, name), oiio.UINT8)

    facing = sheets["norm"] * 2 - 1
    turned = np.stack([facing[..., 0], facing[..., 2], -facing[..., 1]], -1)
    flat = turned[..., 2:3] < 0.05
    turned = np.where(flat, np.array([0, 0, 1], np.float32), turned)
    encoded = np.clip(np.stack([turned[..., 0] * 0.5 + 0.5, turned[..., 1] * 0.5 + 0.5, np.full((size, size), 0.55, np.float32)], -1), 0, 1)
    sheet = oiio.ImageBuf(oiio.ImageSpec(size, size, 3, oiio.FLOAT))
    sheet.set_pixels(oiio.ROI(), encoded.astype(np.float32))
    sheet.specmod().attribute("Compression", "jpeg:88")
    sheet.write(os.path.join(folder, "harbor_walls_norm.jpg"), oiio.UINT8)
    keep("harbor_walls_diff.jpg", sheets["lit"] * 1.6, 88)
    keep("harbor_walls_glow.jpg", sheets["glow"] / 8, 88)


if __name__ == "__main__":
    arguments = sys.argv[sys.argv.index("--") + 1:]
    main(arguments[0], int(arguments[1]), int(arguments[2]))
