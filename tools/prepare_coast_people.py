import math
import os
import random
import sys

import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from prepare_stage_cards import finish, reset, tone_material

random.seed(2207)
WIDE, TALL = 1.1, 2.2
SKIN = [(0.62, 0.36, 0.24), (0.48, 0.265, 0.17), (0.30, 0.160, 0.100), (0.68, 0.43, 0.31)]
WHITE, NAVY, SAND, DENIM = (0.78, 0.76, 0.71), (0.035, 0.065, 0.16), (0.52, 0.42, 0.29), (0.11, 0.18, 0.31)
RED, TEAL, MUSTARD, ROSE, OLIVE, INK = (0.52, 0.055, 0.045), (0.05, 0.28, 0.31), (0.62, 0.40, 0.075), (0.66, 0.29, 0.29), (0.17, 0.20, 0.09), (0.035, 0.035, 0.042)
HAIR = [(0.045, 0.028, 0.020), (0.16, 0.085, 0.040), (0.42, 0.28, 0.13), (0.10, 0.060, 0.040)]


class Figure:
    def __init__(self, x, z, scale=1.0, turn=0.0, depth=0.0):
        self.x, self.z, self.scale, self.turn, self.depth, self.parts = x, z, scale, turn, depth, []

    def at(self, p):
        c, s = math.cos(self.turn), math.sin(self.turn)
        x, y, z = p
        return Vector((self.x + (x * c - y * s) * self.scale, self.depth + (x * s + y * c) * self.scale, self.z + z * self.scale))

    def limb(self, a, b, ra, rb, paint, flat=1.0):
        self.parts.append((self.at(a), self.at(b), ra * self.scale, rb * self.scale, paint, flat))

    def chain(self, points, radii, paint):
        for index in range(len(points) - 1):
            self.limb(points[index], points[index + 1], radii[index], radii[index + 1], paint[index] if isinstance(paint, list) else paint)


def stripes(one, two, pitch=0.07):
    return lambda t, p: one if (p.z / pitch) % 1 < 0.55 else two


def tint(paint, t, p):
    return paint(t, p) if callable(paint) else paint


def split(one, two, share):
    return lambda t, p: tint(one if t < share else two, t, p)


