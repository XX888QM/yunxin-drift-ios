import importlib
import os
import sys
import tempfile
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "cars"))

import bpy

import mesh
from car import Car


def main():
    values = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if len(values) < 2 or not values[1].endswith(".usdz"):
        raise SystemExit("Expected a design name and an output .usdz path after --")
    name, output = values[0], Path(values[1]).absolute()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if name.endswith(".py"):
        sys.path.insert(0, str(Path(name).resolve().parent))
        design = importlib.import_module(Path(name).stem)
    else:
        design = importlib.import_module("designs." + name)
    car = Car(design)
    nodes, wheels = car.build()
    counts = {k: s.triangles() for k, (_, s) in nodes.items()}
    for wheel in wheels.values():
        for part, (_, s) in wheel[1].items():
            counts["wheel " + part] = counts.get("wheel " + part, 0) + s.triangles()
    total = sum(counts.values())
    print("NODES", len(nodes), ", ".join(f"{k} {v}" for k, v in sorted(counts.items(), key=lambda i: -i[1])))
    output.parent.mkdir(parents=True, exist_ok=True)
    if output.is_symlink():
        raise SystemExit("Output must not be a symlink")
    with tempfile.TemporaryDirectory(prefix=".car-", dir=output.parent) as folder:
        staged = Path(folder) / output.name
        mesh.write_usdz(staged, nodes, wheels, car.palette)
        size = staged.stat().st_size
        packed = _package_ok(staged)
        ground = min(hub[2] + v[2] for hub, parts in wheels.values() for _, s in parts.values() for v in s.v)
        every = [v for _, s in nodes.values() for v in s.v]
        length = max(v[1] for v in every) - min(v[1] for v in every)
        low = min(v[2] for v in every)
        hull = [v for v in every if car.mirrors is None or not (abs(v[1] - car.mirrors) < .30 and v[2] > .75)]
        width = 2 * max(max(v[0] for v in hull), max(h[0] + max(v[0] for v in p["tyre"][1].v) for h, p in wheels.values()))
        problems = []
        for bad, text in ((not packed, "package check failed"), (len(nodes) > 14, f"{len(nodes)} nodes, at most 14"), (not 60000 <= total <= 130000, f"{total} triangles, 60000 to 130000"),
                          (abs(ground) > .003, f"tyres at {ground:.4f} m"), (width > 2.05, f"{width:.3f} m wide, at most 2.05"),
                          (not 4.0 <= length <= 4.95, f"{length:.3f} m long, 4.0 to 4.95"), (size > 2_500_000, f"{size} bytes, at most 2500000"),
                          (low < .03, f"bodywork at {low:.3f} m from the ground")):
            if bad:
                problems.append(text)
        print("BUILT", output, size, "bytes", total, "triangles", f"{length:.3f} long {width:.3f} wide {max(v[2] for v in every):.3f} high {low:.3f} clear")
        if problems:
            raise SystemExit("REJECTED " + "; ".join(problems))
        os.replace(staged, output)


def _package_ok(path):
    try:
        with zipfile.ZipFile(path) as archive:
            return archive.testzip() is None and path.with_suffix(".usdc").name in archive.namelist()
    except zipfile.BadZipFile:
        return False


main()
