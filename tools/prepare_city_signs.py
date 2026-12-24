import math
import os
import random
import sys

import bpy

random.seed(4)
RED, PINK, CYAN, BLUE = (1.0, 0.045, 0.02), (1.0, 0.03, 0.30), (0.02, 0.75, 1.0), (0.03, 0.16, 1.0)
AMBER, GOLD, GREEN, VIOLET, WHITE = (1.0, 0.33, 0.02), (1.0, 0.60, 0.12), (0.03, 1.0, 0.22), (0.38, 0.06, 1.0), (1.0, 0.88, 0.70)
COOL = (0.70, 0.88, 1.0)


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
    scene.cycles.samples = 256
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 3
    scene.view_settings.view_transform = "Standard"
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    world = bpy.data.worlds.new("Night")
    scene.world = world
    world.use_nodes = True
    for node in world.node_tree.nodes:
        if node.type == "BACKGROUND":
            node.inputs[0].default_value = (0.5, 0.6, 1, 1)
            node.inputs[1].default_value = 0.06
    return scene


PAINTS = {}
FONTS = {}


def paint(color, glow=0.0, rough=0.6, uneven=0.0):
    key = (color, glow, rough, uneven)
    if key in PAINTS:
        return PAINTS[key]
    material = bpy.data.materials.new("sign")
    material.use_nodes = True
    tree = material.node_tree
    body = next(n for n in tree.nodes if n.type == "BSDF_PRINCIPLED")
    body.inputs["Base Color"].default_value = (*color, 1)
    body.inputs["Roughness"].default_value = rough
    body.inputs["Emission Color"].default_value = (*color, 1)
    body.inputs["Emission Strength"].default_value = glow
    if uneven:
        noise = tree.nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = 1.3
        place = tree.nodes.new("ShaderNodeNewGeometry")
        ramp = tree.nodes.new("ShaderNodeMapRange")
        ramp.inputs["From Min"].default_value, ramp.inputs["From Max"].default_value = 0.3, 0.7
        ramp.inputs["To Min"].default_value, ramp.inputs["To Max"].default_value = glow * (1 - uneven), glow
        tree.links.new(place.outputs["Position"], noise.inputs["Vector"])
        tree.links.new(noise.outputs["Fac"], ramp.inputs["Value"])
        tree.links.new(ramp.outputs[0], body.inputs["Emission Strength"])
    elif glow > 1.3:
        path = tree.nodes.new("ShaderNodeLightPath")
        seen = tree.nodes.new("ShaderNodeMix")
        seen.inputs[2].default_value, seen.inputs[3].default_value = glow * 1.5, min(1.35, 0.75 + glow * 0.07)
        tree.links.new(path.outputs["Is Camera Ray"], seen.inputs[0])
        tree.links.new(seen.outputs[0], body.inputs["Emission Strength"])
    PAINTS[key] = material
    return material


def link(data):
    item = bpy.data.objects.new("sign", data)
    bpy.context.scene.collection.objects.link(item)
    return item


class Board:
    def __init__(self, x, z, w, h):
        self.x, self.z, self.w, self.h = x, z, w, h

    def slab(self, x0, z0, x1, z1, material, y0=-0.02, y1=0.0):
        x0, x1, z0, z1 = self.x + x0, self.x + x1, self.z + z0, self.z + z1
        p = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0), (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]
        mesh = bpy.data.meshes.new("slab")
        mesh.from_pydata(p, [], [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7), (3, 2, 1, 0)])
        mesh.materials.append(material)
        link(mesh)

    def back(self, color, glow=0.0, uneven=0.0, edge=(0.03, 0.03, 0.035)):
        self.slab(0, 0, self.w, self.h, paint(edge))
        self.slab(0.045, 0.045, self.w - 0.045, self.h - 0.045, paint(color, glow, uneven=uneven), -0.04, -0.01)

    def tube(self, points, color, r=0.018, glow=7.0, closed=False, y=-0.10):
        curve = bpy.data.curves.new("tube", "CURVE")
        curve.dimensions, curve.bevel_depth, curve.bevel_resolution = "3D", r, 2
        spline = curve.splines.new("POLY")
        spline.points.add(len(points) - 1)
        for spot, (px, pz) in zip(spline.points, points):
            spot.co = (self.x + px, y, self.z + pz, 1)
        spline.use_cyclic_u = closed
        curve.materials.append(paint(color, glow))
        link(curve)

    def ring(self, inset, color, corner=0.14, r=0.018, glow=7.0):
        points = []
        for cx, cz, start_ in [(self.w - inset - corner, self.h - inset - corner, 0), (inset + corner, self.h - inset - corner, 90),
                               (inset + corner, inset + corner, 180), (self.w - inset - corner, inset + corner, 270)]:
            for step in range(7):
                a = math.radians(start_ + step * 15)
                points.append((cx + math.cos(a) * corner, cz + math.sin(a) * corner))
        self.tube(points, color, r, glow, True)

    def text(self, body, cx, cz, size, color, glow=5.0, font="cjk", fit=None, y=-0.09, weight=0.012, slant=0.0, spacing=1.0):
        curve = bpy.data.curves.new("text", "FONT")
        curve.body, curve.size, curve.font = body, size, FONTS[font]
        curve.align_x, curve.align_y = "CENTER", "CENTER"
        curve.shear, curve.space_character = slant, spacing
        material = paint(color, glow)
        curve.extrude = 0.02
        if font == "cjk":
            weight = min(weight, 0.011)
        curve.offset = weight * size
        curve.materials.append(material)
        item = link(curve)
        item.rotation_euler = (math.pi / 2, 0, 0)
        bpy.context.view_layer.update()
        corners = [item.bound_box[i] for i in range(8)]
        wide = max(c[0] for c in corners) - min(c[0] for c in corners)
        low, high = min(c[1] for c in corners), max(c[1] for c in corners)
        middle = (max(c[0] for c in corners) + min(c[0] for c in corners)) / 2
        grow = size * 0.90 / max(0.01, high - low) if font == "cjk" else 1
        scale = min(grow, fit / wide) if fit and wide > 0 else grow
        item.scale = (scale, scale, 1)
        item.location = (self.x + cx - middle * scale, y, self.z + cz - (low + high) / 2 * scale)

    def column(self, body, top, bottom, size, color, **k):
        step = (top - bottom) / len(body)
        for index, letter in enumerate(body):
            self.text(letter, self.w / 2, top - step * (index + 0.5), size, color, **k)

    def cup(self, cx, cz, s, color):
        self.tube([(cx - 0.3 * s, cz + 0.15 * s), (cx - 0.22 * s, cz - 0.3 * s), (cx + 0.22 * s, cz - 0.3 * s), (cx + 0.3 * s, cz + 0.15 * s)], color, closed=True)
        self.tube([(cx + 0.28 * s, cz + 0.05 * s), (cx + 0.45 * s, cz), (cx + 0.42 * s, cz - 0.16 * s), (cx + 0.25 * s, cz - 0.18 * s)], color)
        for dx in (-0.12, 0.1):
            self.tube([(cx + dx * s + 0.05 * s * math.sin(t * 1.3), cz + 0.24 * s + t * 0.05 * s) for t in range(7)], WHITE, r=0.012)

    def arrow(self, cx, cz, s, color, turn=0):
        points = [(-0.4, 0.14), (0.05, 0.14), (0.05, 0.36), (0.45, 0), (0.05, -0.36), (0.05, -0.14), (-0.4, -0.14)]
        a = math.radians(turn)
        self.tube([(cx + s * (x * math.cos(a) - z * math.sin(a)), cz + s * (x * math.sin(a) + z * math.cos(a))) for x, z in points], color, closed=True)

    def bulbs(self, inset, color, gap=0.17):
        w, h = self.w - inset * 2, self.h - inset * 2
        material = paint(color, 9.0)
        for along, fixed, vertical in [(w, inset, False), (w, self.h - inset, False), (h, inset, True), (h, self.w - inset, True)]:
            count = int(along / gap)
            for i in range(count + 1):
                t = inset + along * i / count
                x, z = (fixed, t) if vertical else (t, fixed)
                self.slab(x - 0.025, z - 0.025, x + 0.025, z + 0.025, material, -0.09, -0.05)