def human(x, z, skin, hair, top, legs, pose, scale=1.0, turn=0.0, depth=0.0, female=False, sleeve=0.55, short=0.55, dress=None, hat=None, shoes=WHITE, bag=None, long_hair=False):
    f = Figure(x, z, scale, turn, depth)
    hip, sway = pose.get("hip", 0.93), pose.get("sway", 0.0)
    pelvis, chest, neck = (sway, 0, hip), (sway * 0.4 + pose.get("lean", 0), pose.get("fold", 0) * 0.5, hip + 0.42), (pose.get("lean", 0) * 1.3, pose.get("fold", 0), hip + 0.55)
    wide = 0.155 if female else 0.185
    f.limb((pelvis[0] - 0.055, 0, hip), (pelvis[0] + 0.055, 0, hip), 0.125, 0.125, legs if dress is None else dress)
    f.limb((pelvis[0], 0, hip + 0.06), (chest[0], chest[1], hip + 0.24), 0.118 if female else 0.135, 0.125 if female else 0.145, top)
    f.limb((chest[0] - wide * 0.45, chest[1], hip + 0.36), (chest[0] + wide * 0.45, chest[1], hip + 0.36), 0.125 if female else 0.138, 0.125 if female else 0.138, top)
    f.limb((chest[0] - wide * 0.80, chest[1], hip + 0.465), (chest[0] + wide * 0.80, chest[1], hip + 0.465), 0.066, 0.066, top)
    f.limb((neck[0], neck[1], hip + 0.48), (neck[0], neck[1], hip + 0.62), 0.050, 0.046, skin)
    head = (neck[0] + pose.get("tip", 0), neck[1] - 0.02, hip + 0.735)
    f.limb((head[0], head[1] - 0.01, head[2] - 0.035), (head[0], head[1], head[2] + 0.045), 0.076, 0.092, skin)
    f.limb((head[0], head[1] + 0.022, head[2] + 0.030), (head[0], head[1] + 0.030, head[2] + 0.055), 0.098, 0.090, hair)
    f.limb((head[0] - 0.045, head[1] - 0.030, head[2] + 0.092), (head[0] + 0.045, head[1] - 0.022, head[2] + 0.096), 0.058, 0.058, hair)
    if long_hair:
        for side in (-1, 1):
            f.limb((head[0] + side * 0.070, head[1] + 0.02, head[2] + 0.05), (head[0] + side * 0.082, head[1] + 0.03, head[2] - 0.15), 0.040, 0.034, hair)
        f.limb((head[0], head[1] + 0.055, head[2] + 0.02), (head[0], head[1] + 0.085, head[2] - 0.20), 0.080, 0.055, hair)
    if hat:
        f.limb((head[0], head[1], head[2] + 0.072), (head[0], head[1], head[2] + 0.135), 0.100, 0.085, hat[0])
        if hat[1]:
            for k in range(14):
                a = math.tau * k / 14
                f.limb((head[0], head[1], head[2] + 0.075), (head[0] + math.cos(a) * hat[1], head[1] + math.sin(a) * hat[1], head[2] + 0.055), 0.016, 0.012, hat[0])
        else:
            f.limb((head[0], head[1] - 0.06, head[2] + 0.075), (head[0], head[1] - 0.18, head[2] + 0.060), 0.040, 0.022, hat[0])
    for side in (-1, 1):
        shoulder = (chest[0] + side * (wide + 0.02), chest[1], hip + 0.455)
        elbow, hand = pose["arms"][0 if side < 0 else 1]
        elbow, hand = tuple(s + e for s, e in zip(shoulder, elbow)), tuple(s + e for s, e in zip(shoulder, hand))
        f.chain([shoulder, elbow], [0.056, 0.042], split(top, skin, sleeve) if sleeve < 1 else top)
        f.chain([elbow, hand], [0.041, 0.030], skin if sleeve <= 1 else top)
        f.limb(hand, tuple(h + (h - e) * 0.22 for h, e in zip(hand, elbow)), 0.036, 0.026, skin)
        root = (pelvis[0] + side * 0.082, 0, hip - 0.02)
        knee, foot = pose["legs"][0 if side < 0 else 1]
        cover = dress if dress else legs
        f.chain([root, knee], [0.092, 0.060], split(cover, skin, short) if short < 1 else cover)
        f.chain([knee, foot], [0.058, 0.038], skin if short <= 1 else cover)
        f.limb((foot[0], foot[1] + 0.02, foot[2] - 0.035), (foot[0] + side * 0.03, foot[1] - 0.15, foot[2] - 0.050), 0.042, 0.034, shoes)
    if dress:
        for k in range(12):
            a = math.tau * k / 12
            f.limb((pelvis[0] + math.cos(a) * 0.07, math.sin(a) * 0.05, hip + 0.02), (pelvis[0] + math.cos(a) * 0.20 + 0.03 * math.sin(k * 2.1), math.sin(a) * 0.15, hip - pose.get("hem", 0.44)), 0.075, 0.034, dress)
    if bag:
        f.limb((chest[0] + wide + 0.05, 0.02, hip + 0.02), (chest[0] + wide + 0.07, 0.02, hip - 0.14), 0.085, 0.105, bag)
    return f


