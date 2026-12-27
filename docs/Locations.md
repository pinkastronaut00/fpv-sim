# Flight locations

Close any running copy of Kiln before starting the [current playable](../outputs/Build-Status.md) on Windows. All versions share your pilot profile. For a first flight, try **Red Mesa → Sunset Arch**. Look through the first arch for the railway opening and the second arch beyond it.

In **Free flight**, press **M** or click **Maps**. Click a location across the top or use **Tab** and **Shift+Tab** to cycle. Pick a numbered pin or use the arrow keys, then press **Enter**. You start disarmed. On keyboard, release the flight keys, press **F** when ready and tap **Space** to lift. **R** resets on the same pad.

At a map with guided flights, press **1** to watch the first stock K5 line. **2** plays a second line. Each line starts at the pad shown in its row, regardless of which pin you selected. **Space** pauses, **Tab** toggles half speed, **R** restarts the line and **Enter** takes you to its starting pad with your own quad. **Esc** returns to your previous selection.

The guided flights start with a clear video link. Press **B** during a line to preview simulated signal loss behind obstacles. Press it again to clear the picture. This leaves your free-flight setting alone.

The original five locations each cover a separate 500 m square. Estuary Quays spans a 4 km square. To change locations from flight, press **Esc**, choose **Return to hangar**, then press **M**. The map remembers each location’s last pad during a session. At the next start, Kiln returns to the last location and pad you selected. Existing Northbank selections still work.

## House

Select **Maps → House** for free flight around a two-storey house and yard. Use **Driveway** to approach from outside, **Garage** to fly a ground-floor bay, **Kitchen** to practise the patio opening or **Upper landing** to approach the stairs from the hall. Walls, floors, furniture and closed glazing have collision. Lit openings and steps are shown in the scout view before launch.

The build compiles the editable scenery in `tools/site/house.scene` into `House.site`, which supplies both rendering and flight collision. Run `python -B tests/site/locations_check.py --map House` to check the authored passages and launch pads without the game.

## Estuary Quays

Follow the double stripe from **Foundry quay** across Copper span. Keep turning right past Sail loft, Beacon steps and Sluice house to return to your starting pad. The [central district guide](Estuary.md) lists 38 paths through the workboats, elevated passages and channels. The [outer harbour](Outer-Harbour.md) adds 129 more around Drydock, Sea gate, Grandstand and Headland. [Longshore](Sound.md) continues the same roads to Airfield, Terminus, Gardens and Highland.

| Key | Flight | Time | Watch for |
| --- | --- | ---: | --- |
| **1** | [Quay circuit](EstuaryCircuit.md) | 90 s | The four right turns and the two yellow hoops halfway across Beacon lock |
| **2** | [Fan sprint](EstuarySprint.md) | 27.6 s | The bank beyond the blue ribs and the return through the fans |
| **3** | [Beacon reach](EstuaryReach.md) | 109.2 s | Three banked turns around the central waterfront |
| **4** | [Harbour run](HarbourRun.md) | 171.5 s | Fly north under the propeller, clear the timing tower, then turn back and pass the hoops again |
| **5** | [North passage](SoundCrossing.md) | 169.8 s | Head out under LONGSHORE, follow the hoops across the channel and turn beyond Sunwheel |
| **6** | [South passage](SoundCrossing.md) | 169.4 s | Watch for Orchid Gate, Copper span and the seaplane suspended at LIFT 09 |

Press **Esc** to return from a guide, then **Esc** again to leave the map. **Settings → Latency lab → Beacon reach** jumps to the turn at the south bank.

## Violet City

**1 · Prism pass · Pad 01 · 15.3 seconds.** Aim along the double stripe. Keep low as you fly beneath the rail, then pass through the amber sunburst and the north arch.

**2 · [Neon chute](VioletDive.md) · Pad 02 · 22.2 seconds.** Start on a roof 112 m above the avenue. Roll into the shaft between the spires, pull through the gap under the skybridge and line up the three fins beyond the rail. Tap **Tab** during the pull to see the pitch change more clearly.

| Pad | Line |
| --- | --- |
| Prism Walk | Fly north along the avenue through the glowing folds. |
| Spire roof | Head east, roll into the shaft and recover facing south. |
| Night market | Use the rows of lanterns to judge the low cross aisle toward the train. |
| Orbit deck | Climb through the upright rings or dive through the centre of the observatory. |

See the [city guide](Violet.md) for alternate lines. To compare a delayed and current view of the catch, use the [latency lab](Latency.md) with Violet City selected.

## Tideway Docks

**Crane alley** takes 15.3 seconds. Look for the ship on your right as you line up for the second crane.

**2 · [Vesper loop](DockRun.md) · Pad 03 · 27 seconds.** Fly through the wheelhouse, roll along the deck and loop the middle crane. Watch the mast and the sloping cable on the way back. This one finishes at speed.

