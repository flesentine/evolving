"""Author the print shop and quay props in the Renaissance Blender collection."""

import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from author_medieval_props import rings
from build_buildings import MB
from build_renaissance_reference import COLLECTION, SOURCE
from build_variants import build_object


def type_case():
    mesh = MB()
    for x in (-.26, .26):
        for z in (-.18, .18):
            mesh.box((x, .39, z), (.07, .78, .07), "oak")
    mesh.box((0, .78, 0), (.65, .10, .46), "planks")
    for x in (-.31, .31):
        mesh.box((x, .86, 0), (.035, .075, .46), "oak")
    for z in (-.21, -.07, .07, .21):
        mesh.box((0, .86, z), (.60, .055, .028), "oak")
    for x in (-.20, -.10, 0, .10, .20):
        mesh.box((x, .85, 0), (.018, .04, .41), "oak")
    for row, z in enumerate((-.14, 0, .14)):
        for column, x in enumerate((-.25, -.15, -.05, .05, .15, .25)):
            if (row + column * 2) % 5 == 1:
                continue
            mesh.box((x, .862, z), (.057, .043 + .008 * (column % 3), .058), "metal")
    return mesh


def paper():
    mesh = MB()
    mesh.box((0, .13, 0), (.56, .26, .43), "planks")
    for side in (-1, 1):
        mesh.box((side * .22, .13, .22), (.075, .26, .03), "oak")
    for layer in range(6):
        x = (layer % 3 - 1) * .008
        mesh.box((x, .27 + layer * .020, 0), (.47 - layer * .006, .021, .33), "plaster")
    for x in (-.12, .12):
        mesh.box((x, .383, 0), (.012, .012, .338), "oak")
        mesh.box((x, .328, .164), (.012, .11, .013), "oak")
    return mesh


def cask():
    mesh = MB()
    rings(mesh, [(-.045, .23), (.06, .245), (.075, .253), (.12, .27),
                 (.36, .286), (.56, .27), (.58, .258), (.64, .245), (.68, .23)],
          ["planks", "oak", "metal", "planks", "planks", "metal", "oak", "planks"])
    return mesh


def bale():
    mesh = MB()
    mesh.box((0, .18, 0), (.65, .45, .42), "plaster")
    for x in (-.21, .21):
        mesh.box((x, .410, 0), (.028, .022, .43), "oak")
        for sign in (-1, 1):
            mesh.box((x, .18, sign * .213), (.028, .45, .023), "oak")
    mesh.box((.07, .412, .09), (.13, .023, .085), "oak")
    return mesh


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
    collection = bpy.data.collections[COLLECTION]
    atlas = collection.objects["renaissance-reference-print-shop"].data.materials[0]
    for i, (kind, shape) in enumerate((("type-case", type_case), ("paper", paper), ("cask", cask), ("bale", bale))):
        name = "renaissance-prop-" + kind
        if existing := bpy.data.objects.get(name):
            bpy.data.objects.remove(existing, do_unlink=True)
        obj = build_object(shape(), name, (51 + i * 2, 0, 0), atlas)
        for owner in list(obj.users_collection):
            owner.objects.unlink(obj)
        collection.objects.link(obj)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    main()