def build(figures):
    points, faces, owners, marks = [], [], [], []
    for figure in figures:
        for a, b, ra, rb, paint, _ in figure.parts:
            axis = b - a
            long = max(axis.length, 1e-4)
            way = axis / long
            u = way.cross(Vector((0, 1, 0)) if abs(way.y) < 0.9 else Vector((1, 0, 0))).normalized()
            v = way.cross(u)
            rings = [(-ra * 0.98, ra * 0.2), (-ra * 0.80, ra * 0.60), (-ra * 0.45, ra * 0.89), (0, ra), (long, rb), (long + rb * 0.45, rb * 0.89), (long + rb * 0.80, rb * 0.60), (long + rb * 0.98, rb * 0.2)]
            first, sides = len(points), 12
            for along, radius in rings:
                for k in range(sides):
                    angle = math.tau * k / sides
                    points.append(a + way * along + (u * math.cos(angle) + v * math.sin(angle)) * radius)
            for ring in range(len(rings) - 1):
                for k in range(sides):
                    n = (k + 1) % sides
                    faces.append((first + ring * sides + k, first + ring * sides + n, first + (ring + 1) * sides + n, first + (ring + 1) * sides + k))
            faces.append(tuple(first + k for k in reversed(range(sides))))
            faces.append(tuple(first + (len(rings) - 1) * sides + k for k in range(sides)))
            marks.append((np.array(a), np.array(b), ra, rb, paint))
    mesh = bpy.data.meshes.new("People")
    mesh.from_pydata([tuple(p) for p in points], [], faces)
    item = bpy.data.objects.new("People", mesh)
    bpy.context.scene.collection.objects.link(item)
    bpy.context.view_layer.objects.active = item
    item.select_set(True)
    for kind, values in (("REMESH", dict(mode="VOXEL", voxel_size=0.0085, use_smooth_shade=True)), ("SMOOTH", dict(factor=0.5, iterations=3))):
        change = item.modifiers.new(kind, kind)
        for key, value in values.items():
            setattr(change, key, value)
        bpy.ops.object.modifier_apply(modifier=change.name)
    mesh = item.data
    spots = np.empty(len(mesh.vertices) * 3, np.float32)
    mesh.vertices.foreach_get("co", spots)
    spots = spots.reshape(-1, 3)
    best, tones = np.full(len(spots), 9.0, np.float32), np.zeros((len(spots), 4), np.float32)
    tones[:, 3] = 1
    for a, b, ra, rb, paint in marks:
        axis = b - a
        t = np.clip(((spots - a) @ axis) / max(1e-8, axis @ axis), 0, 1)
        gap = np.linalg.norm(spots - (a + t[:, None] * axis), axis=1) - (ra + (rb - ra) * t)
        near = gap < best
        best[near] = gap[near]
        if callable(paint):
            for index in np.nonzero(near)[0]:
                tones[index, :3] = paint(t[index], Vector(spots[index]))
        else:
            tones[near, :3] = paint
    layer = mesh.color_attributes.new("Tone", "FLOAT_COLOR", "POINT")
    layer.data.foreach_set("color", tones.ravel())
    item.data.materials.append(tone_material("Cloth", 0.0))


STAND = [((-0.10, 0, 0.47), (-0.11, 0.02, 0.085)), ((0.10, -0.03, 0.47), (0.12, -0.02, 0.085))]
EASY = [((-0.09, 0, 0.47), (-0.09, 0.03, 0.085)), ((0.14, -0.08, 0.48), (0.21, -0.05, 0.085))]
WALK = [((-0.06, -0.14, 0.50), (-0.02, -0.10, 0.10)), ((0.10, 0.06, 0.48), (0.16, 0.26, 0.13))]
SIT = [((-0.11, -0.40, 0.48), (-0.12, -0.43, 0.085)), ((0.11, -0.40, 0.48), (0.17, -0.40, 0.085))]
REST = ((-0.05, 0.02, -0.27), (-0.04, -0.06, -0.51))


def flip(arm):
    return tuple((-x, y, z) for x, y, z in arm)


HANDHIP = ((-0.17, 0.03, -0.20), (-0.02, -0.02, -0.40))
WAVE = ((-0.13, -0.02, 0.22), (-0.05, -0.08, 0.50))
PHONE = ((-0.06, -0.15, -0.14), (0.10, -0.32, 0.12))
RAIL = ((-0.07, -0.10, -0.24), (-0.06, -0.34, -0.26))
HOLD = ((-0.12, -0.04, -0.22), (0.02, -0.22, -0.20))