| Pad | Line |
| --- | --- |
| Crane rail | Start between the rails. Fly north through the three crane portals. Loop the last one and come back higher. |
| Freight court | Stay low through the container bridges. Turn east through a cross aisle to join the crane line. |
| Vesper stern | Skim the ship deck under the bridge. Add power before the bow to climb out over the channel. |
| South pier | Climb above the striped light tower and drop through the hollow centre. Exit toward open water. |

Water is a solid contact surface. There is no buoyancy or submersion simulation.

## Red Mesa

**Double arch** takes 17.3 seconds. Watch the height of the quad as it passes beneath the railway around the ten-second mark.

**2 · [Window loop](MesaRun.md) · Pad 04 · 21.1 seconds.** Thread the windows, pull over the rim and dive back into the chimney. On half speed watch how early the pull starts before the lower exit appears.

| Pad | Line |
| --- | --- |
| Sunset Arch | Fly north at about 5–6 m through the sandstone arch. Keep the railway opening centred for the second arch. |
| Ore line | Follow the trestle east from below. Turn north through the centre bay for the smaller arch. |
| Lookout deck | Follow the descending rails. Bank right at the first hairpin and left at the next. |
| Eagle Window | Climb above the rim and dive the hollow chimney. Turn west for the exit near the canyon floor. |

## Meridian Plaza

**Art walk** takes 11.9 seconds. Use the centre stripe to align the rings before the first bridge.

**2 · [Crown dive](CrownDive.md) · Pad 02 · 21.2 seconds.** Roll through the gold frame between the towers. Start the catch as the lower bridges come into view. The way out takes you through the rings in the opposite direction.

| Pad | Line |
| --- | --- |
| South parade | Thread the tilted rings and stay low into the passage beneath the bridges. |
| West crown | Launch from 112 m. Drop through the gold frame between the towers and recover south toward the parade. |
| West garage | Fly east beneath the yellow trim, climb outside and come back one level up. |
| High garden | Follow the mint arches north and lift slightly to pass through the twin sun sculptures. |

## Northbank Works

The original [11 launch pads](Northbank.md) and the three stock K5 flights remain here. On this map **1**, **2** and **3** replay Turbine loop, Tower dive and Dispatch roll. During a demonstration **Tab** changes playback speed and **Enter** launches your own quad at the demonstration’s pad.

## Rebuild and check

The [Windows build](Building.md) generates these original sites from `tools/site/tideway.py`, `mesa.py`, `meridian.py` and `violet.py`. The default seed is 198604. The four first passes use the same synthetic northbound stick sequence in [Approach.gd](../game/lines/Approach.gd), with separate durations and cues. Each location has its own collision mesh and skylight bake. The material scans and foliage atlas are shared. The water shader animates reflected light over fixed collision geometry. The diagrams on the map and the pad views render the active site.

From the checkout, run `python -B tests/site/locations_check.py` and repeat with `--seed 42`. These checks repeat each generation and sweep the solid geometry in both directions. They include support below each pad and clear space above it.

To replay the eight guided lines at Tideway, Mesa, Meridian and Violet, point the headless editor at the imported scratch project. The [Longshore checks](Sound.md) cover the six Estuary guides. The tests use volatile controller state and synthetic sticks. This block redirects test data to the work folder and restores your shell’s environment on exit. The final check tries failed switches and validates the launch space on all seven sites.

```powershell
& {
    $ErrorActionPreference = 'Stop'
    $roaming, $local = $env:APPDATA, $env:LOCALAPPDATA
    $tempDir, $tmpDir = $env:TEMP, $env:TMP
    try {
        $env:APPDATA = Join-Path $work 'approaches\roaming'
        $env:LOCALAPPDATA = Join-Path $work 'approaches\local'
        $env:TEMP = $env:TMP = Join-Path $work 'approaches\temp'
        New-Item -ItemType Directory -Force -Path $env:APPDATA,$env:LOCALAPPDATA,$env:TEMP | Out-Null
        foreach ($name in 'approaches','freestyle') {
            $scriptPath = (Resolve-Path -LiteralPath "tests/site/$name.gd").Path
            & "$work\engine\Godot_v4.8-stable_win64_console.exe" --headless --path "$work\sim-bf" --log-file "$work\$name.log" --script $scriptPath
            if ($LASTEXITCODE) { throw "Replay failed for $name" }
        }
        python -B tests/site/violet_dive.py $work
        if ($LASTEXITCODE) { throw 'Neon chute failed' }
        python -B tests/site/switching.py $work
        if ($LASTEXITCODE) { throw 'Location switch failed' }
    } finally {
        $env:APPDATA, $env:LOCALAPPDATA = $roaming, $local
        $env:TEMP, $env:TMP = $tempDir, $tmpDir
    }
}
```

