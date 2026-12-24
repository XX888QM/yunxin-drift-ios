import math
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree


FRONT_ANGLES = (-0.55, -0.4675, -0.385, -0.32, -0.26, -0.20, -0.145, -0.08,
                0.0, 0.08, 0.145, 0.20, 0.26, 0.32, 0.385, 0.4675, 0.55)
HUB_SHIFTS = (-0.0245, 0.0, 0.0245)
WHEELS = ("WheelFrontL", "WheelFrontR", "WheelRearL", "WheelRearR")


def inputs(argv):
    if "--" not in argv or not argv[argv.index("--") + 1:]:
        raise ValueError("Expected at least one car file or directory after --")
    paths = []
    for argument in argv[argv.index("--") + 1:]:
        path = Path(argument).expanduser().resolve(strict=True)
        candidates = sorted(path.glob("Smooth*.usdz")) if path.is_dir() else [path]
        if not candidates:
            raise ValueError(f"No Smooth*.usdz cars in {path}")
        for asset in candidates:
            if not asset.is_file() or asset.suffix.lower() != ".usdz":
                raise ValueError(f"Expected a .usdz file, got {asset}")
            paths.append(asset)
    return paths


def geometry(objects):
    points, faces, owners = [], [], []
    for obj in objects:
        start = len(points)
        points.extend(obj.matrix_world @ vertex.co for vertex in obj.data.vertices)
        triangles = obj.data.loop_triangles
        if not triangles:
            raise ValueError(f"Empty mesh {obj.name}")
        faces.extend(tuple(i + start for i in tri.vertices) for tri in triangles)
        owners.extend([obj.name] * len(triangles))
    if not faces or not all(math.isfinite(value) for p in points for value in p):
        raise ValueError("Missing triangles or non-finite coordinates")
    return points, faces, owners


def require_background():
    options = sys.argv[:sys.argv.index("--")] if "--" in sys.argv else sys.argv
    if not bpy.app.background or bpy.data.filepath or "--factory-startup" not in options:
        raise RuntimeError("Run in a fresh background Blender with --factory-startup")


def check(asset):
    require_background()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if bpy.ops.wm.usd_import(filepath=str(asset)) != {"FINISHED"}:
        raise RuntimeError("USD import did not finish")
    bpy.context.view_layer.update()
    scene = bpy.context.scene
    wheels = [scene.objects[name] for name in WHEELS]
    moving = {child for wheel in wheels for child in wheel.children_recursive}
    fixed = [obj for obj in scene.objects if obj.type == "MESH" and obj not in moving]
    names = {obj.name for obj in fixed}
    if "Body_paint" not in names or not names.intersection({"Trim_dark_trim", "Under_trim"}):
        raise ValueError("Missing painted body or wheelhouse lining")
    vertices, triangles, owners = geometry(fixed)
    shell = BVHTree.FromPolygons(vertices, triangles, all_triangles=True)
    samples = collisions = 0
    for wheel in wheels:
        tyres = [obj for obj in wheel.children_recursive
                 if obj.type == "MESH" and obj.name == wheel.name + "_tyre"]
        if len(tyres) != 1:
            raise ValueError(f"Expected one tyre under {wheel.name}, found {len(tyres)}")
        points, faces, _ = geometry(tyres)
        hub = wheel.matrix_world.translation
        local = [p - hub for p in points]
        angles = FRONT_ANGLES if wheel.name.startswith("WheelFront") else (0.0,)
        for angle in angles:
            rotation = Matrix.Rotation(angle, 3, "Z")
            for dz in HUB_SHIFTS:
                origin = hub + Vector((0, 0, dz))
                tyre = BVHTree.FromPolygons([origin + rotation @ p for p in local],
                                            faces, all_triangles=True)
                hits = shell.overlap(tyre)
                samples += 1
                if hits:
                    if not collisions:
                        print(f"{asset}: {wheel.name} touches {owners[hits[0][0]]}, "
                              f"steer={angle:.4f} rad, hub={dz:+.4f} m", file=sys.stderr)
                    collisions += 1
    return samples, collisions


def main():
    require_background()
    assets = inputs(sys.argv)
    failures = total = 0
    for asset in assets:
        try:
            samples, collisions = check(asset)
            if samples <= 0:
                raise RuntimeError("No tyre poses checked")
            print(f"{asset}: {collisions} intersecting poses / {samples} checked", flush=True)
            total += samples
            failures += int(collisions > 0)
        except Exception as error:
            print(f"{asset}: {error}", file=sys.stderr)
            failures += 1
    print(f"Cars: {len(assets)}, failed: {failures}, tyre poses: {total}", flush=True)
    if failures or total == 0:
        raise SystemExit(1)


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        if not bpy.app.background:
            raise
        print(f"Clearance check failed: {error}", file=sys.stderr)
        raise SystemExit(1) from error
