import math
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from prepare_city_cars import Parked, write

CARS = ("hatch", "mini", "suv", "wagon")
ROLES = {"rubber": "tyre", "dark": "tyre"}
BUDGET = 2900


class Scooter:
    def __init__(self, kit):
        self.kit, self.shells = kit, {}

    def put(self, role, verts, faces, angle=50):
        self.shells.setdefault(role, self.kit.Shell()).solid(verts, faces, angle)

    def loft(self, role, rows, count=14, power=2.6, angle=50):
        sections = []
        for y, z, wide, high in rows:
            turn = [math.tau * (k + 0.5) / count for k in range(count)]
            bend = lambda v: math.copysign(abs(v) ** (2 / power), v)
            sections.append([Vector((wide / 2 * bend(math.cos(a)), y, z + high / 2 * bend(math.sin(a)))) for a in turn])
        self.put(role, *self.kit.outward(*self.kit.sweep(sections)), angle)

    def tube(self, role, points, radius, sides=6):
        self.put(role, *self.kit.tube([Vector(p) for p in points], radius, sides), 60)

    def disc(self, role, profile, middle, count=16, turn=Matrix(), angle=40):
        self.put(role, *self.kit.outward_lathe(profile, count, Matrix.Translation(middle) @ turn), angle)

    def wheel(self, y):
        for side in (Matrix(), Matrix.Rotation(math.pi, 4, "Z")):
            self.disc("tyre", [(0.034, 0.135), (0.046, 0.186), (0.0, 0.23)], (0, y, 0.23), turn=side, angle=70)
            self.disc("alloy", [(0.036, 0.137), (0.012, 0.108), (0.034, 0.042), (0.044, 0)], (0, y, 0.23), 12, side)

    def shield(self):
        sections = []
        for z, y, wide, bow in ((0.245, 0.33, 0.17, 0.01), (0.30, 0.385, 0.19, 0.03), (0.45, 0.40, 0.225, 0.07), (0.65, 0.375, 0.235, 0.08), (0.82, 0.335, 0.20, 0.07), (0.94, 0.30, 0.13, 0.04), (0.985, 0.285, 0.06, 0.01)):
            ring = [(wide * k / 3, y - bow * (k / 3) ** 2) for k in range(-3, 4)]
            sections.append([Vector((x, v, z)) for x, v in ring] + [Vector((x * 0.96, v - 0.032, z)) for x, v in ring[::-1]])
        self.put("paint", *self.kit.outward(*self.kit.sweep(sections)), 50)
        spine = [Vector((0, y + 0.012, z)) for z, y in ((0.42, 0.40), (0.55, 0.392), (0.70, 0.368), (0.84, 0.334), (0.95, 0.302))]
        self.put("paint", *self.kit.tube(spine, 0.034, 8), 60)

    def guard(self):
        sections = []
        for k in range(10):
            a = math.radians(-8 + 168 * k / 9)
            sections.append([Vector((x, 0.62 + (0.262 + rise) * math.cos(a), 0.23 + (0.262 + rise) * math.sin(a))) for x, rise in ((-0.072, -0.05), (-0.066, 0.0), (-0.036, 0.020), (0.036, 0.020), (0.066, 0.0), (0.072, -0.05))])
        self.put("paint", *self.kit.outward(*self.kit.sweep(sections)), 50)

    def built(self):
        for y in (-0.62, 0.62):
            self.wheel(y)
        self.loft("paint", [(-0.90, 0.60, 0.10, 0.08), (-0.86, 0.58, 0.24, 0.24), (-0.74, 0.54, 0.38, 0.40), (-0.56, 0.52, 0.44, 0.47), (-0.38, 0.52, 0.42, 0.47), (-0.22, 0.50, 0.34, 0.47), (-0.12, 0.45, 0.27, 0.42), (-0.06, 0.34, 0.24, 0.22)])
        self.loft("tyre", [(-0.85, 0.785, 0.13, 0.05), (-0.78, 0.79, 0.23, 0.10), (-0.58, 0.785, 0.28, 0.11), (-0.44, 0.765, 0.28, 0.10), (-0.24, 0.765, 0.25, 0.10), (-0.13, 0.755, 0.17, 0.07), (-0.10, 0.75, 0.10, 0.03)], 12, 3.0)
        self.loft("paint", [(-0.20, 0.265, 0.30, 0.09), (0.02, 0.255, 0.38, 0.08), (0.26, 0.255, 0.38, 0.08), (0.36, 0.265, 0.33, 0.07)], 10, 4.0, 40)
        self.loft("tyre", [(-0.06, 0.297, 0.26, 0.012), (0.28, 0.297, 0.28, 0.012)], 4, 9.0, 30)
        self.shield()
        self.guard()
        self.tube("alloy", [(0, 0.60, 0.25), (0, 0.50, 0.50), (0, 0.42, 0.62)], 0.030, 8)
        self.loft("paint", [(0.17, 1.02, 0.08, 0.08), (0.22, 1.02, 0.17, 0.14), (0.31, 1.02, 0.19, 0.17), (0.385, 1.025, 0.17, 0.165)], 12, 2.2)
        front = Matrix.Rotation(math.pi / 2, 4, "Z")
        self.disc("alloy", [(-0.01, 0.084), (0.012, 0.082), (0.014, 0.068)], (0, 0.385, 1.025), 14, front)
        self.disc("head", [(0.010, 0.070), (0.024, 0.045), (0.030, 0)], (0, 0.385, 1.025), 14, front, 70)
        for side in (-1, 1):
            self.tube("alloy", [(side * 0.07, 0.27, 1.04), (side * 0.22, 0.25, 1.055)], 0.014)
            self.tube("tyre", [(side * 0.21, 0.252, 1.055), (side * 0.34, 0.225, 1.055)], 0.020, 8)
            self.tube("alloy", [(side * 0.16, 0.275, 1.05), (side * 0.225, 0.275, 1.12), (side * 0.285, 0.26, 1.20)], 0.007, 4)
            back = Matrix.Rotation(-math.pi / 2, 4, "Z")
            self.disc("tyre", [(-0.004, 0.056), (0.014, 0.050), (0.024, 0)], (side * 0.295, 0.26, 1.235), 12, front, 60)
            self.disc("alloy", [(0.004, 0.056), (0.004, 0)], (side * 0.295, 0.26, 1.235), 12, back)
            self.tube("tyre", [(side * 0.05, -0.12, 0.24), (side * 0.13, -0.16, 0.01)], 0.013, 5)
        self.loft("tail", [(-0.935, 0.60, 0.09, 0.05), (-0.90, 0.60, 0.13, 0.08), (-0.86, 0.60, 0.12, 0.08)], 10, 3.0)
        self.put("alloy", *self.kit.block((0.17, 0.008, 0.12), (0, -0.895, 0.43), Matrix.Rotation(math.radians(-12), 3, "X")), 30)
        self.tube("alloy", [(0.12, -0.30, 0.18), (0.155, -0.44, 0.17), (0.16, -0.80, 0.21)], 0.042, 8)
        return [(f"scooter_{role}", [(0, shell)]) for role, shell in self.shells.items()]


def main(folder, target):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    models = []
    for key in CARS:
        car = Parked(folder, key).build(BUDGET, True).checked(BUDGET)
        roles = {}
        for role, shell in car.shells.items():
            roles.setdefault(ROLES.get(role, role), []).append((0, shell))
        models += [(f"{key}_{role}", shells) for role, shells in roles.items()]
    write(target, "/Parked", models + Scooter(car.kit).built())


if __name__ == "__main__":
    main(*sys.argv[sys.argv.index("--") + 1:])
