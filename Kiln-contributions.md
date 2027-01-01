# Kiln FPV contributions for review

Pick the changes that fit your branch. The two lighting commits are alternatives. The iOS change belongs on the K5 branch. Only the clearance fix targets the six-map mainline directly.

**Keep the fleet candidate's profile separate from 1.6.0.** In a synthetic downgrade test, opening and saving a newer hangar with 1.6.0 replaced both unknown whoop frames with `yard225` and removed their class IDs. Returning to the candidate did not restore them. Use disposable copies for compatibility checks.

## Choose a change

| Upstream starting point | Commit on this fork | Effect |
| --- | --- | --- |
| `main` at `81095db` or either nine-map candidate | [8312eb2](https://github.com/pinkastronaut00/fpv-sim/commit/8312eb2234b8c308fe6083e37730d8c782c538dd) | Prevent float rounding from blocking a valid raised launch pad. Reject a centre obstruction intruding into the 72 mm start gap. Keep the full upward collision sweep. |
| `agent/orb-20-ios` at `6be950c` · [#28](https://github.com/cjchaffin/fpv-sim/pull/28) | [c898011](https://github.com/pinkastronaut00/fpv-sim/commit/c89801133622e87e301cb056153d66a5746a8eed) | If an armed frame stalls long enough to expire the radio link, pause in the menu. Require FLY and a new arm edge. |
| `agent/orb-20-lobby` at `d1efc2d` · [#30](https://github.com/cjchaffin/fpv-sim/pull/30) or either candidate | [30ca3c1](https://github.com/pinkastronaut00/fpv-sim/commit/30ca3c17db045f04c6924a5bd3cdfd69f0994ddf) | Explain that R leaves a local race. Keep the solo retry hint. |
| Same lobby base | [f858c52](https://github.com/pinkastronaut00/fpv-sim/commit/f858c52d161a86597bb52d56672bcfbc68ab7a0a) | Check both peers against shared GO within one clock interval, even with unequal frame rates. |
| Same lobby base | [fef43b9](https://github.com/pinkastronaut00/fpv-sim/commit/fef43b965bb35598d79d02e9b88a1bba326bf77e) | Release fixture reference cycles after race and lobby checks. |
| `agent/orb-windows-candidate` at `07d8653` | [f8263db](https://github.com/pinkastronaut00/fpv-sim/commit/f8263db4202b9899199b4eddb535552dac3474fc) | Store Overpass, Glasshouse and Hearth lighting losslessly with the Estuary codec. Keep the 512 MiB audit limit. |
| `agent/orb-whoop-fleet` at `78356bf` | [040442e](https://github.com/pinkastronaut00/fpv-sim/commit/040442eae190716e0860cf153c5d73b405209b1b) | Same lighting change adapted to the fleet package tests. Keep the 576 MiB PCK limit. |
| Either nine-map candidate | [f89b21b](https://github.com/pinkastronaut00/fpv-sim/commit/f89b21bd7194fe5a20421c36a9e6f9e843aeb15f) | Supply the shutdown guard used by synthetic keys and check 51 starts across four builds. Pair with the clearance fix for the low obstacle case. |

## Fetch and review

Use an independent clone. Fetch once, then inspect individual changes with `git show <commit>`.

```sh
git fetch --no-tags https://github.com/pinkastronaut00/fpv-sim.git 'refs/heads/contrib/*:refs/remotes/kiln-review/contrib/*'
```

For a complete review, choose one block in a clean checkout. These sequences were replayed from the fork and their resulting Git trees matched the local review trees.

**Fleet with the two hangar whoops**

```sh
git switch -c review/kiln-fleet 78356bf
git cherry-pick 040442e 30ca3c1 f858c52 fef43b9 8312eb2 f89b21b
```

**Desktop with the separate Whoop Room**

```sh
git switch -c review/kiln-desktop 07d8653
git cherry-pick f8263db 30ca3c1 f858c52 fef43b9 8312eb2 f89b21b
```

**K5 radio interruption**

```sh
git switch -c review/kiln-ios 6be950c
git cherry-pick c898011
```

## Verification and remaining work

These were Linux checks using isolated profiles, synthetic controls and loopback. No hardware or release packages were involved.

- **Pad clearance.** The original native test rejected a flat floor at 2 m. Its sphere centre was about 0.29 micrometres too low. Godot 4.8 passed 266 map-switch checks on main and 305 on the fleet, including rejection of the inner obstruction and acceptance of the clear mirrored path. The Acro-only test harness passed 568 checks across 204 start and build combinations. It counted the 17 guides without flying them. Run the unmodified full PadCheck with the matched Windows virtual controller for firmware launches and replays.
- **Local racing.** A 110 ms artificial stall reproduced the original clock failure. The revised lobby and race fixtures passed 29 and 384 checks respectively. A separate 51-check exercise covered disconnect, reset, rejoin, avatar cleanup and preservation of best times and ghosts. Verify a rendered two-process finish on Windows.
- **Lighting.** Godot 4.8 decoded 56,623,104 samples identically across the three new maps and 301,989,888 for Estuary. On the earlier desktop asset-only 4.7.2 comparison, the nine-map archive fell from 568,444,912 to 514,092,080 bytes. The combined fleet Windows-preset PCK from Linux Godot 4.8 measured 515,246,852 bytes. The audit verified 326 resources and all 19 site input hashes. The scratch extension descriptor included a Linux native module. Build and audit the matched Win64 executable, DLLs, archive and export record before release.
- **K5.** The regression failed on the prior scene. With a Linux build of the virtual pilot, the gesture and loopback radio scenes passed, including a 300 ms stall and deliberate rearm. Two 2,000-tick open-loop runs and two runs of each of three 3,000-tick cases through both closed-loop and shared-session probes matched the frozen Windows digests. Run the Apple gates on the picked revision for Simulator and device builds.
- **Fleet.** The recorder and ghost fixtures passed 767 and 430 checks. A separate saved-spot run covered all 51 starts and both whoops at all four Hearth pads. The Longshore firmware subcase still needs the matching desktop controller host.

For focused Python coverage on either desktop integration, run the following from the source root.

```sh
python -B -m unittest discover -s tests -p test_lightpack.py
python -B -m unittest discover -s tests/whoop -p test_package.py
```
