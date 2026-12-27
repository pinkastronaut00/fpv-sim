# Build Kiln 0.9 on Windows x64

The full build includes the virtual Betaflight controller, the offline App and all six locations. The checks below use synthetic flights and disposable profiles. Leave radios and physical flight controllers disconnected.

## Prerequisites

Start a regular PowerShell session with these tools already available.

- 64-bit Python 3.10 or later with pip and assertions enabled, plus Git for Windows.
- Visual Studio 2022 with x64 C++ build tools and a Windows SDK. The host selects the latest matching MSVC through `vswhere.exe`. The controller script looks for `lib.exe` under `C:\Program Files*\Microsoft Visual Studio\2022`.
- 7-Zip at `%ProgramFiles%\7-Zip\7z.exe` and permission to run the local PowerShell build script.
- The [pinned App package](https://github.com/betaflight/betaflight-app/blob/9ed9a74d7091c3e2293f3f89437ae9cf1c62e28a/package.json) requests Node.js `^24.21.0` and npm `>=11.19.0`. The separate firmware verification also uses Node.

Use a short local path outside synced folders. Set `KILN_SCRATCH` to your assigned absolute scratch root if you have one. The commands use a new folder there or under local application data. No administrator access or global package changes are needed.

## Build and check

The example uses the [0.9 development branch](https://github.com/cjchaffin/fpv-sim/tree/agent/practice-090). For an existing 0.9 checkout, start in its root and replace the clone and its exit check with `$src = (Get-Location).Path`.

```powershell
$root = $env:KILN_SCRATCH
if (!$root) { $root = Join-Path $env:LOCALAPPDATA 'KilnScratch' }
$trial = Join-Path $root ('k-' + [guid]::NewGuid().ToString('N').Substring(0,8))
New-Item -ItemType Directory -Path $trial -ErrorAction Stop | Out-Null
$src = Join-Path $trial 'source'
$work = Join-Path $trial 'work'
git clone --branch agent/practice-090 --single-branch -c core.autocrlf=false https://github.com/cjchaffin/fpv-sim.git $src
if ($LASTEXITCODE) { throw 'Clone failed' }
if (!(Test-Path -LiteralPath "$src\game\practice\PracticeTest.gd")) { throw 'Choose a revision that includes practice' }
```

Keep `$work` empty or absent until bootstrap. Its final directory name must be `work` and it must be outside the source tree. The first download includes a 1.35 GB Godot template archive. [Bootstrap](../tools/bootstrap.py) verifies the pinned inputs, prepares portable tools, builds the controller and runs the upstream App build. SCons and npm dependencies stay in scratch.

```powershell
python -B "$src\tools\bootstrap.py" $work
if ($LASTEXITCODE) { throw 'Dependency setup failed' }
python -B "$src\tools\build.py" $work --firmware --export practice01
if ($LASTEXITCODE) { throw 'Host build or export failed' }
$exe = Join-Path $work 'stage\practice01\Kiln.exe'
python -B "$src\tools\run.py" $work smoke --exe $exe --headless --clean-path --user smokeuser -- --checks --require-bf
if ($LASTEXITCODE) { throw 'Controller smoke test failed' }
```

Look for `Virtual controller` and `KILN_CHECK PASS` in `$work\smoke\session.log`. The smoke test exercises launch, roll and reset in independent Acro and virtual Betaflight. It also checks the controller OSD. `--require-bf` makes a missing controller fail the check.

[Export](../tools/build.py) builds the native host, generates every location, bakes lighting and imports a fresh project headlessly. Keep `stage\practice01` together, including the executable, PCK, both DLLs, App ZIP and licenses. Use a new export ID for each attempt and update `$exe` accordingly. The [virtual controller](../firmware/README.md) must match the digest embedded in `kiln.dll`. Rebuild the host after a controller change. An export with `--no-compile` requires a matching native build receipt. Export again after changing the App ZIP so its digest reaches the game.

## Verify practice and the maps

Run both practice commands in order. The second process uses the first one's test profile to reopen the recording and saved launch. Use a fresh `--user` name for each new pair and a new output tag for every process. A successful scripted test needs its own completion message and a clean exit. A map load alone cannot pass a requested flight test. [The runner](../tools/run.py) redirects profile storage under `$work`, restricts PATH with `--clean-path` and writes separate logs under each tag.

```powershell
python -B "$src\tools\run.py" $work save --exe $exe --headless --clean-path --seconds 270 --user practiceuser -- --test-practice
if ($LASTEXITCODE) { throw 'Practice save failed' }
python -B "$src\tools\run.py" $work restart --exe $exe --headless --clean-path --seconds 270 --user practiceuser -- --test-practice --restore-practice
if ($LASTEXITCODE) { throw 'Practice restart failed' }
foreach ($key in 'Northbank','Tideway','Mesa','Meridian','Violet','Estuary','House') {
    python -B "$src\tools\run.py" $work "site-$key" --exe $exe --headless --clean-path --user "map-$key" -- "--location=$key"
    if ($LASTEXITCODE) { throw "Site check failed for $key" }
}
```

Both `KILN_PRACTICE save` and `KILN_PRACTICE restart` should end in `PASS`. Each map should report its name and `0 failed` for route probes and launch pads. These checks leave rendered appearance and input hardware untested.

For additional recorder, ghost, retry, profile and navigation tests, run `python -B "$src\tests\practice\check.py" $work`. The [suite](../tests/practice/check.py) copies the expanded `sim-bf` project and portable Godot into another scratch directory. Expect `PRACTICE_SUITE PASS`. This requires the development import created by the full build.

## Dependencies and integrity

| Dependency | Pinned input |
| --- | --- |
| Godot 4.8 stable Win64 editor ZIP | SHA-256 `a7e86c1dcbf8a1846f5f26c3d35a2bdd222459b5fc74c52f13f4422941e38001` |
| Godot 4.8 stable export templates TPZ | SHA-256 `b8469c093e25fab3b78c8e3e12474cd962550116ba363eac7bb83adc9c730c78` |
| godot-cpp 10.0.1-stable | `7d69bf214ce5f4bd2a75ce9047f606bdd536e679` |
| SCons 4.10.1 wheel | SHA-256 `bd9d1c52f908d874eba92a8c0c0a8dcf2ed9f3b88ab956d0fce1da479c4e7126` |
| libfpv | `b571cf8322ff321ad8a119b5734130293e736202` |
| Betaflight App 2026.12.2 | `9ed9a74d7091c3e2293f3f89437ae9cf1c62e28a` |

Keep `$work\bootstrap.json` for dependency versions and digests, `native-bf.json` for the host inputs and `out\practice01.json` for export inputs and staged files. Local outputs can differ between toolchains. Compare full SHA-256 values with a trusted record.

## Reuse a trusted cache

Set `$cache` to a previous build's absolute `work` path. Use a **different, empty** `$work`. Substitute one of these commands for the normal bootstrap step. Stop if it fails. To resume an interrupted download, use `--cache $cache` alone so the helper can fetch missing inputs.

```powershell
python -B "$src\tools\bootstrap.py" $work --cache $cache --offline
if ($LASTEXITCODE) { throw 'Offline source setup failed' }
```

This rebuilds the controller and App. The cache needs the editor and templates archives under `engine`, the SCons wheel or matching pip cache, `cpp`, the three firmware tool archives, `firmware\libfpv` with its five `third_party` checkouts, `bf-app\upstream` and `bf-app\npm-cache\_cacache`. Preserve Git objects for every pinned revision.

For a host-only rebuild, set the three digest variables below from a trusted manifest for a compatible 0.9 build. Keep `firmware\b\bf_flight.dll`, `firmware\b\bf_flight.lib` and `bf-app\Betaflight-App.zip` in the cache along with the engine, bindings and wheel inputs.

```powershell
python -B "$src\tools\bootstrap.py" $work --cache $cache --offline --firmware cached --controller-hashes $dllHash $libHash --app cached --app-hash $appHash
if ($LASTEXITCODE) { throw 'Cached binary setup failed' }
```

To omit the App, use `--app skip` during bootstrap. For independent Acro only, use `--firmware skip --app skip` there, omit `--firmware` from the export and omit `--require-bf` from the smoke check. Skip the practice and firmware checks for that build.

## Reproducing 0.4.0

The [0.4.0 source](https://github.com/cjchaffin/fpv-sim/tree/1f2a5603c2cb62a180fc226214f2a45e3602c7cb) passed cached and online rebuilds on one Windows PC. The rebuilt App ZIP had SHA-256 `f1cb6f039bc3f819d0f8b2c65fc11b2b277acb66c50688540bcbe4aa07d41289`. The native binaries could vary. This [runtime audit](RuntimeCheck.md) record applies to those historical builds only.

## Reproducing 0.4.1

An offline rebuild of the [Northbank review commit](https://github.com/cjchaffin/fpv-sim/tree/aaa809be8d06e3c48a897865c89bdca7ee6073d8) passed packaged controller and site checks. Its four generated Northbank files matched byte for byte.

## Rebuild a recorded revision

Use a separate trusted source tree and a new `work` path. For older revisions without a setup helper, a newer `bootstrap.py` accepts `--source $src` for the archived source. Use that revision's own build and test commands. The [0.3.0 exercise](https://github.com/cjchaffin/fpv-sim/tree/268057c1e3cbb0be80945670cf707372d5858259) reproduced ten flight readings from a verified cache. Those earlier revisions predate the 0.9 controller and practice checks.
