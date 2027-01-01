"""Read-only Kiln source and Win64 distribution audit. Run with python -B."""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
import stat
import struct
import sys
import zipfile
import zlib

ROOT = Path(__file__).resolve().parents[1]
MIB = 1 << 20
PAYLOAD = {"Kiln.exe", "Kiln.pck", "kiln.dll", "bf_flight.dll", "Betaflight-App.zip"}
CARD = "Flight card.txt"
SUMS = "Checksums.sha256"
# Reviewed text uses LF here. A release manifest binds the exact bytes on disk.
NOTICES = {
    "Runtime.txt": "0d414e86fec4ced678c5c06d8c89aada6bad66ccadd623ea50b0cfcf1f517c81",
    "App/Dependencies.txt": "4aae2e9c00856ba4f4a0537bc9e4328743fe8f8ab3f80e09d9dba6f771d9ecdc",
    "Companion.txt": "5eacab58707b23a3b0326a0955c283c59223391fcc63207c3d9ac0e6c384a96b",
    "Firmware/GCC-Runtime-Exception.txt": "9d6b43ce4d8de0c878bf16b54d8e7a10d9bd42b75178153e3af6a815bdc90f74",
    "Firmware/GPL-3.0.txt": "3972dc9744f6499f0f9b2dbf76696f2ae7ad8af9b23dde66d6af86c9dfb36986",
    "Firmware/MinGW-ZPL.txt": "76e1f805bb88f580ccb85c63fb41920602183227b91eb147c73af17c5748e2f5",
    "Firmware/MinGW-w64-runtime.txt": "36a4857b6557a97baa82762444ffd6a74c7575015595dc26ff02215c299f81f6",
    "Firmware/MinGW-w64.txt": "f38e6194bd3bfa1b654f118e5acefe0aead437bbe669eee43957ccc65a7127f1",
    "Firmware/NOTICE.txt": "df229879aba8c1f36fb071f860cdb33cf23ced693669227e368b4b2dc1b00674",
    "Firmware/Open-Location-Code.txt": "cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30",
    "Firmware/SimplexNoise.txt": "5ccaf265adc7a25defa64fa705f78385f3b044555b599fb4211f766d15419156",
    "Firmware/WinPthreads.txt": "63263614cdd29f2f93cba85e992f041b31f9fc7b4033692f31269489a8a1b177",
    "Firmware/dyad.txt": "504727cc20e477470296b326f3dd57c3ee2ef9dddb42d334c62e85a78c2c36ca",
    "Firmware/fmt.txt": "07580f2a3b35709ce703d523f447b242f6dfec7582a8c0df102c7fa2849375f8",
    "Firmware/libfpv-HD-OFL.txt": "3b2a0180552eecf04937dc6aedef9e87186ab1f2e0430b8e15700a74db6f8535",
    "Firmware/libfpv-MIT.txt": "761fa0906e133dd0ea2283f00af15dbfe86ddae3e2a79e54e91fdb619f6bb619",
    "Firmware/libwebsockets-components.txt": "08970702da10b8de0d9c34d5953d5abc3a7e609d2f4781d3c885f2959d886872",
    "Firmware/libwebsockets.txt": "6ff2868dd9d9e251de27574342663f4773a8c2f954128899eb6f3c2ba9d9a245",
    "Firmware/zstd.txt": "7055266497633c9025b777c78eb7235af13922117480ed5c674677adc381c9d8",
    "Godot-COPYRIGHT.txt": "6acd88cfabbcdca0e435cb90b2f90145e06bdd84231b63a420a9ee3585f1a07a",
    "Godot-LICENSE.txt": "b0435e3b3e4e55238f05f4b306f30524a1b2e20147810d436eaa554fa6855c80",
    "Poly-Haven.txt": "670a2e50c5f251447632b340d15b68939a26508f3b99c7d96d06f4f14339a385",
    "barlow_OFL.txt": "186d750eb496a4c17a76385f82be6aea2ac1cf2de074a811d63786cf374ea73f",
    "godot-cpp.txt": "26a5b210d90760156ce886267ce9df235787dcc6cebfd7ecd95ef5b6fdcc95bf",
    "ibmplexmono_OFL.txt": "37784b44044a4ffd9256702b7c0982c37e5c8887ba90c6dca0479aea93dc898d",
}