For a staged Windows build, use a new test user and the absolute thread work folder. The second run deliberately reuses that isolated user. To exercise the UI callbacks, controller and meshes without a graphics window, add `--headless` before the separator on both commands. The log then reports `KILN_MAP_REVIEW headless` and skips screenshots. Use a different fresh user for the rendered pass.

```powershell
python -B tools/run.py $work maps --exe $exe --clean-path --user maptest --seconds 540 -- --test-maps
if ($LASTEXITCODE) { throw 'Map rehearsal failed' }
python -B tools/run.py $work restore --exe $exe --clean-path --user maptest -- --test-maps --restore-map
if ($LASTEXITCODE) { throw 'Map restoration failed' }
```

Use `--shots --location=Mesa --views=mesa_sun,mesa_rail` after the runner’s `--` separator to inspect the desert. Other location keys are `Tideway`, `Meridian`, `Violet` and `Northbank`. Use `--location=Violet --views=prism,spire,bridge,arcade,orbit` with `--shots` to check the night lighting. The generated files, screenshots, controller data and logs belong in scratch.

## Measure all eleven flights

Set `$work` to the absolute local work folder outside the checkout and `$exe` to the full path of the tested Windows executable. Close any running copy first. Use a new short prefix for each pass. The runner redirects pilot files and logs into scratch. Wait for each location to finish before starting another graphics test.

```powershell
$prefix = 'b44'
$index = 0
foreach ($site in 'Northbank','Tideway','Mesa','Meridian','Violet') {
    $index += 1
    $tag = "$prefix-$site"
    python -B tools/run.py $work $tag --exe $exe --user "$prefix$index" --clean-path --real-audio --seconds 150 --size 1920x1080 -- --benchmark "--location=$site"
    if ($LASTEXITCODE) { throw "Flight failed on $site" }
    python -B tests/flight/bench_report.py (Join-Path $work $tag) --strict
    if ($LASTEXITCODE) { throw "Review timings for $site" }
}
```

## Local build record

### 2026-12-26 07:08 UTC · Five locations in 0.4.4-night

The Windows package came from `kiln-044-c`. See the [eleven flight timings, restart checks and limitations](Night-Flights.md) or watch the [avenue and tower runs](../outputs/Footage/Violet-City-0.4.4-night.mp4) locally. All four earlier areas retain their starting points.

### 2026-12-26 06:12 UTC · Nine flights in 0.4.3

The local [Windows package](../outputs/Play/0.4.3/Kiln.exe) comes from `kiln-043-d`. The [checksums](../outputs/Play/0.4.3/Checksums.sha256) identify the files. See the [flight timings and first-pass hitch](Nine-Flights.md), [contact audit](Route-Contacts.md) and [pilot view comparisons](PilotReview.md).

### 2026-12-26 05:17 UTC · Four locations in 0.4.2-maps

The Windows package came from `maps-042-c`. It sits alongside 0.4.1 and predates the later resume prompt edits. The [checksums](../outputs/Play/0.4.2-maps/Checksums.sha256) identify the exact files. The SHA-256 of `Kiln.pck` starts with `43071f9b5ba99b3b`.

- The staged build passed 101 location checks and 133 Northbank replay checks at 1920 × 1080 with Vulkan. Three more checks confirmed that the selected location and pad survived a restart at 1440 × 1080. All six guided flights completed without dropped steps.
- The three new approaches also ran at 30, 60, 120 and 144 Hz and with 47 ms frames. The simulated quad reached the same endpoint for each route on all five schedules. No collisions or dropped steps occurred across 16,704 frames.
- The package audit verified all 32 files. The delivered executable passed its virtual Betaflight checks, 297 site probes and 23 pad checks with isolated test data. No physical controller or live pilot profile was used.
- For the next build, repeat the location, restart and replay checks after incorporating the updated prompts. Keep the previous packages available for comparison.

### Source changes for the four locations

| Area | Files |
| --- | --- |
| Geometry and generation | `tools/site/tideway.py`, `tools/site/mesa.py`, `tools/site/meridian.py`, `tools/site/locations.py`, `tools/site/mesh.py`, `tools/build.py` |
| Selection and rendering | `game/Deck.gd`, `game/Map.gd`, `game/Main.gd`, `game/Interface.gdshader`, `game/site/World.gd`, `game/site/Water.gdshader`, `game/project.godot` |
| Demonstrations | `game/FlightDemo.gd`, `game/lines/Approach.gd` |
| Checks | `game/LocationReview.gd`, `tests/site/locations_check.py`, `tests/site/approaches.gd`, `tests/PackageAudit.py`, `tests/TestIsolation.py` |
| Pilot instructions | `docs/Locations.md` and the [pilot card](../outputs/Play/0.4.2-maps/Flight%20card.txt) packaged with this build |