def blade(index, b):
    W, H = b.w, b.h
    ink = (0.012, 0.012, 0.016)
    names = ["夜市", "茶", "修车", "面馆", "酒店", "药房", "咖啡", "理发", "火锅", "网咖", "旅馆", "轮胎", "宵夜", "点心", "书店", "停车",
             "烧烤", "改装", "歌厅", "影院", "花店", "豆浆", "洗衣", "星河", "灯饰", "电玩", "海鲜", "钟表", "云海", "糖水", "鞋店", "画廊"]
    under = ["NIGHT MARKET", "TEA", "GARAGE", "NOODLES", "HOTEL", "24H", "COFFEE", "BARBER", "HOT POT", "CYBER", "INN", "TYRES", "LATE BITES", "DIM SUM", "BOOKS", "P",
             "GRILL", "TUNING", "KTV", "CINEMA", "FLOWERS", "24H", "LAUNDRY", "GALAXY", "LIGHTS", "ARCADE", "SEAFOOD", "CLOCKS", "CLUB", "DESSERT", "SHOES", "GALLERY"]
    tones = [(RED, GOLD), (GREEN, WHITE), (AMBER, CYAN), (GOLD, RED), (PINK, CYAN), (GREEN, WHITE), (WHITE, AMBER), (BLUE, RED), (RED, GOLD), (CYAN, VIOLET), (WHITE, PINK), (AMBER, WHITE),
             (PINK, GOLD), (GOLD, RED), (CYAN, WHITE), (BLUE, WHITE), (AMBER, RED), (CYAN, PINK), (VIOLET, PINK), (RED, WHITE), (PINK, GREEN), (GOLD, WHITE), (CYAN, BLUE), (VIOLET, CYAN),
             (WHITE, GOLD), (PINK, CYAN), (BLUE, CYAN), (GOLD, GREEN), (CYAN, PINK), (PINK, WHITE), (WHITE, BLUE), (VIOLET, GOLD)]
    name, sub, (main, second) = names[index], under[index], tones[index]
    kind = [1, 0, 2, 0, 1, 2, 1, 2, 0, 1, 2, 0, 1, 0, 1, 2, 0, 1, 2, 0, 1, 2, 2, 1, 0, 1, 2, 0, 1, 1, 2, 0][index]
    size = 1.0
    if kind == 0:
        b.back(tuple(c * 0.55 for c in main), 1.0, 0.45)
        light = main in (GOLD, WHITE)
        b.column(name, H - 0.35, 1.25, size, (0.16, 0.012, 0.008) if light else (1.0, 0.92, 0.74), glow=0.02 if light else 3.2, weight=0.022)
        b.text(sub, W / 2, 0.70, 0.34, (0.16, 0.012, 0.008) if light else (1.0, 0.92, 0.74), glow=0.02 if light else 3.2, font="latin", fit=W * 0.78, weight=0.02)
        b.ring(0.11, second, 0.08, 0.014, 6)
    elif kind == 1:
        b.back(ink)
        b.ring(0.13, second)
        b.ring(0.20, second, 0.10, 0.010, 4)
        b.column(name, H - 0.45, 1.35, size, main, glow=9.0)
        if name == "咖啡":
            b.cup(W / 2, 0.75, 0.85, second)
        else:
            b.text(sub, W / 2, 0.78, 0.36, second, glow=6.0, font="latin", fit=W * 0.66)
    else:
        b.back((0.02, 0.022, 0.03))
        b.slab(0.09, H - 0.62, W - 0.09, H - 0.12, paint(second, 1.1, uneven=0.4), -0.06, -0.03)
        b.text(sub if len(sub) < 6 else "OPEN", W / 2, H - 0.37, 0.36, ink, glow=0, font="latin", fit=W * 0.7, y=-0.075, weight=0.03)
        b.column(name, H - 0.75, 1.05, size, main, glow=5.5, weight=0.018)
        b.arrow(W / 2, 0.58, 0.72, second, -90 if index % 2 else 0)
        b.ring(0.07, main, 0.05, 0.012, 5)


