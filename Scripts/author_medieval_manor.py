"""Author a walled hall and open court for the Medieval library."""

import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_buildings import MB
from build_medieval_reference import COLLECTION, SOURCE
from build_variants import build_object


def manor():
    mesh = MB()

    def masonry(x, z, width, depth, height):
        # The skirt is buried into the fitted footprint in the renderer.
        mesh.box((x, (height - 1.55) / 2, z), (width, height + 1.55, depth), "stone")
        mesh.box((x, height, z), (width + .15, .22, depth + .15), "plaster")

    def crenels(x, z, width, depth, height, across):
        for i in range(across):
            offset = ((i + .5) / across - .5)
            if width > depth:
                mesh.box((x + width * offset, height + .32, z), (.58, .60, depth), "stone")
            else:
                mesh.box((x, height + .32, z + depth * offset), (width, .60, .58), "stone")

    # The front range leaves a 4 m clear gap between the two gate towers.
    for sign in (-1, 1):
        masonry(sign * 9.0, 0, .74, 21.15, 2.25)
        crenels(sign * 9.0, 0, .74, 21.15, 2.25, 16)
        masonry(sign * 6.55, 10.35, 5.0, .76, 2.40)
        crenels(sign * 6.55, 10.35, 5.0, .76, 2.40, 4)
        masonry(sign * 3.10, 10.20, 2.20, 3.0, 4.15)
        for edge in (-1, 1):
            crenels(sign * 3.10, 10.20 + edge * 1.35, 2.20, .37, 4.15, 2)
        mesh.box((sign * 3.10, 2.77, 11.708), (.13, .71, .028), "dark")

    masonry(0, -10.35, 18.0, .76, 2.25)
    crenels(0, -10.35, 18.0, .76, 2.25, 14)
    # A light timber hall sits behind the court. Stone protects the lower floor.
    masonry(0, -5.94, 13.6, 6.8, 1.10)
    mesh.box((0, 2.38, -5.94), (13.45, 2.70, 6.65), "plaster")
    mesh.gable_roof(13.6, 6.8, 3.72, 2.45, .32, "tile", "plaster", cz=-5.94)
    for x in [-6.40, -4.20, -2.15, 2.15, 4.20, 6.40]:
        mesh.box((x, 2.42, -2.59), (.18, 2.66, .16), "oak")
    for y in [1.35, 3.56]:
        mesh.box((0, y, -2.58), (13.5, .18, .18), "oak")
    for x in [-5.3, -3.2, 3.2, 5.3]:
        mesh.box((x, 2.48, -2.485), (.91, 1.17, .09), "oak")
        mesh.box((x, 2.48, -2.431), (.72, .98, .03), "dark")
        mesh.box((x, 2.48, -2.405), (.08, .98, .04), "oak")
    mesh.box((0, 1.24, -2.48), (1.58, 2.48, .16), "oak")
    mesh.box((0, 1.06, -2.382), (1.18, 2.11, .05), "planks")
    mesh.box((-.42, 1.05, -2.342), (.11, .12, .035), "metal")
    for x in [-4.5, 5.15]:
        mesh.box((x, 5.68, -6.55), (1.0, 2.48, 1.12), "stone")
        mesh.box((x, 6.99, -6.55), (1.15, .19, 1.28), "plaster")
    return mesh


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
    collection = bpy.data.collections[COLLECTION]
    material = collection.objects["medieval-reference-shop"].data.materials[0]
    name = "medieval-fortified-manor"
    if existing := bpy.data.objects.get(name):
        bpy.data.objects.remove(existing, do_unlink=True)
    obj = build_object(manor(), name, (123, 0, 0), material)
    for owner in list(obj.users_collection):
        owner.objects.unlink(obj)
    collection.objects.link(obj)
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    main()
