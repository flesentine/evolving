"""Author Medieval work clothes and a broom in the shared Medieval library."""

import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from author_bronze_craft import beam
from author_classical_people import tunic
from author_neolithic_people import profile
from build_buildings import MB
from build_medieval_reference import COLLECTION, SOURCE
from build_variants import build_object


def apron():
    mesh = tunic("daub", "oak")
    mesh.box((0, -.085, .143), (.30, .345, .031), "thatch")
    for side in (-1, 1):
        beam(mesh, (side * .12, .41, .14), (side * .065, .06, .157), .041, "thatch", 4)
    mesh.box((0, .059, .161), (.32, .034, .018), "oak")
    return mesh


def hood():
    mesh = MB()
    # Low shoulder cowl and a rolled cap which leaves the face open.
    profile(mesh, [(.29, .238, .135), (.39, .217, .123), (.465, .106, .081),
                   (.51, .079, .068)], "daub", 12)
    profile(mesh, [(.683, .101, .102), (.711, .102, .102), (.752, .082, .096),
                   (.775, .034, .049), (.775, 0, 0)], "oak", 12, centre=(0, .011))
    return mesh


def broom():
    mesh = MB()
    beam(mesh, (0, .065, 0), (0, 1.16, 0), .037, "oak", 6)
    for i in range(-5, 6):
        x = float(i)
        beam(mesh, (x * .012, .19, 0), (x * .027, .01 + abs(i) * .003, .015),
             .036, "thatch", 5)
    mesh.box((0, .15, 0), (.15, .05, .048), "planks")
    return mesh


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
    exports = bpy.data.collections[COLLECTION]
    atlas = exports.objects["medieval-reference-shop"].data.materials[0]
    parts = [("apron", apron()), ("wool", tunic("planks", "daub")),
             ("cowl", hood()), ("broom", broom())]
    for i, (kind, mesh) in enumerate(parts):
        name = "medieval-person-" + kind
        if existing := bpy.data.objects.get(name):
            bpy.data.objects.remove(existing, do_unlink=True)
        obj = build_object(mesh, name, (96 + i * 2, -5, 0), atlas)
        for owner in list(obj.users_collection):
            owner.objects.unlink(obj)
        exports.objects.link(obj)
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    main()