def fascia(index, b):
    W, H = b.w, b.h
    items = [("便利店", "24H MART", (0.03, 0.28, 0.09), WHITE, 0), ("老街面馆", "NOODLE HOUSE", (0.30, 0.02, 0.012), GOLD, 1), ("清茶", "TEA ROOM", (0.03, 0.05, 0.035), GREEN, 2), ("星河网咖", "CYBER", (0.015, 0.015, 0.03), CYAN, 2),
             ("快修 改装", "TUNING GARAGE", (0.95, 0.42, 0.02), (0.02, 0.02, 0.02), 3), ("夜猫唱片", "RECORDS", (0.02, 0.012, 0.03), PINK, 2), ("衣间", "WARDROBE", (0.55, 0.50, 0.42), (0.03, 0.02, 0.02), 3), ("康宁药房", "PHARMACY", (0.70, 0.78, 0.76), (0.0, 0.25, 0.08), 3),
             ("阿明理发", "BARBER SHOP", (0.03, 0.05, 0.16), WHITE, 0), ("电玩城", "ARCADE", (0.02, 0.012, 0.05), VIOLET, 2), ("自助洗衣", "COIN LAUNDRY", (0.62, 0.75, 0.88), (0.01, 0.06, 0.30), 3), ("云海大厦", "YUNHAI TOWER", (0.03, 0.03, 0.035), WHITE, 1),
             ("金庭酒店", "GOLDEN COURT", (0.05, 0.03, 0.012), GOLD, 1), ("夜市小吃", "STREET FOOD", (0.60, 0.05, 0.015), WHITE, 0), ("云鑫老街", "OLD STREET", (0.22, 0.012, 0.008), GOLD, 1), ("地铁站", "METRO", (0.02, 0.10, 0.40), WHITE, 0)]
    name, sub, back, main, kind = items[index]
    if kind == 0:
        b.back(back, 1.3, 0.35)
        b.text(name, W * 0.34, H * 0.52, 0.86, main, glow=2.6, fit=W * 0.52, weight=0.022)
        b.text(sub, W * 0.80, H * 0.50, 0.40, main, glow=2.2, font="latin", fit=W * 0.32, weight=0.02)
        b.slab(0.045, 0.05, W - 0.045, 0.15, paint(AMBER, 1.6), -0.05, -0.03)
    elif kind == 1:
        b.back(back)
        b.text(name, W * 0.5, H * 0.60, 0.72, main, glow=5.0, fit=W * 0.62, weight=0.02, spacing=1.15)
        b.text(sub, W * 0.5, H * 0.19, 0.22, main, glow=3.0, font="latin", fit=W * 0.6, spacing=1.4)
        b.bulbs(0.10, WHITE)
    elif kind == 2:
        b.back(back)
        b.text(name, W * 0.36, H * 0.52, 0.80, main, glow=9.0, fit=W * 0.56)
        b.text(sub, W * 0.81, H * 0.52, 0.30, WHITE, glow=4.0, font="latin", fit=W * 0.30)
        b.ring(0.10, main, 0.10, 0.013, 5)
        b.tube([(W * 0.665, 0.26), (W * 0.665, H - 0.26)], AMBER)
    else:
        b.back(back, 0.95, 0.3)
        b.text(name, W * 0.34, H * 0.51, 0.84, main, glow=0.0, fit=W * 0.54, weight=0.026)
        b.text(sub, W * 0.81, H * 0.50, 0.34, main, glow=0.0, font="latin", fit=W * 0.31, weight=0.024)


def slashes(b, x, count, color, glow, width, lean, z0=0.05, z1=None):
    z1 = z1 or b.h - 0.05
    for i in range(count):
        a = b.x + x + i * width * 1.7
        mesh = bpy.data.meshes.new("slash")
        y = -0.052 - i * 0.0004
        mesh.from_pydata([(a, y, b.z + z0), (a + width, y, b.z + z0), (a + width + lean, y, b.z + z1), (a + lean, y, b.z + z1)], [], [(0, 1, 2, 3)])
        mesh.materials.append(paint(color, glow))
        link(mesh)


