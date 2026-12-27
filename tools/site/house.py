"""Spawn pads and clearance checks for the two-storey House."""
from house_geometry import build as scenery, point


def build(site, seed):
    # Keep a landing surface around the lot all the way to the map boundary.
    site.box((0, -.29, 0), (74, .14, 74), "house", "777c6b")
    scenery(site)
    site.pads.extend([
        ["driveway", "Driveway", *point(3.04, -4, -.058), 0,
         "OUTSIDE", "Line up with the entry gate.", "Lift over the drive, then enter low."],
        ["garage", "Garage", *point(-1.94, 1.35, -.028), 0,
         "GROUND FLOOR", "Follow the bay toward the back.", "Keep clear of the doors and walls.", -5],
        ["kitchen", "Kitchen", *point(2.8, 5.71, .072), 0,
         "GROUND FLOOR", "Through the opening to the patio.", "Stay centred between the jambs.", -5],
        # The higher start gives the largest catalog prop envelope clearance
        # from the upstairs floor while remaining within the support probe.
        ["landing", "Upper landing", *point(4.85, 8.42, 2.847), 180,
         "UPPER FLOOR", "Follow the hall to the stairwell.", "Descend the staircase in two turns.", -5],
    ])
    site.views.extend([
        ["entry", *point(15.6, -11.9, 9.3), *point(2.5, 2.3, 2.5), 51],
        ["garage", *point(-1.94, -2.85, 1.26), *point(-1.94, 2.9, 1.26), 66],
        ["kitchen", *point(2.8, 5.71, 1.5), *point(2.8, 9.3, 1.5), 66],
        ["landing", *point(4.85, 8.4, 4.04), *point(4.85, 4.76, 4.04), 62],
    ])
    open_spans = [
        ("front door", (3.43, -.70, 1), (3.43, 1.12, 1)),
        ("entry gate", (3.04, -2.99, 1), (3.04, -.35, 1)),
        ("service room", (4.4, 2.25, 1), (1.24, 2.25, 1)),
        ("service hall", (1.24, 2.25, 1), (1.24, -2.55, 1)),
        ("garage bay", (-1.94, -3.01, 1), (-1.94, 3.73, 1)),
        ("patio opening", (2.7, 5.71, 1.5), (2.7, 10.45, 1.5)),
        ("ground-floor hall", (4.41, 3.35, 1.15), (4.41, 8.42, 1.15)),
        ("ground-floor bath", (4.45, 6.74, 1.06), (5.97, 6.74, 1.06)),
        ("lower stair flight", (5.88, 3.77, 1.3), (8.63, 3.77, 2.86)),
        ("stair turn", (8.63, 3.77, 2.86), (8.63, 4.88, 3.02)),
        ("upper stair flight", (8.63, 4.88, 3.02), (6.28, 4.88, 4.1)),
        ("upper landing opening", (6.28, 4.88, 4.1), (2.33, 4.88, 4.1)),
        ("loft door", (5.31, 4.43, 4.04), (5.31, 1.05, 4.04)),
        ("upper hall", (4.85, 4.76, 4.04), (4.85, 8.65, 4.04)),
        ("upper side rooms", (3.25, 8.36, 4.04), (6.69, 8.36, 4.04)),
        ("upper bath", (4.95, 6.78, 4.12), (6.23, 6.78, 4.12)),
    ]
    for name, start, end in open_spans:
        site.test(name, point(*start), point(*end), .15)
    site.test("garage floor", point(-1.94, 1.35, .4), point(-1.94, 1.35, -.2), .10, False)
    site.test("upper floor", point(4.85, 8.42, 3.2), point(4.85, 8.42, 2.4), .10, False)
    site.test("outside slab", point(-8, -7, .4), point(-8, -7, -.4), .10, False)
    site.test("outer wall", point(-.6, 2.2, 1.1), point(.55, 2.2, 1.1), .10, False)
    site.test("closed glazing", point(7.05, -.55, 1.6), point(7.05, .45, 1.6), .085, False)
