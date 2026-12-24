"""Append the INF-04 mixed-use buildings. Dimensions in metres, +Z toward street."""
from pathlib import Path
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_buildings import MB
from author_information_houses import balcony, glazing, planter
from build_information_reference import COLLECTION, SOURCE
from build_variants import build_object


def shop(kind):
    m = MB()
    box = m.box
    groups = {"Foundation and pavement": 0}
    accent = {"espresso": "tile", "produce": "turf", "books": "slate"}[kind]
    floors = {"espresso": 2, "produce": 1, "books": 3}[kind]
    height = 3.5 + floors * 3
    box((0, -.8, .95), (8, 1.6, 7.7), "concrete")
    box((0, .02, 3.69), (8, .04, 2.22), "marble")

    groups["Shop and separate stair"] = len(m.v)
    box((0, 1.75, 0), (7.4, 3.5, 5.2), "brick")
    for x in (-2.85, 0):
        box((x, 1.21, 2.63), (1.39, 2.42, .11), "dark")
        box((x, 1.18, 2.69), (1.25, 2.35, .05), "planks" if x else "glass")
        box((x + .48, 1.13, 2.73), (.05, .54, .05), "marble")
    for x, w in [(-1.42, 1.31), (1.47, 1.38), (2.93, 1.38)]:
        box((x, 1.37, 2.62), (w, 1.98, .13), "glass")
        box((x, .37, 2.65), (w, .13, .19), "concrete")
    for side in (-1, 1):
        for z in (-1.26, .99):
            box((side * 3.7, 1.37, z), (.13, 1.98, 1.99), "glass")

    groups["Canvas and sign"] = len(m.v)
    box((.78, 3.09, 2.62), (5.84, .67, .16), accent)
    for i in range(16):
        x = -1.94 + .35 * i
        colour = "marble" if i % 4 == 0 else accent
        first = len(m.v)
        box((x, 2.77, 3.17), (.35, .085, 1.22), colour)
        for j in range(first, len(m.v)):
            px, py, pz = m.v[j]
            m.v[j] = (px, py - .23 * (pz - 2.56), pz)
        box((x, 2.4, 3.74), (.35, .19, .09), colour)
    # Pale pictograms on the fascia, kept clear of the canvas.
    if kind == "espresso":
        box((.75, 3.11, 2.73), (.43, .26, .08), "marble")
        box((1.02, 3.13, 2.73), (.14, .12, .08), "marble")
        box((.76, 2.92, 2.73), (.66, .05, .08), "marble")
    elif kind == "produce":
        for x in (.66, .89):
            box((x, 3.07, 2.73), (.21, .29, .08), "marble")
        box((.9, 3.3, 2.73), (.22, .09, .08), "marble")
    else:
        for x in (.55, 1.01):
            box((x, 3.1, 2.73), (.4, .33, .08), "marble")
        box((.78, 2.93, 2.73), (.1, .1, .08), "marble")

    groups["Outdoor display"] = len(m.v)
    # Hold a 1.0 m strip across the front plus separate lanes to both doors.
    for x in (-1.42, 1.5, 2.93):
        if kind == "espresso":
            box((x, .4, 3.17), (.09, .72, .09), "metal")
            box((x, .78, 3.17), (.54, .08, .54), "planks")
            box((x, .9, 3.17), (.14, .16, .14), "marble")
            for side in (-1, 1):
                box((x + .48 * side, .26, 3.2), (.11, .44, .11), "dark")
                box((x + .48 * side, .51, 3.2), (.31, .08, .36), "tile")
        elif kind == "produce":
            box((x, .36, 3.1), (1.12, .64, .67), "planks")
            for i in range(4):
                for j in range(2):
                    box((x + (i - 1.5) * .25, .77 + .07 * j, 3.29 - j * .32),
                        (.23, .24, .23), "tile" if (x > 2 or x < 0) else "turf")
        else:
            box((x, .69, 2.97), (1.11, 1.3, .35), "planks")
            for row in range(3):
                for i in range(6):
                    mat = ("marble", "tile", "turf", "slate")[(i + row) % 4]
                    box((x + (i - 2.5) * .16, .27 + row * .39, 3.2), (.14, .29, .14), mat)

    groups["Upper flats"] = len(m.v)
    box((0, 3.5 + 1.5 * floors, 0), (7.4, 3 * floors, 5.2),
        "brick" if kind == "books" else "plaster")
    for level in range(floors):
        y = 3.5 + 3 * level
        for x in (-2.36, 0, 2.36):
            glazing(m, x, y + 1.48, 1.88)
            box((x, y + 1.48, -2.6), (1.76, 1.6, .11), "glass")
        for side in (-1, 1):
            for z in (-1.4, 1.06):
                box((side * 3.7, y + 1.5, z), (.11, 1.64, 1.35), "glass")
        if kind == "espresso":
            balcony(m, 0, y, 6.99, 3.62)
            planter(m, 2.35 if level else -2.35, y + .08, 3.25, 1.74)
        elif kind == "produce":
            planter(m, 0, y, 2.91, 6.92)
        else:
            for x in (-1.18, 1.18):
                box((x, y + 1.5, 2.73), (.24, 3, .34), "marble")

    groups["Roof"] = len(m.v)
    box((0, height + .1, 0), (7.88, .2, 5.68), "marble")
    box((0, height + .26, 0), (7.53, .12, 5.36), "slate")
    box((-2.53, height + .81, -1.38), (1.79, 1, 1.93), "metal")
    if kind == "produce":
        for z in (-2, -1, 0, 1, 2):
            planter(m, .92, height + .32, z, 4.93)
    return m, groups


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
    collection = bpy.data.collections[COLLECTION]
    atlas = collection.objects["information-reference-cafe"].data.materials[0]
    for index, kind in enumerate(("espresso", "produce", "books")):
        name = "information-" + kind
        if bpy.data.objects.get(name):
            raise FileExistsError(f"Refusing to replace {name}. Export the edited collection instead.")
        mesh, groups = shop(kind)
        obj = build_object(mesh, name, (13 * (index + 5), 0, 0), atlas)
        for (label, start), stop in zip(groups.items(), list(groups.values())[1:] + [len(mesh.v)]):
            obj.vertex_groups.new(name=label).add(list(range(start, stop)), 1, "REPLACE")
        for owner in list(obj.users_collection):
            owner.objects.unlink(obj)
        collection.objects.link(obj)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    main()