def posters(b0, b1, b2):
    b0.back((0.012, 0.014, 0.022))
    slashes(b0, 0.15, 3, (1.0, 0.13, 0.015), 2.2, 0.42, 1.6)
    slashes(b0, 7.0, 4, (0.02, 0.35, 0.55), 1.6, 0.16, 1.6)
    b0.text("YUNXIN", 5.0, 3.25, 2.0, WHITE, glow=3.0, font="latin", fit=6.8, slant=0.22, weight=0.03)
    b0.text("DRIFT", 5.0, 1.75, 1.45, AMBER, glow=4.5, font="latin", fit=5.8, slant=0.22, spacing=1.25, weight=0.03)
    b0.tube([(1.9, 0.75), (8.2, 0.75)], CYAN, 0.03, 8)
    b1.back((0.16, 0.012, 0.06), 0.9, 0.5)
    for i in range(9):
        b1.tube([(2.56 + math.cos(a / 48 * math.tau) * (0.62 + i * 0.155), 3.15 + math.sin(a / 48 * math.tau) * (0.62 + i * 0.155)) for a in range(48)], [PINK, AMBER, GOLD][i % 3], 0.022, 5, True)
    b1.text("汽水", 2.56, 3.15, 0.62, WHITE, glow=3.5, weight=0.03)
    b1.text("NEON SODA", 2.56, 0.72, 0.62, WHITE, glow=3.0, font="latin", fit=4.1, slant=0.15, weight=0.03)
    b2.back((0.01, 0.05, 0.14), 0.9, 0.5)
    for i in range(7):
        b2.tube([(0.2 + t * 0.2, 1.7 + i * 0.27 + 0.30 * math.sin(t * 0.42 + i * 0.55)) for t in range(24)], [CYAN, BLUE, VIOLET][i % 3], 0.026, 5)
    b2.text("夜行线", 2.56, 4.15, 0.95, WHITE, glow=3.2, weight=0.028)
    b2.text("CITY NIGHT LINE", 2.56, 0.78, 0.55, COOL, glow=3.0, font="latin", fit=4.2, slant=0.15, weight=0.03)


MORE_BLADES = [("眼镜", "OPTICS", CYAN, WHITE, 1), ("数码", "DIGITAL", BLUE, CYAN, 2), ("唱片", "VINYL", PINK, GOLD, 1), ("饺子", "DUMPLINGS", GOLD, RED, 0), ("健身", "GYM", GREEN, WHITE, 2), ("相机", "CAMERA", WHITE, AMBER, 1),
               ("洗车", "CAR WASH", CYAN, BLUE, 0), ("配件", "PARTS", AMBER, WHITE, 2), ("保养", "SERVICE", GREEN, CYAN, 1), ("钣喷", "BODYWORK", RED, WHITE, 0), ("麻辣", "SPICY", RED, GOLD, 2), ("冰室", "ICE ROOM", CYAN, PINK, 0),
               ("裁缝", "TAILOR", VIOLET, WHITE, 1), ("钥匙", "KEYS", GOLD, BLUE, 2), ("宠物", "PETS", AMBER, GREEN, 1), ("公寓", "HOMES", WHITE, VIOLET, 2)]

MORE_FASCIAS = [("轮胎", "TYRES", (0.02, 0.022, 0.03), AMBER, 5), ("洗车", "CAR WASH", (0.01, 0.12, 0.34), COOL, 0), ("钣金喷漆", "BODY & PAINT", (0.30, 0.02, 0.012), WHITE, 4), ("汽车配件", "AUTO PARTS", (0.02, 0.03, 0.05), CYAN, 2),
                ("保养中心", "SERVICE", (0.62, 0.66, 0.68), (0.02, 0.10, 0.05), 3), ("老陈修车", "GARAGE", (0.03, 0.06, 0.05), GREEN, 4), ("改装工坊", "CUSTOM WORKS", (0.02, 0.012, 0.03), PINK, 5), ("电瓶快换", "BATTERY", (0.02, 0.02, 0.025), GOLD, 4),
                ("饺子馆", "DUMPLINGS", (0.40, 0.18, 0.03), (1.0, 0.92, 0.74), 0), ("麻辣火锅", "HOT POT", (0.16, 0.008, 0.006), RED, 2), ("冰室", "ICE ROOM", (0.55, 0.72, 0.74), (0.02, 0.18, 0.26), 3), ("面包房", "BAKERY", (0.10, 0.05, 0.02), GOLD, 5),
                ("宵夜大排档", "LATE SUPPER", (0.03, 0.02, 0.015), AMBER, 1), ("咖啡馆", "COFFEE", (0.035, 0.02, 0.012), WHITE, 5), ("烧烤", "GRILL", (0.22, 0.03, 0.01), GOLD, 4), ("海鲜排档", "SEAFOOD", (0.01, 0.05, 0.12), CYAN, 1),
                ("数码港", "DIGITAL", (0.012, 0.02, 0.05), BLUE, 5), ("眼镜店", "OPTICS", (0.60, 0.62, 0.62), (0.02, 0.03, 0.10), 3), ("钟表行", "WATCHES", (0.03, 0.022, 0.012), GOLD, 2), ("花店", "FLOWERS", (0.03, 0.09, 0.05), PINK, 4),
                ("书店", "BOOKS", (0.05, 0.028, 0.016), WHITE, 4), ("鞋店", "SHOES", (0.42, 0.40, 0.38), (0.10, 0.01, 0.01), 3), ("玩具屋", "TOYS", (0.40, 0.05, 0.16), GOLD, 0), ("五金店", "HARDWARE", (0.03, 0.10, 0.16), WHITE, 0),
                ("裁缝铺", "TAILOR", (0.03, 0.015, 0.05), VIOLET, 2), ("宠物店", "PETS", (0.02, 0.10, 0.09), AMBER, 5), ("水果店", "FRUIT", (0.05, 0.20, 0.03), (1.0, 0.92, 0.74), 0), ("相机行", "CAMERAS", (0.02, 0.02, 0.022), RED, 5),
                ("星港公寓", "HARBOUR HOMES", (0.03, 0.03, 0.035), COOL, 4), ("河畔酒店", "RIVERSIDE HOTEL", (0.02, 0.03, 0.05), GOLD, 1), ("云海影院", "CINEMA", (0.20, 0.01, 0.02), WHITE, 1), ("停车场", "PARKING", (0.01, 0.10, 0.42), WHITE, 5)]


