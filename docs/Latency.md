# Latency lab

## Try the same catch twice

From the hangar, press **M**, select **Northbank Works**, then press **Esc**.
Open **Settings → Latency lab → Tower dive**. Leave delay off for this first look.
The replay freezes at 12.240 s. Select **15 ms**, then **55 ms**. Watch how far
the amber quad moves from the current pose. Select **Delayed FPV** and tap **Tab**
to alternate between the two camera views. The timestamp follows the displayed
pose. Try **Dispatch roll** next. Less distance can still mean more rotation.

The lab lists the current map’s replays. In the night build each button jumps
to a specific maneuver, such as the first roll on Vesper loop or the recovery
on Neon chute. The four-map latency build uses the halfway point outside
Northbank. Closing a preview keeps your selected location and launch pad.

On **Estuary Quays**, try **Beacon reach** at the south bank, 50.400 s.
At 35 ms the quad has travelled 54 cm and rotated nearly 11 degrees.
Compare **Quay circuit** in its wider first turn and **Fan sprint** as it
reverses beyond the bridge. **Harbour run** freezes at the pier turn, 76.500 s. Compare the tower and horizon at 35 ms, then try 120 ms.

For the [long crossings](SoundCrossing.md), **North passage** freezes during the left turn at 157.300 s, nearly 10.47° of rotation in 35 ms. **South passage** captures the right turn at 158.400 s, about 7.59° in the same interval. Try 15, 35 and 55 ms to see the angle change.

For a night comparison, select **Violet City** in Maps and press **Esc**.
Open **Settings → Latency lab → Neon chute**. Compare the street markings
at 10.260 s with the same scene 35 ms earlier as the quad pulls out of
the dive. The difference in pitch makes the bridge move across the image.
At 15 ms the amber quad lies over a pink light strip. Follow its dark outline
and the line up to the pin. Select 55 ms to see the same quad more than a
metre farther back. The observer stays fixed for this comparison. See the
[Neon chute review](Delay-Review.md) for the measurements.

Use **L** during any stock line or free flight to freeze the moment you choose.
The pause menu also has **Inspect delay**. Stock examples require the virtual
Betaflight build. Free flight inspection works with either controller.

| In the inspector | What changes |
| --- | --- |
| Left / right or a table row | Compare 0, 15, 25, 35 and 55 ms from one history |
| Minus / equals | Adjust the preview by 1 ms within available history |
| V | Cycle the trail, delayed FPV and current FPV |
| Tab | Extend the trail to 120 ms or switch between the two FPV views |
| Space in a replay | Advance the recording by the selected delay, at least 1 ms |
| Esc or L | Return to the lab, paused replay or pause menu |

The trail uses the current aircraft geometry. Grey silhouettes mark earlier
intervals where there is room. Separation is straight-line distance between
centres of gravity. Rotation is the shortest 3D angle between attitudes.
The inspector shows only samples since reset. It never advances a live flight
or saves the preview delay. Resume an armed flight using the normal rearm
procedure.

## Try it on the sticks

- **Off** is the default. It adds no simulated delay. You can still inspect a
  35 ms example without enabling it for flight.
- **Use parts** reads the aircraft's catalog estimates. This is how older
  hangars with simulated delay enabled continue to work.
- **Custom** sets video and stick delay independently from 0 to 120 ms in
  1 ms steps. Selecting a number switches to Custom. The Settings switch
  remembers the selected mode. Switching Custom off keeps both numbers.
  Changing either number from Off resumes Custom with the other value intact,
  even after using parts. A fresh custom pair starts at zero for both channels.

Try video alone, then sticks alone. Video delay shows the earlier camera
position and orientation, including the camera mount and tilt. Physics,
sound and on-screen telemetry remain current. Stick delay queues roll,
pitch, yaw and throttle before the controller. Arm and disarm bypass the
queue. Interruption clears pending commands. Stock demonstrations always
fly their original stick sequence without either queue adding delay.

The total is the sum of the two simulated delays. The computer, radio,
display, controller response and display frame scheduling contribute their
own timing. Kiln does not measure glass-to-glass latency or buffer rendered
frames.

## Windows low-latency launch

Run a build that includes this option from its Windows game folder, or append
`-- --low-latency` to the executable target in a shortcut.

```powershell
.\Kiln.exe -- --low-latency
```

Free flight uses a 240 FPS cap and the Low preset's shadow distance, with
ambient occlusion, screen-space reflections and 3D multisampling disabled.
The 3D scene renders at up to 85% of the normal linear resolution. The HUD
keeps its usual resolution. A shorter frame gives Kiln more opportunities to
poll the controls and update the camera. The 1 kHz simulation, arming safeguards
and optional simulated delay use the same settings as a normal launch.

The actual frame rate depends on the scene and hardware. Low-latency mode can
increase GPU load or power use and soften 3D detail. It applies only while
flying. Pause, menus and guided flights use your normal display settings.
Launch the executable without the flag to fly with those settings again.

To check both paths with disposable keyboard profiles, run:

```powershell
python -B tools/run.py $work drive-default --exe $exe --user drive-default-pilot --real-audio --clean-path -- --drive
python -B tools/run.py $work drive-fast --exe $exe --user drive-fast-pilot --real-audio --clean-path -- --drive --low-latency
```

Both runs should report `KILN_DRIVE PASS`. The display lines show the active
frame cap and 3D scale at each stage.

## Verify the exported game

Use the firmware build and the `$work` and `$exe` paths from [Building](Building.md).
Run from the checkout. Each run needs a fresh synthetic
profile. The test refuses a reused hangar, skips the radio scan and writes
captures under the scratch directory. Add `--headless` before `--seconds` to
exercise the controls and replay logic without screenshots.

```powershell
$tag = 'delay-' + [guid]::NewGuid().ToString('N')
python -B tools/run.py $work $tag --exe $exe --clean-path --user "$tag-pilot" --size 1280x720 --seconds 120 -- --test-delay
if ($LASTEXITCODE) { throw 'Latency check failed' }
```

Look for `DELAY_MATRIX`, three `DELAY_CUE` measurements and `KILN_DELAY … PASS`.
The reference records every 1 ms tick through the catch. Six video delays
(0, 15, 25, 35, 55 and 120 ms) run under 30, 60, 120, 144 Hz and irregular
**simulated** frame schedules. Each frame must match the reference flight and
the corresponding earlier camera pose. All 121 final history poses are also
checked. The stick check shifts commands independently at 0, 1, 4, 35 and
120 ms while keeping the arm and disarm ticks fixed. The only normalization
is to treat subnormal float32 rate setpoints as zero after firmware reset.

The UI checks cover the stock lines, previous hangars, both video formats,
settings persistence, focus, pause, missing radio state, rearming and reset.
The standalone [history tests](../tests/HistoryTests.cpp) exercise queue
wraparound, clamping, interruption and immediate disarm without a renderer.
