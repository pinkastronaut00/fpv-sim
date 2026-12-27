# Kiln FPV

## Flight Pack · community build for Windows

This branch extends Kiln 1.6.0. The release notes below describe the upstream game.

- Press **M** and choose **07 House**. Launch at the driveway, garage, kitchen or upper landing. Fly through the gate and open front door. This free-flight map has no guided recording.
- In **Workbench → List & presets** (press **B** twice from the hangar), select a **1S Whoop**. The Meteor75 Pro II and Racing and Champion variants of the Air75 II and Air65 II use Kiln Acro. Handling is estimated. Open-prop classes retain virtual Betaflight.
- In flight press **C** to start and finish recording. Turn back to see your line. **T** cycles both grids, paired samples, cyan, amber and hidden. The live race builder keeps T for gates. **V** changes marker size. Left/right adjust cyan and down/up adjust amber by 1 ms. Hold Shift for 5 ms. **L** opens the stock inspector. The 180-second recorder leaves input and video delay unchanged.
- Launch with `Kiln.exe -- --low-latency` for a 240 FPS cap, lower graphics settings and 85% 3D resolution during flight. [Details and test procedure](docs/Latency.md#windows-low-latency-launch).

Regenerate scenery when building. Test with a fresh isolated profile using `python -B tools/run.py $work pack --clean-path --user pack-test -- --drive --flight-pack --low-latency`.

## Upstream game

**Kiln FPV · Windows · 1.6.0** Fly a five-inch freestyle quad through a derelict factory, a working dock, a sandstone canyon, a city plaza, a neon skyline or a four-kilometre harbour. Dive a tower, loop a crane or build a heavier quad and try the same line. Godot 4.8 renders the six locations. Virtual Betaflight runs on a native fixed-step flight model. Handling and parts data include estimates.

**[Start contributing](docs/Getting-Started.md)** · [Build on Windows](docs/Building.md) · [Design a fly-through with Python](docs/Scenery.md) · [Pilot controls](tools/Flight%20card.txt)

## Roadmap

**[1.6.0 is the current Windows release](docs/Release-1.6.md).** See the [radio guide](docs/Radio.md) for Tango II calibration and Turtle Mode. The [version roadmap](docs/Roadmap.md) tracks the separate iOS prototype.

| Release | Status | Highlights |
| --- | --- | --- |
| **1.5.0** | Shipped | Multi-class open-prop fleet (3″ Micro, 5″ Freestyle, 5″ Racer, 7″ Cruiser) with matched Betaflight profiles · Race Modes and Fly-to-Build Track Creator · Wind and Turbulence · Multiplayer 2.0 Prep · Wireless Wi-Fi UDP joystick input (ELRS 3.4+ and TBS) |
| **1.5.1** | Included in 1.6 | Solid gates and race cues, safer course exports, wind on Maps, optional charge hold with voltage sag, aircraft presets and radio switch mapping |
| **1.6.0** | Shipped on Windows | Turtle Mode with separate arming · Tango II calibration and Wi-Fi recovery · shared flight controller, input and profile interfaces |
| **2.0** | Planned | Desktop live multiplayer · shared class-based parts catalog · independently scheduled [single-player iOS beta](docs/Roadmap-1.5.md#ios-flight-feasibility) |
| **2.1** | Planned | Shared feature updates, iOS performance and flight parity |
| **2.5** | Planned | 65/75 mm ducted whoops and indoor maps |
| **3.0** | Planned | Road-aware, collision-aware moving chase targets |

The [community flight tracer](https://github.com/cjchaffin/fpv-sim/issues/4) can join the next suitable build after review and testing.

### First flight

Press **G** in the hangar to follow the stock K5 under a crane and around the pipes at Northbank. **Space** pauses the flight. Use **←** and **→** to jump between cues. Hold **Shift** with an arrow to step through a turn in tenths of a second. Press **Enter** to try the launch with your own aircraft, disarmed. Release the flight keys, wait for the arm prompt, press **F** and tap **Space** to lift off. **R** returns you to the pad.

On later visits the guide follows your selected launch point when it has a line. At other pads it plays the first line on that map. **Esc** opens the map without moving your selected start.

Try the [first flight lesson](docs/First-Flight.md) to step through a catch below the spires of Violet City.

### Fly the waterfront

Press **M → Estuary Quays → 1** to follow the double stripe across four bridges and back to Foundry quay. Press **Tab** to slow down at the yellow hoops. **3** from the Estuary map takes you through the hoops in both directions, with a fast turn over the south bank. Try **Enter** to fly the same launch with your own aircraft.

### Try the gap again

Press **J** in free flight, drag the throttle graph back a few seconds and choose **Retry here**. Kiln replays your inputs and pauses before you take over. Choose **Mark spot** to start a fresh attempt from the surface below. **Save clip** keeps up to two minutes on this PC. Choose **Use ghost** on a recording from a named pad, then reset and chase the cyan quad. See the [practice guide](docs/Practice.md) for controls and limits, and the [Windows report](docs/Practice-Release.md) for recovery and flight checks.

### Build a second quad

Press **B** for Workbench. Select **Frame**, press **P**, then choose **Dash X 212**. Inspect the smaller props and electronics, tap **Tab** to compare with your current quad and press **Ctrl+D** to fit the new parts to a copy. **C** compares the two builds. See [Workbench](docs/Workbench.md) for the 68 choices, compatible combinations and saved camera kits.

### Try a second tune

Open **Controller → Presets & CLI**, preview **Cinematic** and choose **Apply to copy**. Compare the copy with the stock quad on a familiar line. The [controller guide](docs/Controller.md) covers setup, rates, gains, receiver, modes, motor limits, OSD, battery and in-flight tuning. **B → M** from the hangar opens [aircraft matching](docs/Aircraft-Matching.md).

To try self-leveling, assign **Angle** to **Mid** and **Horizon** to **High** under **Controller → Modes**, then save. In free flight, press **7** for Acro, **8** for Angle or **9** for Horizon. The switch is virtual. No additional equipment is required.

### Find a line

Choose **Settings → Daylight** for Late sun, High cloud or Blue hour. Try the same roll above the ship at Tideway and watch how the crane shadows move. Violet City keeps its night lighting. See [lighting and visibility](docs/Lighting.md).

Press **M** in the hangar to [choose a location](docs/Locations.md). Use **Tab** to change maps. Pick one of 39 launch pads or watch a stock K5 line with stick positions and timing cues. During playback **Tab** toggles half speed and **B** switches simulated signal breakup on or off. **Enter** puts your own aircraft on the starting pad, disarmed.

| Location | Press 1 | Press 2 | Press 3 | Press 4 |
| --- | --- | --- | --- | --- |
| [Northbank Works](docs/Northbank.md) | Turbine loop | Tower dive | [Dispatch roll](docs/DispatchLine.md) | |
| Tideway Docks | Crane alley | [Vesper loop](docs/DockRun.md) | | |
| Red Mesa | Double arch | [Window loop](docs/MesaRun.md) | | |
| Meridian Plaza | Art walk | [Crown dive](docs/CrownDive.md) | | |
| [Violet City](docs/Violet.md) | Prism pass | [Neon chute](docs/VioletDive.md) | | |
| [Estuary Quays](docs/Sound.md) | [Quay circuit](docs/EstuaryCircuit.md) | [Fan sprint](docs/EstuarySprint.md) | [Beacon reach](docs/EstuaryReach.md) | [Harbour run](docs/HarbourRun.md) |

For a longer flight across the entire harbour, select Estuary Quays. **5** flies north from Airfield to the gardens. **6** follows the western route south through Copper span and back to the seaplanes. Each [crossing](docs/SoundCrossing.md) lasts just under three minutes and starts on a fresh simulated battery.

For a quick [latency comparison](docs/Latency.md), select Violet City, return to the hangar and open **Settings → Latency lab → Neon chute**. Choose **35 ms** and **Delayed FPV**. Tap **Tab** to see how much the view changes during the pull out of the dive. **L** pauses a flight for a comparison at your own moment.

Windows builds with the [low-latency launch option](docs/Latency.md#windows-low-latency-launch) accept `Kiln.exe -- --low-latency` for lighter rendering and a 240 FPS cap during free flight.

**[Pitch an idea](https://github.com/cjchaffin/fpv-sim/issues/new?template=idea.md)** · [Report a bug](https://github.com/cjchaffin/fpv-sim/issues/new?template=bug.md) · [Contribute with or without AI](CONTRIBUTING.md)

Describe a line you want to fly or something that feels off. No code required. On Windows with Python 3 and Tk, run [Open Dashboard.cmd](outputs/Open%20Dashboard.cmd) from a checkout. GitHub activity needs a signed-in GitHub CLI. The Ideas tab saves locally. Use GitHub Issues to share suggestions publicly.

- [Current playable and test ledger](outputs/Build-Status.md) · [Version roadmap](docs/Roadmap.md) · [Desktop and iOS roadmap](docs/Roadmap-1.5.md) · [Fourteen flight timings](docs/Connected-World.md) · [Night flights](docs/Night-Flights.md) · [Flight contact checks](docs/Route-Contacts.md) · [Earlier timings](docs/Nine-Flights.md) · [Northbank timings](docs/Release.md)
- [Pilot experience](docs/Design.md) · [Radio calibration](docs/Radio.md) · [Virtual controller](docs/Virtual-Controller.md) · [Troubleshooting](docs/Known-Issues.md)
- [Parts catalog](docs/Catalog.md) · [Flight model](docs/Flight.md) · [Handling tests](docs/Validation.md) · [Compare a trace](docs/Trace-Comparison.md)
- [Architecture](docs/Architecture.md) · [Decisions](docs/Decisions.md) · [Asset and dependency records](docs/Provenance.md) · [Project instructions](AGENTS.md)
- [Contributing from another agent or computer](CONTRIBUTING.md)

The public Git repository holds the source, selected licensed art, tests, build tools and project docs. Packaged builds, pilot settings and pilot measurements are not stored in the repository.

## Original brief

- [Build plan and acceptance tests](outputs/Build-Plan.md)
- [Five-inch simulator vision and feasibility plan](outputs/Five-Inch.md)

## How we work

Kiln FPV is maintained by @cjchaffin. Contributions, with or without AI assistance, are welcome through issues and pull requests; see [CONTRIBUTING.md](CONTRIBUTING.md). Current builds and observed test results are tracked in the build ledger.

## Scope

Prioritize accurate handling, configuration and the pilot's view. The practice library supports rewind, saved launch points and a local ghost. Guided runs use recorded stick inputs and a fixed simulation clock.
