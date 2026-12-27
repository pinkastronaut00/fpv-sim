"""Repeat the practice acceptance suite against one local Godot import on Win64.

Only pass an import and engine you built or verified. All writes go into a
new test workspace. The original aircraft, imported game and source are untouched.
"""
import argparse
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
ENGINE = "Godot_v4.8-stable_win64_console.exe"


def local(path):
    if not path.is_absolute() or str(path).startswith("\\\\"):
        raise ValueError("Use an absolute local path")
    result = path.resolve(strict=True)
    if str(result).startswith("\\\\") or result.is_relative_to(ROOT):
        raise ValueError("Use local scratch outside the checkout")
    return result


def digest(path):
    with path.open("rb") as stream:
        result = hashlib.sha256()
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            result.update(chunk)
        return result.hexdigest()


def require(test, why):
    if not test:
        raise RuntimeError(why)


class Checks:
    def __init__(self, work, project, engine):
        self.root = Path(tempfile.mkdtemp(dir=work, prefix="practice-")) / "work"
        require(not self.root.is_relative_to(project), "Use separate scratch and import directories")
        self.root.mkdir()
        print("Fixture workspace", self.root, flush=True)
        self.engine = self.root / "engine" / ENGINE
        self.engine.parent.mkdir()
        for exe in (engine, engine.with_name(ENGINE.replace("_console", ""))):
            shutil.copyfile(exe, self.engine.parent / exe.name)
        (self.engine.parent / "_sc_").touch()
        self.game = self.root / "game"
        for node in project.rglob("*"):
            require(not node.is_symlink() and not getattr(node, "is_junction", lambda: False)(),
                    "Use a self-contained Godot import")
        require(not (project / "project.binary").exists(), "Use the expanded project, not an archive")
        # The editor cache includes filenames near the Win32 path limit.
        # Import metadata and runtime resources are sufficient for playback.
        shutil.copytree(project, self.game, ignore=shutil.ignore_patterns("editor", "shader_cache"))
        self.project = self.game / "project.godot"
        self.config = self.project.read_bytes()
        self.test = self.game / "practice/PracticeTest.gd"
        for rel in ["bin/kiln.dll", "bin/bf_flight.dll", "practice/Practice.gd", "Estuary.site"]:
            original = digest(project / rel)
            require(original == digest(self.game / rel), f"Bad copy of {rel}")
            print(rel, original, flush=True)

    def run(self, tag, identity, match, *, user="KilnFPV", key="", script="", args=()):
        capture = self.root / tag
        capture.mkdir()
        env = os.environ.copy()
        for k in list(env):
            if k.startswith("KILN_"):
                del env[k]
        for k in ("APPDATA", "LOCALAPPDATA", "HOME", "USERPROFILE", "TEMP", "TMP",
                  "XDG_DATA_HOME", "XDG_CACHE_HOME", "XDG_CONFIG_HOME"):
            folder = self.root / identity / {"APPDATA": "roaming", "LOCALAPPDATA": "local"}.get(k, k)
            folder.mkdir(parents=True, exist_ok=True)
            env[k] = str(folder)
        if key:
            env[f"KILN_{key}_ROOT"] = str(Path(env["APPDATA"]) / user)
        env["KILN_SHOTS"] = str(capture)
        env["PATH"] = os.pathsep.join([str(Path(env["SYSTEMROOT"]) / "System32"), env["SYSTEMROOT"]])
        command = [self.engine, "--headless", "--audio-driver", "Dummy", "--path", self.game,
                   "--log-file", capture / "engine.log"]
        if script:
            self.project.write_text('config_version=5\n[application]\n'
                                    f'config/name="{user}"\nconfig/use_custom_user_dir=true\n'
                                    f'config/custom_user_dir_name="{user}"\n', encoding="utf-8")
            shutil.copyfile(HERE / script, self.game / script)
            command.extend(["--script", "res://" + script])
        else:
            self.project.write_bytes(self.config)
        result = subprocess.run([*command, "--", *args], cwd=self.game, env=env,
                                capture_output=True, encoding="utf8", errors="replace",
                                timeout=270, creationflags=subprocess.CREATE_NO_WINDOW)
        text = result.stdout + "\n" + result.stderr
        (capture / "output.log").write_text(text, encoding="utf8")
        success = re.search(match, text)
        if result.returncode or not success or re.search(r"ERROR:|^FAIL\b|^WARNING:", text, re.M):
            raise RuntimeError(f"{tag} exited {result.returncode}\n{text[-1600:]}")
        print(success.group(0), flush=True)

    def check(self):
        for key, user, pattern, args in [
            ("Recording", "KilnDVRFixture", r"RECORDER checks=\d+ failed=0", ()),
            ("Spots", "KilnSpotFixture", r"SPOTS stock pads=43 checks=\d+ failed=0", ()),
            ("Ghost", "KilnGhostFixture", r"GHOST checks=\d+ failed=0", ()),
            ("Profile", "KilnProfileGuard", r"PROFILE PASS checks=\d+ cold=\d+ failures=0", ()),
            ("Retry", "KilnRetry", r"RETRY PASS \d+ checks 0 failures", ("--long", "--limits")),
        ]:
            self.run(key, "profile-" + key, pattern, user=user, key=key.upper(),
                     script=key + "Check.gd", args=args)
        trial = ("--test-practice",)
        again = (*trial, "--restore-practice")
        self.run("save", "flight", r"KILN_PRACTICE save \d+ checks PASS", args=trial)
        self.run("reload", "flight", r"KILN_PRACTICE restart \d+ checks PASS", args=again)
        shutil.copyfile(HERE / "TransferCheck.gd", self.test)
        self.run("gate", "input", r"KILN_TRANSFER \d+ checks PASS", key="TRANSFER", args=trial)
        shutil.copyfile(HERE / "OpticsCheck.gd", self.test)
        self.run("optics", "optics90-pilot", r"KILN_OPTICS \d+ checks PASS", key="OPTICS", args=trial)
        shutil.copyfile(HERE / "NavigationCheck.gd", self.test)
        self.run("complete", "nav90-pilot", r"KILN_NAVIGATION fresh checks \d+ PASS", args=trial)
        # Remove the map from the disposable import without deleting the file.
        site = self.game / "Estuary.site"
        require(site.resolve().parent == self.game and not site.is_symlink(), "Unexpected site path")
        site.rename(self.root / "Estuary-held.site")
        self.run("missing", "nav90-pilot", r"KILN_NAVIGATION missing checks \d+ PASS", args=again)
        print("PRACTICE_SUITE PASS", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("work", type=Path)
    parser.add_argument("--project", type=Path)
    parser.add_argument("--godot", type=Path)
    args = parser.parse_args()
    work = local(args.work)
    if os.name != "nt" or work.name != "work" or not work.is_dir():
        parser.error("Use Win64 and a local scratch directory named work")
    project = local(args.project or work / "sim-bf")
    engine = local(args.godot or work / "engine" / ENGINE)
    if engine.name != ENGINE or not (project / "practice/PracticeTest.gd").is_file():
        parser.error("Use a verified Godot 4.8 console binary and the corresponding expanded game")
    Checks(work, project, engine).check()


if __name__ == "__main__":
    main()
