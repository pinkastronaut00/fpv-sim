"""Check deterministic map data and sweep the actual solids. No engine required."""
import argparse
from math import dist, isfinite
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parents[1] / "tools/site")]

from example_bay_check import snapshot, check, index
from locations import LOCATIONS, make_site


def verify(key, seed):
    site = make_site(key, seed)
    assert snapshot(site) == snapshot(make_site(key, seed)), (key, "non-repeatable")
    assert len(site.pads) == len({p[0] for p in site.pads}) == (12 if key == "Estuary" else 4)
    assert len(site.views) >= 3 and len(site.tests) >= 16
    assert {p[-1] for p in site.tests} == {True, False}
    for batch in site.chunks.values():
        for buf in (batch.p, batch.n, batch.uv, batch.colors):
            assert all(map(isfinite, buf)), key
    grid, _, solids, _ = index(site, validate=False)
    probes = list(site.tests)
    for i, pad in enumerate(site.pads):
        assert len(pad) in (9, 10) and pad[0].startswith(key + "/")
        assert all(pad[j] for j in (1, 6, 7, 8))
        x, y, z = pad[2:5]
        width = {"Estuary": 4000, "House": 64}.get(key, 500)
        # A short leader connects the four outer pins to their launch.
        # Pad selection tests check both the centre and the inset target.
        margin = 100 if key == 'Estuary' and i >= 8 else 30 * width / 652
        if key not in ("Estuary", "House"):
            margin = 39
        assert max(abs(x), abs(z)) <= width/2 - margin and (-.2 if key == "House" else 0) < y < 181
        for other in site.pads[:i]:
            # Smallest logical chart is 652 pixels across, with 34 px pins.
            assert dist((x, z), (other[2], other[4])) * 652 / width > 34
        probes.append([pad[0] + " ascent", x, y, z, x, y + 1.45, z, .064, True])
        probes.append([pad[0] + " support", x, y, z, x, y - .18, z, .025, False])
    check(grid, probes)
    print(f"PASS {key} seed {seed}, repeated geometry, {solids} solid, {2*len(probes)} sweeps")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--seed", type=int, default=198604)
    parser.add_argument("--map", choices=LOCATIONS)
    args = parser.parse_args()
    for name in [args.map] if args.map else LOCATIONS:
        verify(name, args.seed)