ART = {
    "Afterglow.png": "d65a15b7d9f9b526e6a39b09a28e4a73bf28b08d2fdd8dbcdcb4692161698144",
    "fonts/Barlow-Medium.ttf": "f8906f762cb73dca441da034bc363b2d8e2e68bc10d5c05e58717646c20cc4b4",
    "fonts/Barlow-SemiBold.ttf": "86577cb32f8abe3673db53ca0f4221e6856751a4f6730c867e00f720f8bb1fc5",
    "fonts/BarlowCondensed-Bold.ttf": "e476562ec9c1e16cf16475895b511f08c804f438cc9a9f80a44ea50a0eeb5b65",
    "fonts/BarlowCondensed-ExtraBoldItalic.ttf": "331783dae9ec0c398f4d32c9fd5a56d4c602caa0c1628c2b9cbfe93f48eb68c9",
    "fonts/IBMPlexMono-Medium.ttf": "a9b4c49bb299e05b5f6c481e7fb5e78943d2793249a0c8874ab574a2d1ea6755",
}

OLD_NOTICE = "57ae27b491af56f23277db0e3c58b1c6fbe10bb658ede51dca2b6eba0f928ae6"
OLD_MANIFEST = "2466164a03f90c3f1f6b4db9169634fee6b2aa4868d3cdf7e8a6312b5d471b92"
GODOT = "582330ed96d4981bc408e6db5cf2c46033c5e46c43254f229a6ab1ee1711f9eb"
APP_MEMBERS = "d0970de04c992bdb5077fb9f5feb281d893c73d0fec7d34f80b4c14f7975a60e"
APP_RELEASE = "1a195c4cd198af3a50afb1fbe86d3aac9f713351256543dbdf65b55c486e1c6f"
APP_REBUILD = "f1cb6f039bc3f819d0f8b2c65fc11b2b277acb66c50688540bcbe4aa07d41289"
APP_ID = "9ed9a74d7091c3e2293f3f89437ae9cf1c62e28a"
APP_TAG = "2026.12.2"
FIRMWARE = {
    "libfpv": "b571cf8322ff321ad8a119b5734130293e736202",
    "SimITL": "c881d55080ca852c8f0b5b219182b87c116526ed",
    "betaflight": "7bd98d801061575fa24cdb1fb1e468a0294eceda",
    "fmt": "98699719f85445e0ab4a962c0b1a2a0218289814",
    "libwebsockets": "f69835e09c2c2baeb90264066a015330ec2f72b9",
    "zstd": "f8745da6ff1ad1e7bab384bd1f9d742439278e99",
}


def require(ok, why):
    if not ok:
        raise ValueError(why)


def same(found, expected, label):
    missing = sorted(set(expected) - set(found))
    extra = sorted(set(found) - set(expected))
    require(not missing and not extra,
            f"{label} differs. Missing {missing[:4]!r}, unexpected {extra[:4]!r}")


def sha(data):
    return hashlib.sha256(data).hexdigest()


def digest(path):
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for part in iter(lambda: stream.read(MIB), b""):
            h.update(part)
    return h.hexdigest()


