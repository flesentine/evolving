"""Add the Industrial mill and iron foundry to the scoped Blender collection."""
from pathlib import Path
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from author_industrial_houses import door, sash, shell
from build_industrial_reference import COLLECTION, SOURCE
from build_variants import build_object


def mill():
    mesh = shell(9.6, 5.6, 3.6, "brick")
    mesh.gable_roof(9.6, 5.6, 3.6, 1.25, .20, "slate", "brick")
    for x in (-3.48, -1.68, 1.68, 3.48):
        sash(mesh, x, 2.14, 2.82)
        mesh.box((x, 1.35, -2.83), (.83, 1.52, .10), "glass")
    door(mesh, 0, 2.82)
    mesh.box((0, 2.63, 3.02), (1.85, .16, .54), "slate")
    mesh.box((0, 3.46, 2.86), (9.67, .13, .20), "stone")
    mesh.box((-3.68, 4.64, -.65), (.65, 1.64, .59), "brick")
    mesh.box((-3.68, 5.50, -.65), (.78, .17, .72), "stone")
    return mesh


def foundry():
    mesh = shell(7.6, 6.2, 4.05, "brick")
    mesh.gable_roof(7.6, 6.2, 4.05, 1.55, .18, "slate", "brick")
    mesh.box((0, 1.44, 3.14), (2.68, 2.88, .19), "stone")
    mesh.box((0, 1.35, 3.27), (2.31, 2.70, .10), "door")
    for x in (-.79, 0, .79):
        mesh.box((x, 1.35, 3.34), (.08, 2.63, .056), "metal")
    mesh.box((0, .085, 3.30), (2.73, .17, .46), "stone")
    for x in (-2.66, 2.66):
        sash(mesh, x, 2.42, 3.12)
    # Wide brick base, narrower stack, and a dark recessed cap.
    mesh.box((2.85, 3.66, -2.27), (1.36, 7.32, 1.23), "brick")
    mesh.box((2.85, 6.53, -2.27), (.96, 3.54, .89), "brick")
    mesh.box((2.85, 8.33, -2.27), (1.15, .21, 1.05), "stone")
    mesh.box((2.85, 8.447, -2.27), (.73, .022, .64), "dark")
    return mesh


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
    collection = bpy.data.collections[COLLECTION]
    atlas = collection.objects["industrial-reference-mill-street"].data.materials[0]
    for name, geometry, position in [
        ("industrial-textile-mill", mill(), (59, 0, 0)),
        ("industrial-iron-foundry", foundry(), (73, 0, 0)),
    ]:
        if existing := bpy.data.objects.get(name):
            bpy.data.objects.remove(existing, do_unlink=True)
        model = build_object(geometry, name, position, atlas)
        for owner in list(model.users_collection):
            owner.objects.unlink(model)
        collection.objects.link(model)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    main()
