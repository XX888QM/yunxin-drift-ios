import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from uuid import UUID

from tools import bake_cards


class AssetSafetyTests(unittest.TestCase):
    def test_timeout_preserves_cards_and_never_takes_a_screenshot(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            target = root / "Cards"
            card = target / "circuit-coast.imageset" / "circuit-coast.jpg"
            card.parent.mkdir(parents=True)
            card.write_bytes(b"original")
            manifest = target / "Contents.json"
            manifest.write_bytes(b"original manifest")
            ready = root / "Documents" / "debug-ready"
            ready.parent.mkdir()
            ready.touch()
            with patch.object(sys, "argv", ["bake_cards.py", "device", str(target), "--only", "circuits"]), \
                    patch.object(bake_cards.subprocess, "run", return_value=subprocess.CompletedProcess([], 0, stdout=folder)), \
                    patch.object(bake_cards, "run") as run, patch.object(bake_cards.time, "monotonic", side_effect=[0, 91]):
                with self.assertRaisesRegex(RuntimeError, "debug-ready"):
                    bake_cards.main()
            run.assert_called_once()
            args = run.call_args.args
            self.assertIn("launch", args)
            self.assertEqual(UUID(args[args.index("-raceUITestProfile") + 1]), UUID(bake_cards.PROFILE))
            self.assertFalse(ready.exists())
            self.assertEqual(card.read_bytes(), b"original")
            self.assertEqual(manifest.read_bytes(), b"original manifest")
            self.assertEqual(set(root.iterdir()), {target, ready.parent})

    def test_second_timeout_does_not_publish_first_card(self):
        def capture(device, wait, flags, raw):
            if flags[3] == "1":
                raise RuntimeError("debug-ready timed out")
            Path(raw).write_bytes(b"new")

        with tempfile.TemporaryDirectory() as folder:
            target = Path(folder) / "Cards"
            card = target / "circuit-coast.imageset" / "circuit-coast.jpg"
            card.parent.mkdir(parents=True)
            card.write_bytes(b"original")
            with patch.object(sys, "argv", ["bake_cards.py", "device", str(target), "--only", "circuits"]), \
                    patch.object(bake_cards, "capture", side_effect=capture), \
                    patch.object(bake_cards, "run", side_effect=lambda *args: Path(args[-1]).write_bytes(b"new")):
                with self.assertRaisesRegex(RuntimeError, "debug-ready"):
                    bake_cards.main()
            self.assertEqual(card.read_bytes(), b"original")
            self.assertFalse((target / "Contents.json").exists())
            self.assertEqual(list(Path(folder).iterdir()), [target])

    @unittest.skipUnless(shutil.which("blender"), "Blender required")
    def test_rejected_vehicle_keeps_existing_package(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            output = root / "sedan.usdz"
            output.write_bytes(b"original")
            design = root / "invalid_sedan.py"
            design.write_text("from designs.sedan import *\nimport mesh\nmesh.Shell.triangles = lambda self: 0\n")
            script = Path(__file__).with_name("prepare_smooth_car.py").resolve()
            result = subprocess.run(["blender", "-b", "--factory-startup", "--python-exit-code", "1",
                                     "--python", str(script), "--", str(design), str(output)],
                                    cwd=root, capture_output=True, text=True, timeout=120)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("REJECTED", result.stdout + result.stderr)
            self.assertEqual(output.read_bytes(), b"original")
            self.assertFalse(list(root.glob(".car-*")))
