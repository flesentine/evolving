"""MOD-05 flats and offices in metres. The entrance faces +Z."""
from pathlib import Path
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_buildings import MB
from build_modern_reference import COLLECTION, SOURCE
from build_variants import build_object


def block(floors, wall, office=False):
    mesh = MB()
    box = mesh.box
    height = floors * 3
    box((0, -.8, .5), (9, 1.6, 7.6), "stone")
    box((0, height / 2, 0), (8.4, height, 6), wall)
    box((0, .02, 3.65), (8.8, .04, 1.3), "concrete")
    box((0, 1.2, 3.05), (2, 2.4, .14), "dark")
    box((0, 2.55, 3.46), (2.5, .15, 1.12), "metal")
    for x in (-.45, .45):
        box((x, 1.4, 3.14), (.8, 1.72, .06), "glass")
    for level in range(floors):
        y = level * 3 + 1.54
        for side in (-1, 1):
            for col in range(-2, 3):
                if not level and not col and side == 1:
                    continue
                x = col * 1.6
                box((x, y, side * 3.05), (1.53 if office else 1.17, 1.65, .14), "glass")
                box((x, y - .88, side * 3.09), (1.56 if office else 1.29, .12, .24), "stone")
            for z in (-1.7, 0, 1.7):
                box((side * 4.21, y, z), (.12, 1.55, 1.42 if office else .85), "glass")
            if floors == 5 and level:
                x = side * 2.4
                box((x, y - 1.47, 3.55), (3, .14, 1.1), "concrete")
                for post in range(-4, 5):
                    box((x + post * .36, y - .9, 4.05), (.05, 1, .05), "metal")
                box((x, y - .4, 4.05), (3, .08, .08), "metal")
        if office:
            box((0, y + 1.27, 0), (8.65, .28, 6.3), "slate")
    if floors == 3:
        mesh.hip_roof(8.4, 6, height, 1.9, .26, "tile")
    else:
        box((0, height + .12, 0), (8.85, .24, 6.55), "slate")
        box((-1, height + .84, -.7), (3, 1.2, 2.5), "concrete")
    return mesh


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
    collection = bpy.data.collections[COLLECTION]
    atlas = collection.objects["modern-reference-high-street"].data.materials[0]
    for index, (kind, mesh) in enumerate([
        ("walkup", block(3, "brick")),
        ("balcony-flats", block(5, "plaster")),
        ("office", block(7, "concrete", office=True)),
    ]):
        name = "modern-" + kind
        if existing := bpy.data.objects.get(name):
            bpy.data.objects.remove(existing, do_unlink=True)
        obj = build_object(mesh, name, (109 + index * 13, 0, 0), atlas)
        for owner in list(obj.users_collection):
            owner.objects.unlink(obj)
        collection.objects.link(obj)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    main()
