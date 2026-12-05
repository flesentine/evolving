"""Add a timber threshing barn to the editable Medieval library."""

import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from author_bronze_craft import beam
from build_buildings import MB
from build_medieval_reference import COLLECTION, SOURCE
from build_variants import build_object


def barn():
    mesh = MB()
    mesh.box((0, -.65, 0), (7.6, 1.3, 5.2), "stone")
    mesh.box((0, 1.52, -.20), (7.6, 3.04, 4.8), "planks")
    for side in (-1, 1):
        mesh.box((side * 2.68, 1.52, 2.42), (2.24, 3.04, .36), "planks")
    mesh.box((0, 2.87, 2.42), (3.12, .34, .36), "oak")
    mesh.box((0, 1.28, 2.24), (3.09, 2.55, .13), "dark")
    for x in (-3.70, -1.59, 1.59, 3.70):
        mesh.box((x, 1.52, 2.64), (.20, 3.04, .16), "oak")
    for side in (-1, 1):
        hinge, edge = 1.43 * side, .45 * side
        mesh.box(((hinge + edge) * .5, 1.31, 2.36), (1.03, 2.6, .14), "planks")
        beam(mesh, (hinge, .17, 2.45), (edge, 2.43, 2.45), .12, "oak", 4)
        mesh.box((side * 2.68, 2.34, 2.63), (.57, .20, .11), "dark")
    mesh.gable_roof(7.6, 5.2, 3.04, 2.48, .42, "thatch", "planks")
    return mesh


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
    collection = bpy.data.collections[COLLECTION]
    material = collection.objects["medieval-reference-shop"].data.materials[0]
    name = "medieval-threshing-barn"
    if existing := bpy.data.objects.get(name):
        bpy.data.objects.remove(existing, do_unlink=True)
    obj = build_object(barn(), name, (63, 0, 0), material)
    for owner in list(obj.users_collection):
        owner.objects.unlink(obj)
    collection.objects.link(obj)
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    main()