def cast():
    def cell(index):
        return (index % 8 + 0.5) * WIDE, (1 - index // 8) * TALL + 0.02
    out = []
    def add(index, *people):
        x, z = cell(index)
        for person in people:
            dx = person.pop("dx", 0)
            dz = person.pop("dz", 0)
            out.append(human(x + dx, z + dz, **person))
    add(0, dict(skin=SKIN[0], hair=HAIR[1], top=WHITE, legs=NAVY, pose=dict(arms=[HANDHIP, flip(REST)], legs=EASY, sway=-0.03), hat=(SAND, 0.0)))
    add(1, dict(skin=SKIN[3], hair=HAIR[2], top=RED, legs=RED, dress=RED, female=True, long_hair=True, sleeve=0.05, pose=dict(arms=[REST, flip(((-0.16, 0.0, 0.16), (0.02, -0.02, 0.33)))], legs=STAND, hem=0.40), hat=(SAND, 0.21), short=0.2, shoes=SAND))
    add(2, dict(skin=SKIN[1], hair=HAIR[0], top=TEAL, legs=SAND, pose=dict(arms=[PHONE, flip(PHONE)], legs=EASY)))
    out[-1].limb((-0.07, -0.36, 1.50), (0.07, -0.36, 1.50), 0.035, 0.035, INK)
    add(3, dict(skin=SKIN[0], hair=HAIR[3], top=stripes(WHITE, NAVY), legs=DENIM, female=True, long_hair=True, pose=dict(arms=[WAVE, flip(REST)], legs=EASY, lean=0.02), short=0.42))
    add(4, dict(skin=SKIN[1], hair=HAIR[0], top=OLIVE, legs=SAND, pose=dict(arms=[((-0.12, -0.10, 0.10), (0.02, -0.12, 0.26)), flip(((-0.12, -0.10, 0.10), (0.02, -0.12, 0.26)))], legs=STAND)),
        dict(dz=0.89, skin=SKIN[1], hair=HAIR[0], top=MUSTARD, legs=DENIM, scale=0.60, depth=0.07, pose=dict(arms=[((-0.20, 0, 0.10), (-0.34, -0.03, 0.34)), flip(((-0.20, 0, 0.10), (-0.34, -0.03, 0.34)))], legs=[((-0.16, -0.18, 0.84), (-0.15, -0.26, 0.42)), ((0.16, -0.18, 0.84), (0.15, -0.26, 0.42))])))
    add(5, dict(dx=-0.19, skin=SKIN[2], hair=HAIR[0], top=WHITE, legs=INK, pose=dict(arms=[REST, flip(((-0.17, 0.06, -0.10), (-0.36, 0.04, -0.12)))], legs=STAND), short=1.2),
        dict(dx=0.20, skin=SKIN[2], hair=HAIR[0], top=MUSTARD, legs=MUSTARD, dress=MUSTARD, female=True, long_hair=True, sleeve=0.05, scale=0.93, pose=dict(arms=[HOLD, flip(REST)], legs=EASY, hem=0.55, lean=-0.03), short=0.2, shoes=SAND))
    add(6, dict(skin=SKIN[3], hair=HAIR[2], top=TEAL, legs=RED, scale=0.68, pose=dict(arms=[((-0.18, 0, 0.16), (-0.24, -0.04, 0.44)), flip(((-0.18, 0, 0.16), (-0.24, -0.04, 0.44)))], legs=[((-0.14, -0.04, 0.50), (-0.20, 0.06, 0.16)), ((0.16, -0.10, 0.54), (0.24, 0.02, 0.24))], hip=0.96)))
    add(7, dict(skin=SKIN[1], hair=HAIR[2], top=SKIN[1], legs=TEAL, pose=dict(arms=[REST, flip(((-0.14, 0.02, -0.20), (0.0, -0.05, -0.42)))], legs=WALK), short=0.62, shoes=SKIN[1]))
    for step in range(9):
        t = step / 8
        out[-1].limb((0.30, -0.02, 0.10 + t * 1.75), (0.30, -0.02, 0.10 + min(1, t + 0.13) * 1.75), 0.02 + 0.105 * math.sin(min(1, t * 1.06 + 0.10) * math.pi) ** 0.7, 0.02 + 0.105 * math.sin(min(1, t * 1.06 + 0.22) * math.pi) ** 0.7, WHITE if step % 4 else RED)
    add(8, dict(dz=-0.02, skin=SKIN[0], hair=HAIR[0], top=NAVY, legs=SAND, pose=dict(arms=[RAIL, flip(((-0.12, 0.02, -0.24), (-0.10, -0.12, -0.46)))], legs=SIT, hip=0.53, fold=-0.05)))
    add(9, dict(skin=SKIN[3], hair=HAIR[1], top=WHITE, legs=ROSE, female=True, long_hair=True, pose=dict(arms=[HOLD, flip(HOLD)], legs=[((-0.08, -0.40, 0.50), (0.02, -0.46, 0.14)), ((0.09, -0.40, 0.52), (-0.03, -0.44, 0.085))], hip=0.53, tip=0.03), hat=(WHITE, 0.17), short=0.7))
    add(10, dict(skin=SKIN[0], hair=HAIR[3], top=stripes(RED, WHITE, 0.09), legs=NAVY, turn=math.pi * 0.96, pose=dict(arms=[RAIL, flip(RAIL)], legs=EASY, fold=-0.10), short=0.5))
    add(11, dict(skin=SKIN[2], hair=HAIR[0], top=RED, legs=INK, pose=dict(arms=[((-0.12, 0.12, -0.20), (-0.06, -0.08, -0.16)), flip(((-0.10, -0.12, -0.20), (-0.02, -0.30, -0.02)))], legs=[((-0.08, -0.24, 0.60), (-0.08, -0.12, 0.26)), ((0.09, 0.08, 0.50), (0.10, 0.34, 0.30))]), sleeve=0.1, short=0.45))
    add(12, dict(skin=SKIN[1], hair=HAIR[0], top=WHITE, legs=INK, pose=dict(arms=[REST, flip(((-0.12, -0.06, -0.16), (-0.14, -0.20, 0.10)))], legs=WALK), sleeve=1.5, short=1.2, shoes=INK))
    for k in range(10):
        a = math.tau * k / 10
        out[-1].limb((0.33, -0.22, 1.545), (0.33 + math.cos(a) * 0.17, -0.22 + math.sin(a) * 0.17, 1.545), 0.012, 0.012, (0.55, 0.55, 0.56))
    out[-1].limb((0.28, -0.22, 1.56), (0.28, -0.22, 1.70), 0.030, 0.016, TEAL)
    out[-1].limb((0.40, -0.24, 1.56), (0.40, -0.24, 1.66), 0.032, 0.034, MUSTARD)
    add(13, dict(skin=SKIN[1], hair=HAIR[1], top=SKIN[1], legs=RED, pose=dict(arms=[HANDHIP, flip(HANDHIP)], legs=STAND), short=0.5, shoes=SKIN[1]))
    add(14, dict(skin=SKIN[3], hair=HAIR[2], top=ROSE, legs=WHITE, dress=ROSE, female=True, sleeve=0.05, long_hair=True, pose=dict(arms=[((-0.08, -0.10, -0.24), (-0.05, -0.26, -0.42)), flip(REST)], legs=WALK, hem=0.62), bag=SAND, short=0.2, hat=(WHITE, 0.15), shoes=SAND))
    add(15, dict(skin=SKIN[0], hair=HAIR[0], top=(0.62, 0.15, 0.025), legs=INK, pose=dict(arms=[HANDHIP, flip(((-0.10, -0.08, -0.22), (-0.04, -0.30, -0.16)))], legs=STAND), sleeve=1.5, short=1.2, hat=(INK, 0.0), shoes=INK))
    return out


if __name__ == "__main__":
    scene = reset(2048, 1024, WIDE * 8, TALL * 2, 0.62, 1.9)
    scene.cycles.samples = int(os.environ.get("COAST_SAMPLES", "64"))
    build(cast())
    finish(scene, sys.argv[sys.argv.index("--") + 1])
