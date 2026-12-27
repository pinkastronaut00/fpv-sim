"""Bake the additional free-flight locations, independently of Northbank."""
import argparse
from importlib import import_module
from pathlib import Path
from works import Works

LOCATIONS = {"Tideway": "tideway", "Mesa": "mesa", "Meridian": "meridian", "Violet": "violet",
             "Estuary": "longshore", "House": "house"}


def make_site(key, seed):
    site = Works()
    import_module(LOCATIONS[key]).build(site, seed)
    # The hangar already remembers a pad ID. Qualify the new IDs so a
    # pre-existing Northbank selection needs no migration or extra save field.
    for pad in site.pads:
        pad[0] = key + "/" + pad[0]
    return site


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--seed", type=int, default=198604)
    args = parser.parse_args()
    for name in LOCATIONS:
        make_site(name, args.seed).save(args.folder / (name + ".site"), args.seed)
