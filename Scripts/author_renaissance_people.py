"""Author work clothes for the Renaissance character rig."""

import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from author_classical_people import tunic
from build_renaissance_reference import COLLECTION, SOURCE
from build_variants import build_object


def printer():
    mesh = tunic("daub", "plaster")
    # Work apron with a high bib and a separate skirt under the belt.
    mesh.box((0, .175, .136), (.24, .27, .028), "plaster")
    mesh.box((0, -.135, .150), (.33, .29, .025), "plaster")
    for side in (-1, 1):
        mesh.box((side * .091, .338, .147), (.033, .126, .018), "oak")
    mesh.box((0, .036, .159), (.35, .032, .018), "oak")
    return mesh


def dockhand():
    mesh = tunic("planks", "daub")
    # Contrasting fastened front and broad lapels on a short work doublet.
    mesh.box((0, .229, .135), (.039, .318, .025), "oak")
    for side in (-1, 1):
        mesh.box((side * .067, .352, .143), (.056, .134, .026), "daub")
    for height in (.12, .19, .26, .33):
        mesh.box((0, height, .154), (.018, .018, .012), "metal")
    return mesh


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
    collection = bpy.data.collections[COLLECTION]
    atlas = collection.objects["renaissance-reference-print-shop"].data.materials[0]
    for index, (name, mesh) in enumerate((("printer-apron", printer()), ("dockhand-doublet", dockhand()))):
        name = "renaissance-person-" + name
        if existing := bpy.data.objects.get(name):
            bpy.data.objects.remove(existing, do_unlink=True)
        obj = build_object(mesh, name, (61 + index * 2, 0, 0), atlas)
        for owner in list(obj.users_collection):
            owner.objects.unlink(obj)
        collection.objects.link(obj)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    main()
