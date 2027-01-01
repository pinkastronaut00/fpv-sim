"""Whoop source and exported resource inventory, independent of Win64 templates."""
from pathlib import Path
import struct
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import PackageAudit as audit


class WhoopPackageTest(unittest.TestCase):
    def test_source_requires_each_resource(self):
        game = audit.check_source()
        actual = {name for name in game if name.startswith("whoop/")}
        self.assertEqual(actual, audit.WHOOP_RESOURCES)
        entries = audit.entries
        for missing in actual:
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
        game = {"Main.tscn"} | audit.WHOOP_RESOURCES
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
                if missing.startswith("whoop/") or missing.endswith(".scn"):
                    with self.subTest(missing=missing), patch.dict(pack):
                        del pack[missing]
                        with self.assertRaises(ValueError):
                            audit.check_pack(None, game)
            # Swapping the links preserves the inventory but must still fail.
            a, b = "Main.tscn.remap", "whoop/Room.tscn.remap"
            pack[a], pack[b] = pack[b], pack[a]
            with self.assertRaisesRegex(ValueError, "Unexpected import target"):
                audit.check_pack(None, game)


if __name__ == "__main__":
    unittest.main()