def more_blade(index, b):
    name, sub, main, second, kind = MORE_BLADES[index]
    W, H, ink = b.w, b.h, (0.012, 0.012, 0.016)
    if kind == 0:
        b.back(tuple(c * 0.45 for c in main), 0.9, 0.5)
        light = main in (GOLD, WHITE, CYAN)
        tone, glow = ((0.05, 0.012, 0.02), 0.02) if light else ((1.0, 0.92, 0.74), 3.0)
        b.slab(0.09, H - 0.95, W - 0.09, H - 0.12, paint(tuple(c * 0.12 for c in second), 0.4), -0.05, -0.03)
        b.ring(0.11, second, 0.08, 0.014, 5)
        b.tube([(W / 2 + math.cos(a / 24 * math.tau) * 0.27, H - 0.53 + math.sin(a / 24 * math.tau) * 0.27) for a in range(24)], second, 0.02, 6, True)
        b.column(name, H - 1.05, 1.15, 1.0, tone, glow=glow, weight=0.02)
        b.text(sub, W / 2, 0.62, 0.34, tone, glow=glow, font="latin", fit=W * 0.78, weight=0.02)
    elif kind == 1:
        b.back(ink)
        b.ring(0.10, main, 0.05, 0.016, 6)
        for x in (0.24, W - 0.24):
            b.tube([(x, 0.4), (x, 1.15)], second, 0.014, 5)
            b.tube([(x, H - 1.05), (x, H - 0.4)], second, 0.014, 5)
        b.column(name, H - 0.75, 1.40, 1.0, second, glow=7.0)
        b.text(sub, W / 2, 0.78, 0.34, main, glow=5.5, font="latin", fit=W * 0.46)
    else:
        b.back((0.02, 0.022, 0.03))
        b.slab(0.09, 0.12, W - 0.09, 0.95, paint(second, 1.0, uneven=0.4), -0.06, -0.03)
        b.text(sub, W / 2, 0.53, 0.36, ink, glow=0, font="latin", fit=W * 0.72, y=-0.075, weight=0.03)
        b.column(name, H - 0.55, 1.35, 1.0, main, glow=5.0, weight=0.018)
        for i in range(3):
            b.tube([(0.32, 1.15 + i * 0.10), (W - 0.32, 1.15 + i * 0.10)], main, 0.012, 5)
        b.tube([(0.3, H - 0.32), (W - 0.3, H - 0.32)], second, 0.02, 6)


def more_fascia(index, b):
    name, sub, back, main, kind = MORE_FASCIAS[index]
    W, H = b.w, b.h
    if kind == 0:
        b.back(back, 1.1, 0.4)
        b.text(name, W * 0.34, H * 0.52, 0.86, main, glow=2.4, fit=W * 0.52, weight=0.022)
        b.text(sub, W * 0.80, H * 0.50, 0.36, main, glow=2.0, font="latin", fit=W * 0.32, weight=0.02)
        b.slab(0.045, 0.05, W - 0.045, 0.13, paint(WHITE, 1.2), -0.05, -0.03)
    elif kind == 1:
        b.back(back)
        b.text(name, W * 0.5, H * 0.60, 0.72, main, glow=4.6, fit=W * 0.62, weight=0.02, spacing=1.15)
        b.text(sub, W * 0.5, H * 0.19, 0.22, main, glow=3.0, font="latin", fit=W * 0.6, spacing=1.4)
        b.bulbs(0.10, WHITE, 0.24)
    elif kind == 2:
        b.back(back)
        b.text(name, W * 0.36, H * 0.52, 0.80, main, glow=8.0, fit=W * 0.56)
        b.text(sub, W * 0.81, H * 0.52, 0.30, WHITE, glow=4.0, font="latin", fit=W * 0.30)
        b.ring(0.10, main, 0.10, 0.013, 5)
        b.tube([(W * 0.665, 0.26), (W * 0.665, H - 0.26)], AMBER)
    elif kind == 3:
        b.back(back, 0.62, 0.35)
        b.text(name, W * 0.32, H * 0.51, 0.84, main, glow=0.0, fit=W * 0.50, weight=0.026)
        b.text(sub, W * 0.79, H * 0.50, 0.34, main, glow=0.0, font="latin", fit=W * 0.31, weight=0.024)
    elif kind == 4:
        b.back(back, 0.35, 0.3)
        for i in range(13):
            b.slab(0.10 + i * 0.385, 0.10, 0.115 + i * 0.385, H - 0.10, paint((0.01, 0.01, 0.012)), -0.05, -0.03)
        b.text(name, W * 0.42, H * 0.57, 0.92, main, glow=4.2, fit=W * 0.66, weight=0.02, spacing=1.1)
        b.text(sub, W * 0.42, H * 0.14, 0.17, main, glow=2.6, font="latin", fit=W * 0.6, spacing=1.6)
        b.slab(W - 0.86, 0.16, W - 0.16, H - 0.16, paint(main, 0.9, uneven=0.3), -0.06, -0.03)
        b.text("24" if index % 2 else "开", W - 0.51, H * 0.5, 0.52, (0.02, 0.02, 0.02), glow=0, font="latin" if index % 2 else "cjk", fit=0.5, weight=0.03)
    else:
        b.back(back)
        b.tube([(0.68 + math.cos(a / 28 * math.tau) * 0.45, H / 2 + math.sin(a / 28 * math.tau) * 0.45) for a in range(28)], WHITE if main != WHITE else AMBER, 0.022, 6, True)
        b.text(name[0], 0.68, H / 2, 0.56, main, glow=5.5, weight=0.02)
        b.text(name, W * 0.50, H * 0.52, 0.80, main, glow=5.0, fit=W * 0.42, weight=0.02)
        b.text(sub, W * 0.85, H * 0.50, 0.30, WHITE, glow=3.2, font="latin", fit=W * 0.24, weight=0.015)
        b.tube([(1.35, 0.13), (W - 0.2, 0.13)], main, 0.014, 5)


