"""Create the editable Harimfell corner once, in metres. Export subsequent edits
with build_information_reference.py. The local +Z frontage faces the terrace.
"""
import math
from pathlib import Path
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_buildings import MB
from build_information_reference import COLLECTION, SOURCE
from build_variants import atlas_material, build_object

NAME = "information-reference-cafe"


def frontage():
    m = MB()
    box = m.box
    groups = {"Shopfront": 0}
    # Floor at the top of the terrain-fitted slab. The canvas, menu, sign and
    # people stay in the renderer so the original street colours remain intact.
    box((-.36, 1.65, -1.55), (7.24, 3.3, 4.9), "dark")
    for x in (-3.24, -1.84, -.44, .96, 2.36):
        box((x, 1.34, .93), (1.29, 2.46, .09), "planks" if x == -3.24 else "glass")
        box((x - .67, 1.31, 1), (.09, 2.62, .16), "planks")
        box((x, 2.12, 1), (1.32, .075, .09), "planks")
    box((-.44, 2.52, 1.02), (1.32, .09, .1), "planks")
    for z in (-3.37, -2.16, -.95, .26):
        box((3.28, 1.3, z), (.07, 2.38, 1.14), "glass")
        box((3.35, 1.27, z - .64), (.16, 2.54, .09), "planks")

    groups["Stair and apartments"] = len(m.v)
    box((-.38, 6.3, -1.6), (7.2, 6, 4.8), "plaster")
    box((-3.27, 6.45, -1.51), (1.5, 6.5, 5.12), "brick")
    for floor, y in enumerate((3.3, 6.3), 1):
        groups[f"Glazing {floor}"] = len(m.v)
        box((-3.27, y + 1.54, 1.08), (.73, 1.48, .12), "dark")
        for x in (-1.78, -.39, 1, 2.39):
            box((x, y + 1.32, .83), (1.34, 2.34, .11), "glass")
            box((x + .23, y + 1.32, .91), (.055, 2.34, .08), "dark")
            box((x, y + 1.5, -4.02), (1.1, 1.4, .08), "glass")
        for z in (-2.89, -.75):
            box((3.25, y + 1.46, z), (.12, 1.91, 1.61), "glass")

        groups[f"Balcony {floor}"] = len(m.v)
        box((.67, y, -1.03), (6.55, .21, 6.12), "marble")
        for rail in (.23, .99):
            box((.67, y + rail, 1.97), (6.51, .055, .055), "dark")
            box((3.9, y + rail, -1.04), (.055, .055, 6.02), "dark")
        for i in range(9):
            box((-2.54 + i * .805, y + .56, 1.97), (.04, .91, .04), "dark")
            if i:
                box((3.9, y + .56, 1.97 - i * .75), (.04, .91, .04), "dark")
        groups[f"Timber screen {floor}"] = len(m.v)
        for i in range(6):
            x = (1.76 if floor == 1 else -2.36) + i * .24
            box((x, y + 1.5, 1.63), (.11, 2.82, .31), "planks")

    groups["Roof and services"] = len(m.v)
    box((0, 9.32, -1), (8.18, .23, 6.35), "marble")
    box((0, 9.47, -1), (7.86, .1, 6.04), "slate")
    box((-2.72, 10.03, -2.83), (2.15, 1.1, 2.08), "brick")
    for i in range(5):
        box((-2.72, 9.82 + .11 * i, -1.78), (1.55, .07, .08), "metal")

    groups["Solar array"] = len(m.v)
    angle = .23
    for x in (-.64, 1.02, 2.68):
        box((x, 9.76, -3.42), (1.25, .51, .12), "metal")
        start = len(m.v)
        box((x, 0, 0), (1.55, .10, 2.52), "glass")
        for z in (-1.23, -.615, 0, .615, 1.23):
            box((x, .05, z), (1.55, .015, .025), "metal")
        for i in range(start, len(m.v)):
            px, y, z = m.v[i]
            m.v[i] = (px, 9.82 + y * math.cos(angle) - z * math.sin(angle),
                      -2.43 + y * math.sin(angle) + z * math.cos(angle))
    return m, groups


def main():
    if SOURCE.exists():
        raise FileExistsError(f"{SOURCE} already exists. Export edits with build_information_reference.py")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mesh, groups = frontage()
    obj = build_object(mesh, NAME, (0, 0, 0), atlas_material())
    stops = list(groups.values())[1:] + [len(mesh.v)]
    for (name, start), stop in zip(groups.items(), stops):
        obj.vertex_groups.new(name=name).add(list(range(start, stop)), 1.0, "REPLACE")

    collection = bpy.data.collections.new(COLLECTION)
    bpy.context.scene.collection.children.link(collection)
    for owner in list(obj.users_collection):
        owner.objects.unlink(obj)
    collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.context.scene.unit_settings.system = "METRIC"
    SOURCE.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    main()
