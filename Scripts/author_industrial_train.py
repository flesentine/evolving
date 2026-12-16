"""Industrial shunter, loaded wagons and running gear. Metres, +Z forward."""
from math import cos, sin, tau
from pathlib import Path
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_buildings import MB, uv
from build_industrial_reference import COLLECTION, SOURCE
from build_variants import build_object


def drum(mesh, centre, axis, length, radius, finish, sides=20):
    def point(i, end, r):
        p = list(centre)
        p[axis] += end * length / 2
        p[(axis + 1) % 3] += r * cos(tau * i / sides)
        p[(axis + 2) % 3] += r * sin(tau * i / sides)
        return tuple(p)
    a, b, c, d = [uv(finish, u, v) for u, v in [(0, 0), (1, 0), (1, 1), (0, 1)]]
    for i in range(sides):
        mesh.quad(point(i, -1, radius), point(i+1, -1, radius),
                  point(i+1, 1, radius), point(i, 1, radius), a, b, c, d)
        for end in (-1, 1):
            normal = [0, 0, 0]
            normal[axis] = end
            mesh.tri_out(point(i, end, 0), point(i, end, radius),
                         point(i+1, end, radius), normal, a, b, d)


def chassis():
    m = MB()
    m.box((0, .96, 0), (2.28, .24, 5), 'dark')
    for sign in (-1, 1):
        m.box((0, .93, sign*2.45), (2.32, .32, .1), 'tile')
        m.box((sign*.65, .65, 0), (.17, .47, 4.36), 'metal')
    return m


def engine():
    m = chassis()
    drum(m, (0, 1.86, .77), 2, 3.24, .75, 'metal')
    for z in (-.48, .54, 1.56, 2.31):
        drum(m, (0, 1.86, z), 2, .09, .78, 'dark')
    drum(m, (0, 1.86, 2.41), 2, .07, .57, 'dark')
    drum(m, (0, 2.95, 1.83), 1, 1.02, .21, 'dark')
    drum(m, (0, 3.43, 1.83), 1, .17, .32, 'metal')
    drum(m, (0, 2.63, .07), 1, .42, .32, 'oak')
    m.box((0, 1.67, -1.62), (2.14, 1.2, 1.56), 'metal')
    for x in (-.99, .99):
        for z in (-2.31, -.93):
            m.box((x, 2.8, z), (.14, 1.15, .14), 'metal')
        m.box((x, 2.26, -1.62), (.16, .11, 1.65), 'oak')
        m.box((x, 1.26, .62), (.24, .32, 2.84), 'metal')
    m.box((0, 3.37, -1.62), (2.48, .18, 1.87), 'slate')
    return m


def wagon(coal):
    m = chassis()
    for side in (-1, 1):
        m.box((side*1.07, 1.52, 0), (.12, .9, 4.88), 'oak' if coal else 'planks')
        m.box((0, 1.52, side*2.37), (2.12, .9, .14), 'planks')
        for z in (-2.26, -.76, .76, 2.26):
            m.box((side*1.15, 1.52, z), (.07, .98, .12), 'metal')
    if coal:
        m.box((0, 1.57, 0), (2, .96, 4.6), 'dark')
        for i in range(7):
            for j in range(3):
                m.box(((j-1)*.63, 2, (i-3)*.63), (.65, .18+.08*((i+2*j)%4), .65), 'dark')
    else:
        for z in (-1.5, 0, 1.5):
            for x in (-.48, .48):
                m.box((x, 1.81, z), (.92, 1.46, 1.4), 'planks')
                for dz in (-.51, .51):
                    m.box((x, 1.82, z+dz), (.94, 1.48, .08), 'oak')
    return m


def axle():
    m = MB()
    drum(m, (0, 0, 0), 0, 1.8, .11, 'metal')
    for s in (-1, 1):
        drum(m, (s*.9, 0, 0), 0, .2, .42, 'dark', 32)
        drum(m, (s*1.01, 0, 0), 0, .05, .34, 'metal')
        m.box((s*1.05, 0, 0), (.045, .6, .07), 'tile')
        drum(m, (s*1.07, .21, 0), 0, .08, .07, 'stone')
    return m


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
    collection = bpy.data.collections[COLLECTION]
    atlas = collection.objects["industrial-reference-mill-street"].data.materials[0]
    link = MB()
    link.box((0, 0, 0), (.24, .21, 1), 'metal')
    for i, (part, geometry) in enumerate([('shunter', engine()), ('coal', wagon(True)),
                                         ('crates', wagon(False)), ('axle', axle()), ('link', link)]):
        name = 'industrial-' + part
        if existing := bpy.data.objects.get(name):
            bpy.data.objects.remove(existing, do_unlink=True)
        model = build_object(geometry, name, (84 + 5*i, 0, 0), atlas)
        for owner in list(model.users_collection):
            owner.objects.unlink(model)
        collection.objects.link(model)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    main()
