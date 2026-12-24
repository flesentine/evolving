"""Append paired skyline meshes to the Information Age collection, once.

All measurements are metres. The street faces local +Z. Near and far forms
share the foundation, setback profile, roof equipment and origin.
"""
from pathlib import Path
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_buildings import MB
from build_information_reference import COLLECTION, SOURCE
from build_variants import build_object

# Each tier has a floor count, width, depth and lateral displacement.
TOWERS = {
    "lantern": ("marble", [(5, 7, 5.6, 0), (2, 5.8, 4.6, 0), (1, 3.8, 3.4, 0)]),
    "terraces": ("plaster", [(3, 7, 5.6, 0), (3, 5.4, 5, -.8), (2, 3.8, 4, -1.6)]),
    "exchange": ("metal", [(2, 7, 5.6, 0), (10, 6.2, 4.4, 0)]),
    "courts": ("brick", [(6, 7, 5.6, 0), (3, 4.6, 4.8, 1.2)]),
    "spire": ("slate", [(7, 7, 5.6, 0), (4, 5, 4.4, 0), (3, 3.4, 3.2, 0)]),
    "twins": ("planks", [(3, 7, 5.6, 0), (7, 2.9, 4.8, -2), (5, 2.9, 4.8, 2)]),
}


def tower(kind, far):
    m = MB()
    box = m.box
    trim, tiers = TOWERS[kind]
    groups = {"Entrance": 0}
    box((0, -.8, .55), (8, 1.6, 7.3), "concrete")
    box((0, .02, 3.5), (8, .04, 1.4), "marble")
    box((0, 1.8, 0), (7.2, 3.6, 5.6), "glass")
    box((0, 2.91, 3.35), (3.7, .2, 1.34), trim)
    box((0, 1.35, 2.84), (2, 2.7, .12), "dark")
    if not far:
        for side in (-1, 1):
            box((side * .48, 1.29, 2.92), (.87, 2.5, .06), "glass")
            box((side * .15, 1.18, 2.95), (.045, .65, .03), "marble")
            box((side * 3.39, 1.8, 2.8), (.37, 3.6, .46), trim)

    y = 3.6
    for i, (floors, width, depth, x) in enumerate(tiers):
        if kind == "twins" and i == 2:
            y = 3.6 + tiers[0][0] * 3
        groups[f"Tier {i + 1}"] = len(m.v)
        h = floors * 3
        box((x, y + h / 2, 0), (width, h, depth), "glass")
        for side in (-1, 1):
            # Keep the stair core solid and return the glazing around both corners.
            box((x + side * (width / 2 - .12), y + h / 2, 0), (.31, h, depth * .36), trim)
            if not far and kind in ("exchange", "spire", "twins"):
                for j in (-1, 0, 1):
                    box((x + j * width / 4, y + h / 2, side * depth / 2),
                        (.12, h, .29), trim)
        if not far:
            for j in range(floors):
                level = y + j * 3
                if j or not i:
                    box((x, level, 0), (width + .18, .29, depth + .23), trim)
                if kind in ("terraces", "courts"):
                    bx = x + (-1 if j % 2 else 1) * width * .15
                    box((bx, level, depth / 2 + .43), (width * .58, .16, 1), "marble")
                    box((bx, level + .34, depth / 2 + .89), (width * .58, .58, .1), "metal")
                    box((bx, level + .83, depth / 2 + .6), (width * .45, .59, .39), "turf")
        y += h
        box((x, y, 0), (width + .46, .28, depth + .46), trim)
        if i == len(tiers) - 1 or (kind == "twins" and i == 1):
            groups[f"Plant {i + 1}"] = len(m.v)
            box((x, y + .85, -.31), (2.24, 1.45, 2.04), "metal")
            if kind in ("spire", "exchange"):
                box((x, y + 3, -.31), (.16, 5, .16), "dark")
            if not far:
                for j in range(4):
                    box((x, y + .42 + .25 * j, .73), (1.87, .105, .12), "dark")
    return m, groups


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
    collection = bpy.data.collections[COLLECTION]
    atlas = collection.objects["information-reference-cafe"].data.materials[0]
    for index, kind in enumerate(TOWERS):
        for far in (False, True):
            name = "information-tower-" + kind + ("-far" if far else "")
            if bpy.data.objects.get(name):
                raise FileExistsError(f"Refusing to replace {name}")
            mesh, groups = tower(kind, far)
            obj = build_object(mesh, name, (index * 14, 18 if far else 36, 0), atlas)
            for (label, start), stop in zip(groups.items(), list(groups.values())[1:] + [len(mesh.v)]):
                obj.vertex_groups.new(name=label).add(list(range(start, stop)), 1, "REPLACE")
            for owner in list(obj.users_collection):
                owner.objects.unlink(obj)
            collection.objects.link(obj)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    main()
