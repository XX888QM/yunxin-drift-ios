import argparse
import json
import os
import subprocess
import tempfile
import time
from pathlib import Path

BUNDLE = "com.yunxin.drift"
PROFILE = "884399E1-03C1-4BA3-A891-1D71217FBF30"
CIRCUITS = [("coast", 0, 0, 2, 20), ("alpine", 1, 0, 7, 33.4), ("city", 2, 0, 8, 30), ("desert", 3, 0, 10, 34), ("harbor", 4, 1, 6, 28.6), ("pad", 0, 3, 11, 9)]


def run(*args):
    subprocess.run(args, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def capture(device, wait, flags, raw):
    folder = subprocess.run(["xcrun", "simctl", "get_app_container", device, BUNDLE, "data"], text=True, capture_output=True, check=True).stdout.strip()
    ready = os.path.join(folder, "Documents", "debug-ready")
    if os.path.lexists(ready):
        os.remove(ready)
    run("xcrun", "simctl", "launch", "--terminate-running-process", device, BUNDLE, "-raceUITestProfile", PROFILE, "-raceUITestFresh", "YES", "-unlockAllTracks", "-raceClean", "YES", *flags)
    end = time.monotonic() + 90
    while time.monotonic() < end and not os.path.exists(ready):
        time.sleep(0.2)
    if not os.path.exists(ready):
        raise RuntimeError("debug-ready timed out")
    time.sleep(wait)
    run("xcrun", "simctl", "io", device, "screenshot", raw)
    probe = subprocess.run(["sips", "-g", "pixelWidth", "-g", "pixelHeight", raw], text=True, capture_output=True).stdout.split()
    if int(probe[probe.index("pixelWidth:") + 1]) < int(probe[probe.index("pixelHeight:") + 1]):
        run("sips", "-r", "270", raw)


def store(raw, catalog, name, crop, width):
    folder = os.path.join(catalog, name + ".imageset")
    os.makedirs(folder, exist_ok=True)
    run("ffmpeg", "-y", "-loglevel", "error", "-i", raw, "-vf", f"crop={crop},scale={width}:-2:flags=lanczos", "-q:v", "3", os.path.join(folder, name + ".jpg"))
    contents = {"images": [{"filename": name + ".jpg", "idiom": "universal"}], "info": {"author": "xcode", "version": 1}}
    with open(os.path.join(folder, "Contents.json"), "w") as handle:
        json.dump(contents, handle, indent=2)
        handle.write("\n")
    os.remove(raw)


def race_flags(track, mode, car, skip):
    return ["-raceScreen", "race", "-raceTrack", str(track), "-raceMode", str(mode), "-raceVehicle", str(car), "-raceSkip", str(skip),
            "-racePilot", "drift" if str(mode) == "3" else "race"]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("device")
    parser.add_argument("catalog")
    parser.add_argument("--only", choices=["cars", "circuits"])
    parser.add_argument("--scout", nargs=4, metavar=("TRACK", "MODE", "CAR", "SECONDS"))
    parser.add_argument("--wait", type=float, default=0.4)
    options = parser.parse_args()
    target = Path(options.catalog).absolute()
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=target.parent) as folder:
        raw = os.path.join(folder, "frame.png")
        if options.scout:
            capture(options.device, options.wait, race_flags(*options.scout), raw)
            os.replace(raw, target)
            return
        staged = Path(folder) / "cards"
        if options.only != "circuits":
            for car in range(15):
                capture(options.device, options.wait, ["-raceScreen", "showcase", "-racePreview", str(car)], raw)
                store(raw, staged, f"car-{car}", "iw*0.86:iw*0.86*0.47:iw*0.07:(ih-iw*0.86*0.47)*0.52", 640)
        if options.only != "cars":
            for name, track, mode, car, skip in CIRCUITS:
                capture(options.device, options.wait, race_flags(track, mode, car, skip), raw)
                crop, width = ("iw*0.80:ih*0.95:iw*0.06:0", 1600) if name == "pad" else ("ih*1.42:ih:(iw-ih*1.42)/2:0", 1080)
                store(raw, staged, f"circuit-{name}", crop, width)
        if not (target / "Contents.json").exists():
            (staged / "Contents.json").write_text(json.dumps({"info": {"author": "xcode", "version": 1}}, indent=2) + "\n")
        for source in staged.rglob("*"):
            if source.is_file():
                dest = target / source.relative_to(staged)
                dest.parent.mkdir(parents=True, exist_ok=True)
                os.replace(source, dest)


if __name__ == "__main__":
    main()