def plain(path, directory=False):
    item = path.lstat()
    require(not getattr(item, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT,
            f"Reparse point at {path.name!r}")
    require(stat.S_ISDIR(item.st_mode) if directory else stat.S_ISREG(item.st_mode),
            f"Expected ordinary {'directory' if directory else 'file'} at {path.name!r}")
    return item


def content(path, limit=MIB):
    require(plain(path).st_size <= limit, f"Oversized text file {path.name!r}")
    return path.read_bytes().replace(b"\r\n", b"\n")


def entries(root, allowed_dirs, *, distribution=False):
    """Visit only known directories. Never follow links or read unlisted files."""
    result = {}

    def visit(folder):
        plain(folder, True)
        for path in folder.iterdir():
            name = path.relative_to(root).as_posix()
            if name in allowed_dirs:
                visit(path)
            else:
                info = plain(path)
                limit = 576 if distribution and name == "Kiln.pck" else 512
                require(0 < info.st_size <= limit * MIB, f"Invalid file size at {name!r}")
                result[name] = path

    visit(root)
    return result


def check_notices(files, expected):
    same(files, expected, "License files")
    for name, checksum in expected.items():
        require(sha(content(files[name])) == checksum, f"Unreviewed notice {name}")


FLEET_RESOURCES = {
    "catalog/Fleet.gd", "catalog/Catalog.gd", "catalog/PartsData.gd", "aircraft/Quad.gd",
}


def check_source():
    files = entries(ROOT / "licenses", {"App"})
    files.update({"Firmware/" + n: p for n, p in entries(ROOT / "firmware/licenses", set()).items()})
    check_notices(files, NOTICES)
    credits = content(files["Poly-Haven.txt"]).decode()
    groups = re.findall(r"^https://polyhaven.com/a/(\w+) +\| +\S", credits, re.M)
    textures = re.findall(r"^  (\w+\.(?:jpg|hdr)) +SHA256 ([0-9a-f]{64})$", credits, re.M)
    require(len(set(groups)) == 17 and len(textures) == len(dict(textures)) == 46,
            "Incomplete Poly Haven credits")
    artwork = ART | {"surface/" + name: checksum for name, checksum in textures}
    game = entries(ROOT / "game", {
        "fonts", "surface", "site", "video", "lines", "catalog", "aircraft", "practice",
        "input", "mp", "race", "world",
    })
    code = {name for name in game if name.endswith((".gd", ".gdshader"))}
    code.update(FLEET_RESOURCES)
    code.update({"Main.tscn", "kiln.gdextension", "project.godot"})
    same(game, code | set(artwork), "Game assets")
    for name, checksum in artwork.items():
        require(digest(game[name]) == checksum, f"Art differs from credits at {name}")
    require({"Main.gd", "BuildInfo.gd", "site/World.gd", "LocalApp.gd",
             "practice/Practice.gd", "practice/Recording.gd", "practice/Retry.gd",
             "practice/Spots.gd", "practice/Ghost.gd", "practice/PracticeTest.gd",
             "catalog/Fleet.gd", "input/UdpJoystick.gd", "world/WindConfig.gd",
             "race/RaceController.gd", "mp/RemoteFleet.gd", "mp/Pack.gd"} <= set(game),
            "Missing game entry point")
    expected = {
        "tools/bootstrap.py": [APP_ID, APP_RELEASE, NOTICES["Firmware/GPL-3.0.txt"],
            "7d69bf214ce5f4bd2a75ce9047f606bdd536e679", "godot/releases/download/4.8-stable/",
            "a7e86c1dcbf8a1846f5f26c3d35a2bdd222459b5fc74c52f13f4422941e38001",
            "b8469c093e25fab3b78c8e3e12474cd962550116ba363eac7bb83adc9c730c78",
            "bd9d1c52f908d874eba92a8c0c0a8dcf2ed9f3b88ab956d0fce1da479c4e7126"],
        "tools/companion.py": [APP_ID, APP_TAG, NOTICES["Firmware/GPL-3.0.txt"],
                              "https://github.com/betaflight/betaflight-app.git"],
        "licenses/Companion.txt": [APP_ID, APP_TAG, "App/Dependencies.txt"],
        "firmware/Build-Firmware.ps1": list(FIRMWARE.values()),
        "firmware/licenses/NOTICE.txt": list(FIRMWARE.values()),
        ".gitignore": ["outputs/Play/", "**/private/", "*.eeprom", "hangar*.json*", "*.pck", "*.zip"],
    }
    for name, tokens in expected.items():
        text = content(ROOT / name).decode("utf-8-sig")
        for token in tokens:
            require(token in text, f"Missing reviewed reference {token} in {name}")
    for name in ("src/Sound.hpp", "tools/site/generate.py", "tools/site/Skylight.cpp"):
        require(plain(ROOT / name).st_size, f"Empty source {name}")
    print(f"Source OK. {len(files)} notices, 17 Poly Haven works / 46 files, 5 fonts, Afterglow and pinned sources.")
    return game


def check_app(path):
    require(path.stat().st_size <= 64 * MIB, "Oversized App archive")
    members = {}
    comment = f"Betaflight App {APP_TAG} | {APP_ID} | https://github.com/betaflight/betaflight-app.git"
    with zipfile.ZipFile(path) as app:
        require(app.comment == comment.encode(), "App release or source differs")
        require(len(app.filelist) == 412 and sum(m.file_size for m in app.filelist) <= 64 * MIB,
                "App has unexpected member count or size")
        seen = set()
        for item in app.infolist():
            name = item.filename
            require(item.orig_filename == name and re.fullmatch(r"[A-Za-z0-9_./-]+", name)
                    and all(p and not p.startswith(".") and not p.endswith(".") for p in name.split("/"))
                    and name.lower() not in seen, f"Unsafe or duplicate App path {name!r}")
            seen.add(name.lower())
            require(0 < item.file_size <= 4 * MIB and item.compress_type == zipfile.ZIP_DEFLATED
                    and stat.S_ISREG(item.external_attr >> 16) and not item.flag_bits & 1,
                    f"Invalid App member {name!r}")
            data = app.read(item)  # checks CRC, no extraction
            if name.endswith((".gltf", ".txt")) or name in {"LICENSE", "_redirects"}:
                data = data.replace(b"\r\n", b"\n")
            if name != "sw.js":
                members[name] = sha(data)
    require(members.get("LICENSE") == NOTICES["Firmware/GPL-3.0.txt"], "App GPL text mismatch")
    # Known rebuild differs in line endings and its withheld service worker.
    records = "".join(f"{k}\t{v}\n" for k, v in sorted(members.items()))
    require("sw.js" in seen and sha(records.encode()) == APP_MEMBERS,
            "App assets, executable modules or model credits differ from the reviewed build")
    require(digest(path) in {APP_RELEASE, APP_REBUILD}, "Unreviewed App ZIP digest, verify the build independently")
    print("Companion OK. 412 members, App license, model credits and known build digest.")


def read_pack(path, inputs=None):
    """Godot 4.8 Win64 separate PCK, v4 with relative offsets and no encryption."""
    total = path.stat().st_size
    metadata = {}
    with path.open("rb") as stream:
        header = struct.unpack("<4s5I2Q", stream.read(40))
        base, index = header[-2:]
        require(header[:-1] == (b"GDPC", 4, 4, 8, 0, 2, 112) and base < index < total,
                "Unexpected PCK version, layout or offsets")
        stream.seek(index)
        count, = struct.unpack("<I", stream.read(4))
        require(0 < count <= 2048, "PCK resource count out of range")
        regions = []
        seen = set()
        for _ in range(count):
            length, = struct.unpack("<I", stream.read(4))
            require(0 < length <= 1024 and length % 4 == 0, "Invalid PCK path size")
            name = stream.read(length).rstrip(b"\0").decode("ascii")
            require(re.fullmatch(r"[A-Za-z0-9_./-]+", name) and name.lower() not in seen
                    and all(p and p not in {".", ".."} for p in name.split("/")),
                    f"Unsafe or duplicate PCK entry {name!r}")
            seen.add(name.lower())
            offset, size, checksum, flags = struct.unpack("<QQ16sI", stream.read(36))
            require(not flags and 0 < size and base + offset + size <= index,
                    f"Invalid PCK record for {name}")
            regions.append((base + offset, size, name, checksum))
        require(stream.tell() == total, "Trailing PCK material")
        cursor = base
        for start, size, name, checksum in sorted(regions):
            require(start == ((cursor + 15) & ~15), f"Unexpected PCK gap or overlap before {name}")
            stream.seek(start)
            h = hashlib.md5(usedforsecurity=False)  # format's internal checksum
            site_hash = hashlib.sha256() if inputs and name.endswith(".site") else None
            remaining = size
            while remaining:
                data = stream.read(min(remaining, MIB))
                require(data, f"Truncated PCK content at {name}")
                if remaining == size:
                    metadata[name] = data[:4096]
                h.update(data)
                if site_hash is not None:
                    site_hash.update(data)
                remaining -= len(data)
            if site_hash is not None:
                require(site_hash.hexdigest() == inputs.get(name), f"Packed site differs from input at {name}")
            require(h.digest() == checksum, f"PCK content mismatch at {name}")
            cursor = start + size
        require(index == ((cursor + 15) & ~15), "Unexpected PCK data before index")
    return metadata


EXTRA_SITES = {name + suffix: magic for name in ("Tideway", "Mesa", "Meridian", "Violet", "Estuary", "Overpass", "Glasshouse", "Hearth")
               for suffix, magic in ((".site", b"KFP3"), ("-light.site", b"KL02"))}
PACKED_LIGHT_SIDES = {"Estuary-light.site": 2048, "Overpass-light.site": 512,
                      "Glasshouse-light.site": 512, "Hearth-light.site": 512}


def check_pack(path, game, inputs=None):
    pack = read_pack(path, inputs)
    require(pack.get("Northbank.site", b"")[:4] == b"KFP3", "Missing or invalid Northbank")
    if game is None:  # the immutable 0.3.0 manifest fixes its complete, earlier game content
        require(len(pack) == 162 and "Afterglow.png.import" not in pack, "Unexpected 0.3.0 resources")
    else:
        expected = {"project.binary", ".godot/extension_list.cfg", ".godot/global_script_class_cache.cfg",
                    ".godot/uid_cache.bin", "Northbank.site", "Northbank-ground.site", "Northbank-light.site"}
        for name, magic in EXTRA_SITES.items():
            if name in PACKED_LIGHT_SIDES:
                # Keep accepting raw bakes and check each packed field's exact layout.
                side = PACKED_LIGHT_SIDES[name]
                magic = (magic, struct.pack("<4sIII", b"KL03", side, 40, side * 4))
            require(pack.get(name, b"").startswith(magic), f"Missing or invalid map data {name}")
        expected.update(EXTRA_SITES)
        for name in set(game) | {"Northbank-canopy.png"}:
            if name.endswith(".gd"):
                expected.update((name + "c", name + ".remap"))
                require(pack.get(name + "c", b"").startswith(b"GDSC"), f"Missing compiled script {name}")
            elif name.endswith((".ttf", ".jpg", ".png", ".hdr", ".tscn")):
                scene = name.endswith(".tscn")
                stub = name + (".remap" if scene else ".import")
                links = re.findall(rb'^path(?:\.\w+)?="res://([^"]+)"', pack.get(stub, b""), re.M)
                require(len(links) == 1, f"Missing or ambiguous resource {stub}")
                target = links[0].decode("ascii")
                if scene:
                    pattern = r"\.godot/exported/\d+/export-[0-9a-f]{32}-" + re.escape(Path(name).stem) + r"\.scn"
                else:
                    suffix = r"\.fontdata" if name.endswith(".ttf") else r"(?:\.\w+)?\.ctex"
                    pattern = r"\.godot/imported/" + re.escape(Path(name).name) + r"-[0-9a-f]{32}" + suffix
                require(re.fullmatch(pattern, target), f"Unexpected import target for {name}")
                expected.update((stub, target))
            elif name != "project.godot":
                expected.add(name)
        same(pack, expected, "PCK resources")
        for name, marker in (("Northbank-ground.site", b"KG01"), ("Northbank-light.site", b"KL02")):
            require(pack[name].startswith(marker), f"Invalid generated data {name}")
    print(f"PCK OK. {len(pack)} indexed resources and matching internal checksums.")


def check_record(path, files, game):
    """Check the optional private build evidence without trusting JSON as paths."""
    def unique(pairs):
        require(len(dict(pairs)) == len(pairs), "Duplicate key in export record")
        return dict(pairs)

    require(game is not None and path.suffix == ".json", "Use an export JSON record for a current build")
    record = json.loads(content(path), object_pairs_hook=unique)
    require(isinstance(record, dict) and record.get("build") == path.stem
            and re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]*", path.stem), "Build record ID mismatch")
    inputs, outputs = record.get("inputs"), record.get("outputs")
    require(isinstance(inputs, dict) and isinstance(outputs, dict), "Incomplete export record")
    generated = {"Northbank.site", "Northbank-light.site", "Northbank-ground.site",
                 "Northbank-canopy.png", "export_presets.cfg", "bin/kiln.dll", "bin/bf_flight.dll"}
    same(inputs, set(game) | generated | set(EXTRA_SITES), "Build inputs")
    same(outputs, set(files) - {CARD, SUMS}, "Build outputs")
    project = path.with_suffix("")
    plain(project, True)
    for name, checksum in inputs.items():
        item = project / name
        if item.parent != project:
            plain(item.parent, True)
        require(0 < plain(item).st_size <= 512 * MIB and digest(item) == checksum,
                f"Changed export input {name}")
        if name in game and name != "BuildInfo.gd":
            require(digest(game[name]) == checksum, f"Source changed since export at {name}")
    for name, checksum in outputs.items():
        require(digest(files[name]) == checksum, f"Changed export output {name}")
    for name in ("kiln.dll", "bf_flight.dll"):
        require(inputs["bin/" + name] == outputs[name], f"Native library mismatch at {name}")
    expected = 'extends RefCounted\nconst COMPANION="' + outputs["Betaflight-App.zip"] + '"\n'
    require(content(project / "BuildInfo.gd").decode() == expected, "Wrong companion digest in export")
    print(f"Export record OK. {len(inputs)} inputs, {len(outputs)} outputs and matching companion pin.")
    return inputs


def check_dll(path, symbol):
    require(path.stat().st_size <= 32 * MIB, f"Oversized library {path.name}")
    data = path.read_bytes()
    offset, = struct.unpack_from("<I", data, 60)
    require(data.startswith(b"MZ") and data[offset:offset + 6] == b"PE\0\0\x64\x86"
            and symbol + b"\0" in data, f"Wrong Win64 library {path.name}")


def check_card(game, path):
    build = re.search(r'^const BUILD="([^"]+)"', content(game["Main.gd"]).decode(), re.M)
    require(build, "Missing current build ID")
    card = content(ROOT / "tools" / CARD).decode().replace("@BUILD@", build[1])
    require(content(path).decode("utf-8-sig") == card, "Stale flight card or build ID")


def check_package(root, staged, record=None):
    files = entries(root, {"Licenses", "Licenses/App", "Licenses/Firmware"}, distribution=True)
    expected = NOTICES.copy()
    legacy = False
    if not staged:
        require(SUMS in files and CARD in files, "Missing checksum list or flight card")
        manifest = content(files[SUMS], 32 * 1024)
        legacy = sha(manifest) == OLD_MANIFEST
        if legacy:
            del expected["Runtime.txt"], expected["Companion.txt"], expected["App/Dependencies.txt"]
            expected["Firmware/NOTICE.txt"] = OLD_NOTICE
        listed = {}
        for row in manifest.decode().splitlines():
            match = re.fullmatch(r"([0-9a-f]{64})  (.+)", row)
            require(match and match[2] not in listed, "Bad or duplicate checksum record")
            listed[match[2]] = match[1]
        same(listed, set(files) - {SUMS}, "Manifest")
    names = PAYLOAD | {"Licenses/" + name for name in expected}
    same(files, names if staged else names | {SUMS, CARD}, "Distribution contents")
    check_notices({n: files["Licenses/" + n] for n in expected}, expected)
    require(digest(files["Kiln.exe"]) == GODOT, "Engine differs from Godot 4.8 Win64 release template")
    check_dll(files["kiln.dll"], b"kiln_init")
    check_dll(files["bf_flight.dll"], b"bf_open")
    game = None if legacy else check_source()
    inputs = check_record(record, files, game) if record else None
    if not staged:
        for name, checksum in listed.items():
            require(digest(files[name]) == checksum, f"Manifest mismatch at {name}")
        if not legacy:
            check_card(game, files[CARD])
    check_app(files["Betaflight-App.zip"])
    check_pack(files["Kiln.pck"], game, inputs)
    label = "0.3.0 archive" if legacy else "Full stage" if staged else "Current package"
    print(f"{label} OK. {len(files)} files including {len(expected)} notices.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--package", type=Path, help="audit a promoted full build and its complete manifest")
    mode.add_argument("--stage", type=Path, help="audit a new full stage before promotion")
    parser.add_argument("--record", type=Path, help="also check out/<build>.json and its original input tree")
    args = parser.parse_args()
    if args.record and not (args.stage or args.package):
        parser.error("--record requires --stage or --package")
    try:
        if args.package or args.stage:
            check_package(args.package or args.stage, args.stage is not None, args.record)
        else:
            check_source()
    except (OSError, ValueError, RuntimeError, struct.error, zipfile.BadZipFile, zlib.error, EOFError) as exc:
        print(f"Audit failed. {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