def glowing_shape(b, points, material, y=-0.06):
    mesh = bpy.data.meshes.new("shape")
    mesh.from_pydata([(b.x + px, y, b.z + pz) for px, pz in points], [], [tuple(range(len(points)))])
    mesh.materials.append(material)
    link(mesh)


def round_(cx, cz, rx, rz=None, start_=0, end=360, steps=40):
    rz = rz or rx
    return [(cx + math.cos(math.radians(start_ + (end - start_) * i / steps)) * rx, cz + math.sin(math.radians(start_ + (end - start_) * i / steps)) * rz) for i in range(steps + 1)]


def reach(cx, cz, a, w, h):
    dx, dz = math.cos(a), math.sin(a)
    far = min((w - cx if dx > 0 else cx) / max(1e-6, abs(dx)), (h - cz if dz > 0 else cz) / max(1e-6, abs(dz)))
    return cx + dx * far, cz + dz * far


def contained(points, w, h, edge=0.08):
    runs, run = [], []
    for x, z in points:
        if edge < x < w - edge and edge < z < h - edge:
            run.append((x, z))
        else:
            runs.append(run)
            run = []
    return [r for r in runs + [run] if len(r) > 2]


def film(b):
    b.back((0.004, 0.010, 0.028), 0.8, 0.5)
    glowing_shape(b, round_(1.28, 3.05, 0.72), paint((0.95, 0.10, 0.10), 1.1), -0.05)
    for i in range(46):
        x, z, long = random.uniform(0.1, 2.4), random.uniform(1.0, 4.7), random.uniform(0.2, 0.7)
        b.tube([(x, z), (x - long * 0.12, z - long)], (0.35, 0.65, 1.0), 0.006, 1.6)
    ink = paint((0.004, 0.005, 0.010))
    glowing_shape(b, [(0.30, 1.72), (0.36, 2.02), (0.62, 2.14), (0.86, 2.44), (1.70, 2.44), (1.94, 2.14), (2.20, 2.02), (2.26, 1.72)], ink, -0.07)
    for side in (-1, 1):
        glowing_shape(b, round_(1.28 + side * 0.66, 1.92, 0.15, 0.06), paint((0.85, 0.95, 1.0), 4.0), -0.08)
        glowing_shape(b, [(1.28 + side * 0.60, 1.90), (1.28 + side * 0.76, 1.90), (1.28 + side * 1.12, 1.18), (1.28 + side * 0.20, 1.18)], paint((0.16, 0.22, 0.34), 0.8), -0.055)
    b.text("雨夜", 1.28, 4.25, 1.0, WHITE, glow=3.2, weight=0.02, spacing=1.1)
    b.text("RAINLINE", 1.28, 0.86, 0.46, WHITE, glow=3.0, font="latin", fit=2.0, slant=0.12, weight=0.03)
    b.text("今晚上映", 1.28, 0.40, 0.26, AMBER, glow=3.2, weight=0.02, spacing=1.3)


def perfume(b):
    b.back((0.12, 0.010, 0.075), 0.9, 0.55)
    for i in range(7):
        a = math.radians(i * 180 / 6)
        b.tube([(1.28 + math.cos(a) * t * 0.15, 2.0 + math.sin(a) * t * 0.33 + 0.06 * math.sin(t * 0.9)) for t in range(3, 8)], PINK, 0.014, 3.5)
    glowing_shape(b, [(0.72, 1.45), (1.84, 1.45), (1.92, 1.60), (1.92, 2.70), (1.72, 2.92), (0.84, 2.92), (0.64, 2.70), (0.64, 1.60)], paint((0.85, 0.22, 0.42), 1.3, uneven=0.6), -0.08)
    glowing_shape(b, [(0.82, 1.60), (1.74, 1.60), (1.74, 2.18), (0.82, 2.30)], paint((1.0, 0.55, 0.45), 1.6), -0.09)
    b.slab(1.12, 2.92, 1.44, 3.10, paint((0.75, 0.45, 0.15), 0.9), -0.10, -0.06)
    b.slab(1.02, 3.10, 1.54, 3.55, paint((0.9, 0.72, 0.45), 1.0), -0.10, -0.06)
    b.tube([(0.64, 1.60), (0.72, 1.45), (1.84, 1.45), (1.92, 1.60), (1.92, 2.70), (1.72, 2.92), (0.84, 2.92), (0.64, 2.70)], WHITE, 0.014, 4, True, -0.12)
    b.text("夜来香", 1.28, 4.35, 0.62, WHITE, glow=3.2, fit=2.0, weight=0.02)
    b.text("NIGHT BLOOM", 1.28, 0.72, 0.34, WHITE, glow=3.0, font="latin", fit=2.0, spacing=1.2, weight=0.02)


