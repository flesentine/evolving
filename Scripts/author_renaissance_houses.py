"""Author the three REN-03 building forms in the Renaissance collection."""

import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from author_renaissance_reference import workshop
from build_buildings import MB
from build_renaissance_reference import COLLECTION, SOURCE
from build_variants import build_object


def windows(mesh, xs, ys, front):
    for x in xs:
        for y in ys:
            mesh.box((x, y, front), (1.15, 1.38, .16), "stone")
            mesh.box((x, y, front + .09), (.88, 1.12, .05), "glass")
            for side in (-1, 1):
                mesh.box((x + side * .54, y, front + .12), (.19, 1.08, .08), "oak")
            mesh.box((x, y, front + .13), (.07, 1.12, .05), "oak")


def merchant():
    mesh = MB()
    mesh.box((0, -.68, 0), (4.7, 1.36, 6.9), "stone")
    mesh.box((0, 3.05, 0), (4.6, 6.10, 6.8), "brick")
    mesh.gable_roof(4.6, 6.8, 6.10, 2.25, .19, "slate", "brick")
    for y, width in ((3.0, 4.65), (6.03, 4.72)):
        mesh.box((0, y, 3.44), (width, .19, .20), "stone")
    windows(mesh, (-1.16, 1.16), (4.48,), 3.46)
    windows(mesh, (-1.16,), (1.68,), 3.46)
    mesh.box((1.12, 1.20, 3.47), (1.32, 2.4, .17), "stone")
    mesh.box((1.12, 1.08, 3.57), (1.04, 2.16, .08), "oak")
    mesh.box((-1.1, 7.52, -.65), (.66, 2.4, .75), "brick")
    return mesh


def courtyard():
    mesh = MB()
    # The rear range and two forward wings leave an open central court.
    for x, z, width, depth, height in [
        (0, -2.35, 9.6, 5.3, 4.65),
        (-3.56, 1.85, 2.48, 3.1, 3.4),
        (3.56, 1.85, 2.48, 3.1, 3.4),
    ]:
        mesh.box((x, -.68, z), (width, 1.36, depth), "stone")
        mesh.box((x, height / 2, z), (width, height, depth), "plaster")
        mesh.gable_roof(width, depth, height, 1.35, .13, "tile", "plaster", cx=x, cz=z)
    windows(mesh, (-1.38, 1.38), (2.98,), .37)
    windows(mesh, (-3.56, 3.56), (1.83,), 3.44)
    mesh.box((0, 1.13, .39), (1.25, 2.26, .14), "stone")
    mesh.box((0, 1.03, .47), (.93, 2.06, .08), "oak")
    return mesh


def printing_workshop():
    mesh = workshop()
    mesh.box((0, -.99, 0), (5.8, 1.36, 7), "stone")
    return mesh


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
    collection = bpy.data.collections[COLLECTION]
    atlas = collection.objects["renaissance-reference-print-shop"].data.materials[0]
    forms = [("merchant-house", merchant()), ("printing-workshop", printing_workshop()),
             ("courtyard-house", courtyard())]
    for i, (kind, mesh) in enumerate(forms):
        name = "renaissance-" + kind
        if existing := bpy.data.objects.get(name):
            bpy.data.objects.remove(existing, do_unlink=True)
        obj = build_object(mesh, name, (12 + i * 13, 0, 0), atlas)
        for owner in list(obj.users_collection):
            owner.objects.unlink(obj)
        collection.objects.link(obj)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    main()
