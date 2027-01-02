"""Append the four INF-03 residential meshes once. Local metres, +Z toward street."""
from pathlib import Path
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_buildings import MB
from build_information_reference import COLLECTION, SOURCE
from build_variants import build_object


def glazing(m, x, y, width, z=2.6):
    m.box((x, y, z), (width, 1.76, .14), "marble")
    m.box((x, y, z + .08), (width - .14, 1.62, .08), "glass")
    m.box((x + width * .16, y, z + .13), (.055, 1.62, .04), "metal")
    m.box((x, y - .9, z + .05), (width + .08, .09, .32), "concrete")


def planter(m, x, y, z, w):
    m.box((x, y + .22, z), (w, .44, .44), "planks")
    m.box((x, y + .58, z), (w * .95, .31, .41), "turf")


def balcony(m, x, y, width, z):
    m.box((x, y, z - .52), (width, .16, 1.22), "marble")
    for dy in (.2, 1.06):
        m.box((x, y + dy, z), (width, .06, .06), "dark")
        for side in (-1, 1):
            m.box((x + side * (width / 2 - .03), y + dy, z - .52), (.06, .06, 1.04), "dark")
    for i in range(7):
        m.box((x + (i / 6 - .5) * (width - .06), y + .55, z), (.045, 1, .045), "dark")


def house(kind):
    m = MB()
    box = m.box
    groups = {"Foundation and paths": 0}
    half = 3.25 if kind == "solar" else 3.8
    doors = [-.83, .83] if kind == "pair" else [0]
    box((0, -.8, .55), (2 * half + .6, 1.6, 6.9), "concrete")
    for x in doors:
        box((x, .025, 3.27), (1.28, .05, 1.46), "concrete")
    for side in (-1, 1):
        edge = abs(doors[0]) + .66
        w = half - edge
        box((side * (edge + w / 2), .018, 3.27), (w, .036, 1.43), "turf")
        planter(m, side * (half - .68), .03, 3.62, 1.21)

    groups["Doors and canopy"] = len(m.v)
    for x in doors:
        box((x, 1.14, 2.63), (1.19, 2.28, .19), "planks")
        box((x, 1.49, 2.74), (.75, 1.19, .05), "glass")
        box((x - .44, 1.11, 2.78), (.05, .48, .08), "marble")
        box((x, 2.37, 3.01), (1.5, .14, .99), "metal")
    groups["Facade"] = len(m.v)
    floors = {"solar": 1, "pair": 2, "garden": 2, "flats": 4}[kind]
    height = floors * 3
    wall = {"solar": "planks", "pair": "brick", "garden": "plaster", "flats": "brick"}[kind]
    box((0, height / 2, 0), (half * 2, height, 5.2), wall)
    for side in (-1, 1):
        for level in range(floors):
            y = 1.48 + 3 * level
            glazing(m, side * (half - 1.38), y, 2.04)
            box((side * 1.68, y, -2.6), (1.86, 1.49, .14), "glass")
            for z in (-1.46, .92):
                box((side * half, y, z), (.13, 1.68, 1.37), "glass")
                box((side * (half + .06), y - .88, z), (.24, .10, 1.5), "marble")

    groups["Roof and upper levels"] = len(m.v)
    if kind == "pair":
        # Turn the two ridges toward the street. The valleys meet at x = 0.
        for sign in (-1, 1):
            first = len(m.v)
            m.gable_roof(5.2, 3.4, height, 1.76, .2, "slate", "plaster")
            for i in range(first, len(m.v)):
                x, y, z = m.v[i]
                m.v[i] = (sign * 1.9 + z, y, -x)
            glazing(m, sign * .83, 4.48, 1.05)
            box((sign * 1.9, 6.62, 2.81), (.64, .46, .06), "planks")
    else:
        box((0, height + .10, 0), (2 * half + .48, .2, 5.68), "marble")
        box((0, height + .23, 0), (2 * half, .06, 5.2), "slate")
        if kind == "solar":
            for x in (-1.88, -.63, .63, 1.88):
                box((x, 3.32, -.38), (1.22, .12, 3.18), "glass")
                for z in (-1.94, -.90, .14, 1.18):
                    box((x, 3.39, z), (1.22, .025, .038), "metal")
            for x in (-3.01, 3.01):
                box((x, 1.5, 3.35), (.14, 3, .14), "planks")
            box((0, 3, 3.26), (6.38, .17, 1.24), "planks")
        elif kind == "garden":
            box((-1.32, 7.53, -.7), (4.4, 2.56, 3.66), "planks")
            box((-1.32, 8.88, -.7), (4.78, .18, 4.04), "marble")
            glazing(m, -1.32, 7.58, 3.42, 1.13)
            balcony(m, -1.32, 6.34, 4.4, 2.18)
            for z in (-1.9, -.65, .6, 1.85):
                planter(m, 2.36, 6.26, z, 2.18)
            glazing(m, 0, 4.48, 1.63)
        else:
            box((0, 7.4, 2.64), (1.53, 9.65, .16), "planks")
            box((0, 12.87, -1.16), (2.38, 1.26, 2.42), "metal")
            for level in (1, 2, 3):
                for side in (-1, 1):
                    x = side * 2.28
                    balcony(m, x, level * 3, 2.81, 3.61)
                    planter(m, x + (level % 2 - .5) * 1.42, level * 3 + .08, 3.32, 1.01)
    return m, groups


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
    collection = bpy.data.collections[COLLECTION]
    atlas = collection.objects["information-reference-cafe"].data.materials[0]
    for index, kind in enumerate(("solar", "pair", "garden", "flats")):
        name = "information-" + kind
        if bpy.data.objects.get(name):
            raise FileExistsError(f"Refusing to replace {name}. Export the edited collection instead.")
        mesh, groups = house(kind)
        obj = build_object(mesh, name, (13 * (index + 1), 0, 0), atlas)
        for (label, start), stop in zip(groups.items(), list(groups.values())[1:] + [len(mesh.v)]):
            obj.vertex_groups.new(name=label).add(list(range(start, stop)), 1, "REPLACE")
        for owner in list(obj.users_collection):
            owner.objects.unlink(obj)
        collection.objects.link(obj)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    main()