def noodle(b):
    b.back((0.26, 0.022, 0.008), 0.95, 0.5)
    for i in range(16):
        a0, a1 = math.radians(i * 22.5), math.radians(i * 22.5 + 11)
        glowing_shape(b, [(2.56, 2.45), reach(2.56, 2.45, a0, 5.1, 5.1), reach(2.56, 2.45, a1, 5.1, 5.1)], paint((0.42, 0.05, 0.012), 0.9), -0.045)
    glowing_shape(b, round_(2.56, 2.35, 1.55, 1.35, 180, 360), paint((0.92, 0.86, 0.72), 1.0), -0.07)
    b.slab(2.06, 0.92, 3.06, 1.10, paint((0.8, 0.72, 0.58), 0.9), -0.08, -0.05)
    glowing_shape(b, round_(2.56, 2.35, 1.55, 0.34), paint((0.45, 0.10, 0.012), 1.0), -0.08)
    for i in range(6):
        b.tube([(1.35 + t * 0.13, 2.36 + 0.07 * math.sin(t * 0.9 + i * 1.1) + (i - 2.5) * 0.07) for t in range(20)], GOLD, 0.026, 1.6, y=-0.11)
    glowing_shape(b, round_(3.15, 2.40, 0.34, 0.15), paint((1.0, 0.92, 0.78), 1.1), -0.115)
    glowing_shape(b, round_(3.15, 2.40, 0.16, 0.08), paint((1.0, 0.42, 0.03), 1.3), -0.12)
    b.tube([(1.5, 2.35), (4.15, 3.75)], (0.85, 0.28, 0.05), 0.045, 1.4, y=-0.13)
    b.tube([(1.75, 2.30), (4.35, 3.50)], (0.85, 0.28, 0.05), 0.045, 1.4, y=-0.13)
    b.tube(round_(2.56, 2.28, 1.35, 1.12, 205, 335), RED, 0.03, 3.0, y=-0.09)
    for i in range(3):
        b.tube([(1.55 + i * 0.55 + 0.12 * math.sin(t * 0.8 + i), 2.95 + t * 0.09) for t in range(10)], WHITE, 0.022, 3.0)
    b.text("大碗面", 1.95, 4.40, 0.86, WHITE, glow=3.2, fit=2.7, weight=0.026)
    b.text("BIG BOWL", 4.05, 4.40, 0.42, GOLD, glow=3.4, font="latin", fit=1.6, slant=0.12, weight=0.03)
    b.text("24H NOODLES", 2.56, 0.48, 0.50, WHITE, glow=3.0, font="latin", fit=3.8, weight=0.03)


def phone(b):
    b.back((0.008, 0.035, 0.09), 0.9, 0.5)
    for i in range(6):
        for run in contained(round_(3.5, 2.6, 1.1 + i * 0.36, None, 0, 360, 72), 5.12, 5.12):
            b.tube(run, [CYAN, BLUE, VIOLET][i % 3], 0.012, 2.4, y=-0.05)
    corner = [(2.75, 0.85), (4.25, 0.85), (4.38, 0.98), (4.38, 4.22), (4.25, 4.35), (2.75, 4.35), (2.62, 4.22), (2.62, 0.98)]
    glowing_shape(b, corner, paint((0.006, 0.006, 0.010)), -0.10)
    glowing_shape(b, [(2.74, 0.98), (4.26, 0.98), (4.26, 4.22), (2.74, 4.22)], paint((0.03, 0.10, 0.30), 1.1, uneven=0.7), -0.105)
    for i in range(6):
        b.tube([(2.76 + t * 0.115, 1.3 + i * 0.22 + 0.24 * math.sin(t * 0.45 + i * 0.6)) for t in range(14)], [PINK, AMBER, CYAN][i % 3], 0.022, 3.6, y=-0.13)
    b.text("22:48", 3.5, 3.55, 0.46, WHITE, glow=3.0, font="latin", fit=1.2, y=-0.14, weight=0.01)
    b.tube(corner, COOL, 0.022, 4.5, True, -0.12)
    b.text("光年", 1.30, 3.35, 0.95, WHITE, glow=3.2, weight=0.022)
    b.text("手机", 1.30, 2.35, 0.95, WHITE, glow=3.2, weight=0.022)
    b.text("SEE THE NIGHT", 1.30, 1.25, 0.28, CYAN, glow=4.0, font="latin", fit=2.0, weight=0.02)


