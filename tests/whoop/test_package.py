"""Whoop source and exported resource inventory, independent of Win64 templates."""
from pathlib import Path
import re
import struct
import sys
from types import SimpleNamespace
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import PackageAudit as audit

sys.path.insert(0, str(audit.ROOT / "tools"))
import release


class WhoopPackageTest(unittest.TestCase):
    def test_packaged_walkthrough(self):
        main = audit.ROOT / "game/Main.gd"
        build = re.search(r'^const BUILD="([^"]+)"', main.read_text(encoding="utf8"), re.M)[1]
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / release.CARD
            path.write_bytes(release.flight_card(build))
            audit.check_card({"Main.gd": main}, path)
            card = path.read_text(encoding="utf-8-sig")
            for text in ("1–6", "B for Workbench, then B for Aircraft",
                         "5 for 65 mm Whoop or 6 for 75 mm Whoop", "Esc, then M",
                         "Shift+Tab goes straight to Hearth House", "↑ or ↓",
                         "Enter for Free Flight", "Micro-based handling",
                         "Overpass, Glasshouse and Hearth House have no stock guides"):
                self.assertIn(text, card)
            for old in ("@BUILD@", "Use 1–4", "Whoop Room", "on any map to follow a guide"):
                self.assertNotIn(old, card)
            path.write_bytes(release.flight_card("stale"))
            with self.assertRaisesRegex(ValueError, "Stale flight card"):
                audit.check_card({"Main.gd": main}, path)

    def test_distribution_size_gate(self):
        # Exercise check_package through inventory comparison without large files.
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            item = root / "Kiln.pck"
            item.touch()
            original = audit.plain

            def sized(path, directory=False):
                info = original(path, directory)
                return info if directory else SimpleNamespace(st_size=size)

            with patch.object(audit, "plain", sized):
                for size in (569_616_708, 576 * audit.MIB):
                    with self.assertRaisesRegex(ValueError, "Distribution contents differs"):
                        audit.check_package(root, True, None)
                    with self.assertRaisesRegex(ValueError, "Invalid file size"):
                        audit.entries(root, set())
                for size in (0, 576 * audit.MIB + 1):
                    with self.assertRaisesRegex(ValueError, "Invalid file size"):
                        audit.check_package(root, True, None)
                size = 512 * audit.MIB + 1
                item.rename(root / "Kiln.exe")
                with self.assertRaisesRegex(ValueError, "Invalid file size"):
                    audit.check_package(root, True, None)
                size -= 1
                self.assertIn("Kiln.exe", audit.entries(root, set(), distribution=True))
                size += 1
                (root / "Licenses").mkdir()
                (root / "Kiln.exe").rename(root / "Licenses/Kiln.pck")
                with self.assertRaisesRegex(ValueError, "Invalid file size"):
                    audit.check_package(root, True)

    def test_source_requires_each_resource(self):
        game = audit.check_source()
        actual = {name for name in game if name.startswith("whoop/")}
        self.assertFalse(actual)
        entries = audit.entries
        for missing in audit.FLEET_RESOURCES:
            def omit(root, dirs):
                files = entries(root, dirs)
                if root == audit.ROOT / "game":
                    del files[missing]
                return files

            with self.subTest(missing=missing), patch.object(audit, "entries", omit):
                with self.assertRaisesRegex(ValueError, "Game assets differs"):
                    audit.check_source()

    def test_pack_inventory(self):
        # Isolate the resource checks from the platform-specific container reader.
        game = {"Main.tscn"} | audit.FLEET_RESOURCES
        pack = dict.fromkeys(("project.binary", ".godot/extension_list.cfg",
                              ".godot/global_script_class_cache.cfg", ".godot/uid_cache.bin"), b"data")
        pack.update(audit.EXTRA_SITES)
        pack.update({"Northbank.site": b"KFP3", "Northbank-ground.site": b"KG01",
                     "Northbank-light.site": b"KL02"})
        canopy = ".godot/imported/Northbank-canopy.png-" + "a" * 32 + ".ctex"
        pack["Northbank-canopy.png.import"] = f'path="res://{canopy}"'.encode()
        pack[canopy] = b"texture"
        for name in game:
            if name.endswith(".gd"):
                target = name + "c"
                pack[target] = b"GDSC"
            else:
                target = ".godot/exported/123/export-" + "b" * 32 + f"-{Path(name).stem}.scn"
                pack[target] = b"scene"
            pack[name + ".remap"] = f'path="res://{target}"'.encode()

        with patch.object(audit, "read_pack", return_value=pack):
            audit.check_pack(None, game)
            for name, side in (("Estuary", 2048), ("Overpass", 512), ("Glasshouse", 512), ("Hearth", 512)):
                light = name + "-light.site"
                packed = struct.pack("<4sIII", b"KL03", side, 40, side * 4)
                wrong_size = struct.pack("<4sIII", b"KL03", side, 40, side)
                with self.subTest(packed=light), patch.dict(pack, {light: packed}):
                    audit.check_pack(None, game)
                with self.subTest(wrong_dimensions=light), patch.dict(pack, {light: wrong_size}):
                    with self.assertRaisesRegex(ValueError, "Missing or invalid map data"):
                        audit.check_pack(None, game)
            with patch.dict(pack, {"Tideway-light.site": struct.pack("<4sIII", b"KL03", 512, 40, 2048)}):
                with self.assertRaisesRegex(ValueError, "Missing or invalid map data"):
                    audit.check_pack(None, game)
            for missing in list(pack):
                if missing.endswith((".scn", ".remap", ".gdc")):
                    with self.subTest(missing=missing), patch.dict(pack):
                        del pack[missing]
                        with self.assertRaises(ValueError):
                            audit.check_pack(None, game)
            pack["Main.tscn.remap"] = pack["Main.tscn.remap"].replace(b"-Main.scn", b"-Room.scn")
            with self.assertRaisesRegex(ValueError, "Unexpected import target"):
                audit.check_pack(None, game)


if __name__ == "__main__":
    unittest.main()
