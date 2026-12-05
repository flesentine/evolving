"""Add two ordinary Medieval homes to the editable MED-02 library."""

import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_buildings import MB
from build_medieval_reference import COLLECTION, SOURCE
from build_variants import build_object


def front_wall(mesh, width, height, front, wall, door_x, door_width):
    door_height = 2.05
    left = door_x - door_width / 2
    right = door_x + door_width / 2
    for x0, x1 in [(-width / 2, left), (right, width / 2)]:
        mesh.box(((x0 + x1) / 2, height / 2, front),
                 (x1 - x0, height, .34), wall)
    mesh.box((door_x, (height + door_height) / 2, front),
             (door_width, height - door_height, .34), wall)
    mesh.box((door_x, door_height / 2, front - .22),
             (door_width, door_height, .12), "oak")
    for x in (left, right):
        mesh.box((x, door_height / 2, front + .19), (.13, door_height, .13), "oak")
    mesh.box((door_x, door_height, front + .19), (door_width + .22, .17, .13), "oak")


def home(width, depth, height, rise, door_x, wall, roof, skirt):
    mesh = MB()
    front = depth / 2 - .17
    mesh.box((0, -skirt / 2, 0), (width, skirt, depth), "stone")
    mesh.box((0, height / 2, -.17), (width, height, depth - .34), wall)
    front_wall(mesh, width, height, front, wall, door_x, 1.18)
    mesh.gable_roof(width, depth, height, rise, .38, roof, wall)
    return mesh


def longhouse():
    mesh = home(9.1, 5.1, 2.45, 2.0, -1.6, "plaster", "thatch", 1.25)
    for x in (-4.42, -.4, 1.6, 4.42):
        mesh.box((x, 1.22, 2.59), (.15, 2.44, .18), "oak")
    mesh.box((2.65, 1.5, 2.59), (1.18, .53, .13), "dark")
    mesh.box((2.65, 1.5, 2.67), (.10, .55, .11), "oak")
    return mesh


def merchant():
    mesh = home(8.2, 10.8, 6.35, 3.15, 1.85, "stone", "tile", 1.5)
    mesh.box((0, 3.24, 5.43), (8.38, .22, .23), "stone")
    for x, y in [(-2.44, 1.75), (-2.44, 4.65), (0, 4.65), (2.44, 4.65)]:
        mesh.box((x, y, 5.43), (1.18, 1.55, .14), "plaster")
        mesh.box((x, y, 5.52), (.84, 1.18, .08), "dark")
        mesh.box((x, y, 5.58), (.09, 1.26, .09), "oak")
        mesh.box((x, y - .71, 5.54), (1.28, .13, .33), "stone")
    mesh.box((-2.65, 7.5, -.9), (1.06, 4.3, .93), "stone")
    mesh.box((-2.65, 9.65, -.9), (1.28, .21, 1.15), "stone")
    return mesh


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
    collection = bpy.data.collections[COLLECTION]
    material = collection.objects["medieval-reference-shop"].data.materials[0]
    for name, mesh, offset in [("medieval-longhouse", longhouse(), -13),
                               ("medieval-merchant-house", merchant(), 14)]:
        if existing := bpy.data.objects.get(name):
            bpy.data.objects.remove(existing, do_unlink=True)
        obj = build_object(mesh, name, (offset, 0, 0), material)
        for owner in list(obj.users_collection):
            owner.objects.unlink(obj)
        collection.objects.link(obj)
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    main()
