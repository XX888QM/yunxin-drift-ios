import argparse
import json
import os
import subprocess
import tempfile
import time

BUNDLE = "com.yunxin.drift"
CIRCUITS = [("coast", 0, 0, 2, 20), ("alpine", 1, 0, 7, 33.4), ("city", 2, 0, 8, 30), ("desert", 3, 0, 10, 34), ("harbor", 4, 1, 6, 28.6), ("pad", 0, 3, 11, 9)]


def run(*args):
    subprocess.run(args, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def capture(device, wait, flags):
    raw = tempfile.mktemp(suffix=".png")
    folder = subprocess.run(["xcrun", "simctl", "get_app_container", device, BUNDLE, "data"], text=True, capture_output=True, check=True).stdout.strip()
    ready = os.path.join(folder, "Documents", "debug-ready")
    if os.path.exists(ready):
        os.remove(ready)
    run("xcrun", "simctl", "launch", "--terminate-running-process", device, BUNDLE, "-unlockAllTracks", "-raceClean", "YES", *flags)
    end = time.time() + 90
    while time.time() < end and not os.path.exists(ready):
        time.sleep(0.2)
    time.sleep(wait)
    run("xcrun", "simctl", "io", device, "screenshot", raw)
    probe = subprocess.run(["sips", "-g", "pixelWidth", "-g", "pixelHeight", raw], text=True, capture_output=True).stdout.split()
    if int(probe[probe.index("pixelWidth:") + 1]) < int(probe[probe.index("pixelHeight:") + 1]):
        run("sips", "-r", "270", raw)
    return raw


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
    if options.scout:
        track, mode, car, skip = options.scout
        os.replace(capture(options.device, options.wait, race_flags(track, mode, car, skip)), options.catalog)
        return
    os.makedirs(options.catalog, exist_ok=True)
    with open(os.path.join(options.catalog, "Contents.json"), "w") as handle:
        json.dump({"info": {"author": "xcode", "version": 1}}, handle, indent=2)
        handle.write("\n")
    if options.only != "circuits":
        for car in range(15):
            raw = capture(options.device, options.wait, ["-raceScreen", "showcase", "-racePreview", str(car)])
            store(raw, options.catalog, f"car-{car}", "iw*0.86:iw*0.86*0.47:iw*0.07:(ih-iw*0.86*0.47)*0.52", 640)
    if options.only != "cars":
        for name, track, mode, car, skip in CIRCUITS:
            raw = capture(options.device, options.wait, race_flags(track, mode, car, skip))
            crop, width = ("iw*0.80:ih*0.95:iw*0.06:0", 1600) if name == "pad" else ("ih*1.42:ih:(iw-ih*1.42)/2:0", 1080)
            store(raw, options.catalog, f"circuit-{name}", crop, width)


main()