def radio(b):
    b.back((0.030, 0.012, 0.075), 0.9, 0.5)
    for i in range(24):
        tall = 0.35 + 1.5 * abs(math.sin(i * 0.55) * math.cos(i * 0.21 + 0.6))
        for step in range(int(tall / 0.16)):
            tone = [CYAN, BLUE, VIOLET, PINK][min(3, step // 3)]
            b.slab(0.42 + i * 0.18, 1.30 + step * 0.16, 0.54 + i * 0.18, 1.42 + step * 0.16, paint(tone, 1.9), -0.07, -0.05)
    b.text("午夜电台", 2.56, 4.22, 0.92, WHITE, glow=3.2, fit=4.0, weight=0.024)
    b.text("FM 98.4", 2.56, 3.42, 0.62, AMBER, glow=4.0, font="latin", fit=2.8, slant=0.12, weight=0.03)
    b.text("NIGHT RADIO", 2.56, 0.66, 0.52, WHITE, glow=3.0, font="latin", fit=3.8, spacing=1.1, weight=0.025)
    b.ring(0.18, VIOLET, 0.12, 0.02, 4)


def ribbons():
    def strip(z, back, glow=0.9):
        b = Board(0, z, 20.48, 2.56)
        b.slab(-1, 0, 21.5, 2.56, paint(back, glow))
        return b
    b = strip(17.92, (0.004, 0.004, 0.006), 0)
    for i in range(-1, 9):
        x = i * 2.56
        mesh = bpy.data.meshes.new("chevron")
        points = [(x + 0.35, 0.28), (x + 1.25, 0.28), (x + 2.15, 1.28), (x + 1.25, 2.28), (x + 0.35, 2.28), (x + 1.25, 1.28)]
        mesh.from_pydata([(px, -0.05, 17.92 + pz) for px, pz in points], [], [(0, 1, 2, 5), (5, 2, 3, 4)])
        mesh.materials.append(paint((1.0, 0.24, 0.01), 2.4))
        link(mesh)
    b = strip(15.36, (0.010, 0.012, 0.022), 0.6)
    for i in range(-1, 3):
        x = i * 10.24
        b.text("YUNXIN DRIFT", x + 4.3, 1.28, 1.75, WHITE, glow=2.6, font="latin", fit=7.4, slant=0.2, weight=0.035)
        b.tube([(x + 8.5, 0.5), (x + 9.0, 1.28), (x + 8.5, 2.06)], AMBER, 0.09, 6)
        b.tube([(x + 9.0, 0.5), (x + 9.5, 1.28), (x + 9.0, 2.06)], CYAN, 0.09, 6)
    b = strip(12.80, (0.10, 0.008, 0.02), 0.9)
    for i in range(-1, 5):
        x = i * 5.12
        b.text("夜市", x + 1.45, 1.28, 1.7, GOLD, glow=3.0, weight=0.03)
        b.text("OPEN", x + 3.85, 1.28, 1.1, WHITE, glow=2.6, font="latin", fit=1.9, weight=0.03)
    b = strip(10.24, (0.004, 0.012, 0.035), 0.9)
    for i in range(9):
        tone = [CYAN, BLUE, VIOLET, PINK, AMBER][i % 5]
        b.tube([(-0.5 + t * 0.2, 1.28 + (0.95 - i * 0.05) * math.sin((t * 0.2 - 0.5) / 20.48 * math.tau * (1 + i % 3) + i * 0.8)) for t in range(110)], tone, 0.05, 3.5)
    b = strip(7.68, (0.002, 0.012, 0.022), 0.6)
    for i in range(-1, 17):
        x = i * 1.28
        b.tube([(x + 0.25, 0.45), (x + 0.85, 1.28), (x + 0.25, 2.11)], CYAN, 0.075, 2.6)
    b = strip(5.12, (0.030, 0.004, 0.014), 0.6)
    for i in range(-1, 9):
        x = i * 2.56
        glowing_shape(b, [(x + 0.20, 0.34), (x + 1.15, 0.34), (x + 1.85, 1.28), (x + 1.15, 2.22), (x + 0.20, 2.22), (x + 0.90, 1.28)], paint((1.0, 0.04, 0.26) if i % 2 else (0.9, 0.85, 0.8), 1.8), -0.05)
    b = strip(2.56, (0.004, 0.018, 0.010), 0.6)
    for i in range(-1, 3):
        x = i * 10.24
        b.text("午夜电台", x + 2.3, 1.28, 1.35, GREEN, glow=3.4, fit=4.2, weight=0.02)
        b.text("FM 98.4  ON AIR", x + 7.3, 1.28, 1.0, WHITE, glow=2.6, font="latin", fit=4.9, weight=0.025)
    b = strip(0.0, (0.05, 0.010, 0.002), 0.7)
    for i in range(-1, 3):
        x = i * 10.24
        b.text("大碗面", x + 2.0, 1.28, 1.5, GOLD, glow=3.2, fit=3.6, weight=0.02)
        b.text("24H NOODLES", x + 7.0, 1.28, 1.1, WHITE, glow=2.6, font="latin", fit=5.2, slant=0.15, weight=0.03)


def main():
    kind, out = sys.argv[sys.argv.index("--") + 1:][:2]
    scene = start()
    folder = os.path.join(bpy.utils.resource_path("LOCAL"), "datafiles", "fonts")
    FONTS["cjk"] = bpy.data.fonts.load(os.path.join(folder, "Noto Sans CJK Regular.woff2"))
    FONTS["latin"] = bpy.data.fonts.load(os.path.join(folder, "Inter.woff2"))
    wide, tall, width, height = 20.48, 20.48, 2048, 2048
    if kind == "signs":
        for index in range(32):
            blade(index, Board(index % 16 * 1.28, 15.36 - index // 16 * 5.12, 1.28, 5.12))
        for index in range(16):
            fascia(index, Board(index % 4 * 5.12, 5.12 + (3 - index // 4) * 1.28, 5.12, 1.28))
        posters(Board(0, 0, 10.24, 5.12), Board(10.24, 0, 5.12, 5.12), Board(15.36, 0, 5.12, 5.12))
    elif kind == "signs2":
        for index in range(16):
            more_blade(index, Board(index * 1.28, 15.36, 1.28, 5.12))
        for index in range(32):
            more_fascia(index, Board(index % 4 * 5.12, 5.12 + (7 - index // 4) * 1.28, 5.12, 1.28))
        for index, make in enumerate((film, perfume, noodle, phone, radio)):
            make(Board([0, 2.56, 5.12, 10.24, 15.36][index], 0, 2.56 if index < 2 else 5.12, 5.12))
    else:
        ribbons()
        width, height = 1024, 1024
    camera = bpy.data.cameras.new("Eye")
    camera.type, camera.ortho_scale = "ORTHO", max(wide, tall)
    eye = bpy.data.objects.new("Eye", camera)
    eye.location = (wide / 2, -30, tall / 2)
    eye.rotation_euler = (math.pi / 2, 0, 0)
    scene.collection.objects.link(eye)
    scene.camera = eye
    scene.render.resolution_x, scene.render.resolution_y = width, height
    scene.render.filepath = out
    bpy.ops.render.render(write_still=True)


main()
