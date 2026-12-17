"""Add the IND-03 housing family to the editable Industrial collection."""
from pathlib import Path
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_buildings import MB
from build_industrial_reference import COLLECTION, SOURCE
from build_variants import build_object


def sash(mesh, x, y, front):
    mesh.box((x, y, front), (1.05, 1.42, .16), "stone")
    mesh.box((x, y, front + .10), (.84, 1.16, .06), "glass")
    mesh.box((x, y, front + .14), (.82, .075, .055), "oak")
    mesh.box((x, y, front + .14), (.065, 1.13, .055), "oak")


def door(mesh, x, front):
    mesh.box((x, 1.15, front), (1.10, 2.30, .16), "stone")
    mesh.box((x, 1.06, front + .10), (.89, 2.12, .06), "door")
    mesh.box((x, .07, front + .17), (1.11, .14, .35), "stone")


def shell(width, depth, eave, wall):
    mesh = MB()
    mesh.box((0, -.80, 0), (width, 1.60, depth), "stone")
    mesh.box((0, eave / 2, 0), (width, eave, depth), wall)
    return mesh


def terrace():
    mesh = shell(7.6, 6.2, 5.15, "brick")
    mesh.gable_roof(7.6, 6.2, 5.15, 1.65, .14, "slate", "brick")
    for edge in (-1.90, 1.90):
        door(mesh, edge - .77, 3.12)
        sash(mesh, edge + .68, 1.57, 3.12)
        sash(mesh, edge, 3.88, 3.12)
        mesh.box((edge, 6.46, -.65), (.50, 1.9, .44), "brick")
        mesh.box((edge, 7.45, -.65), (.62, .15, .56), "stone")
    return mesh


def shop():
    mesh = shell(5.85, 6.5, 4.65, "brick")
    mesh.gable_roof(5.85, 6.5, 4.65, 1.35, .17, "slate", "brick")
    door(mesh, 1.78, 3.27)
    mesh.box((-.55, 1.43, 3.28), (3.25, 1.86, .20), "oak")
    for x in (-1.58, -.55, .48):
        mesh.box((x, 1.49, 3.40), (.92, 1.42, .06), "glass")
        mesh.box((x, 1.20, 3.44), (.91, .064, .06), "oak")
    mesh.box((0, 2.48, 3.41), (5.25, .46, .24), "oak")
    for x in (-1.68, -.88, -.02, .78):
        mesh.box((x, 2.48, 3.55), (.56, .27, .04), "plaster")
    for x in (-1.64, 1.49):
        sash(mesh, x, 3.68, 3.27)
    return mesh


def villa():
    mesh = shell(8.4, 7.65, 5.65, "plaster")
    mesh.hip_roof(8.4, 7.65, 5.65, 2.1, .39, "slate")
    mesh.box((0, 5.51, 3.92), (8.6, .21, .26), "stone")
    mesh.box((0, 2.65, 3.90), (8.45, .19, .17), "stone")
    door(mesh, 0, 3.98)
    for x in (-2.76, 2.76):
        sash(mesh, x, 1.6, 3.84)
        sash(mesh, x, 4.1, 3.84)
    sash(mesh, 0, 4.1, 3.84)
    for x in (-.78, .78):
        mesh.box((x, 1.28, 4.16), (.21, 2.55, .24), "stone")
    mesh.box((0, 2.58, 4.08), (2.0, .27, .68), "stone")
    for x in (-2.3, 2.3):
        mesh.box((x, 6.74, -.47), (.62, 1.9, .54), "brick")
        mesh.box((x, 7.73, -.47), (.72, .16, .66), "stone")
    return mesh


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
    collection = bpy.data.collections[COLLECTION]
    atlas = collection.objects["industrial-reference-mill-street"].data.materials[0]
    for index, (kind, mesh) in enumerate([
        ("brick-terrace", terrace()), ("street-shop", shop()), ("garden-villa", villa()),
    ]):
        name = "industrial-" + kind
        if existing := bpy.data.objects.get(name):
            bpy.data.objects.remove(existing, do_unlink=True)
        obj = build_object(mesh, name, (17 + index * 13, 0, 0), atlas)
        for owner in list(obj.users_collection):
            owner.objects.unlink(obj)
        collection.objects.link(obj)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    main()
