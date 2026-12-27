"""Editable residential scenery. Local coordinates are right, back, up in metres.

Each line of house.scene is a primitive, surface (s solid, d detail, g glass),
RGB hex and parameters. Boxes use centre, dimensions and optional yaw in
radians. Balls use centre and radii. Cylinders use centre, radius and height.
Rods use endpoints and radius. Both round sections accept a final side count.
Triangles list their three corners. No texture or external asset dependencies.
"""
from math import cos, sin, pi, tau
from pathlib import Path
from mesh import yaw


def point(x, y, z):
    return x, z, -y


def ellipsoid(site, material, color, solid, x, y, z, rx, ry, rz):
    def sample(i, j):
        a, b = tau*i/10, pi*(j/7 - .5)
        return point(x+rx*cos(a)*cos(b), y+ry*sin(a)*cos(b), z+rz*sin(b))

    for i in range(10):
        for j in range(7):
            a, b = sample(i,j), sample(i+1,j)
            c, d = sample(i+1,j+1), sample(i,j+1)
            if j:
                site.face((a,b,c), material, color, solid)
            if j < 6:
                site.face((a,c,d), material, color, solid)


def build(site):
    for line in Path(__file__).with_name('house.scene').read_text('ascii').splitlines():
        kind, surface, color, *fields = line.split()
        v = list(map(float, fields))
        mat = 'house_glass' if surface == 'g' else 'house'
        solid = surface != 'd'
        p = point(*v[:3])
        if kind == 'box':
            w, depth, h = v[3:6]
            site.box(p, (w,h,depth), mat, color, solid, yaw(v[6] if len(v)>6 else 0))
        elif kind == 'rod':
            site.tube(p, point(*v[3:6]), v[6], mat, color, solid, int(v[7]) if len(v)>7 else 8)
        elif kind == 'cyl':
            x, y, z, r, height = v[:5]
            site.tube(point(x,y,z-height/2), point(x,y,z+height/2), r,
                      mat, color, solid, int(v[5]) if len(v)>5 else 16)
        elif kind == 'ball':
            ellipsoid(site, mat, color, solid, *v)
        elif kind == 'tri':
            site.face((p, point(*v[3:6]), point(*v[6:9])), mat, color, solid)
        else:
            raise ValueError(kind)
