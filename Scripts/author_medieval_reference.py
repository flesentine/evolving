"""Create the editable Corewatch shop-house in metres."""

import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from author_bronze_craft import beam
from build_buildings import MB, uv
from build_medieval_reference import COLLECTION, SOURCE
from build_variants import atlas_material, build_object


def shop_house():
    mesh = MB()
    mesh.box((0, -.32, 0), (5.8, .64, 7), "stone")
    mesh.box((0, 1.95, -.55), (5.6, 3.9, 5.9), "plaster")
    mesh.box((0, 3.28, 2.95), (5.6, 1.24, 1.1), "plaster")
    mesh.box((-2.50, 1.33, 2.95), (.60, 2.66, 1.1), "plaster")
    mesh.box((2.49, 1.33, 2.95), (.62, 2.66, 1.1), "plaster")
    mesh.box((-.03, 1.1, 2.98), (1.27, 2.2, 1.04), "plaster")
    mesh.box((-1.35, 1.07, 2.52), (1.85, 1.96, .10), "dark")
    mesh.box((1.36, 1.10, 2.52), (1.48, 2.2, .10), "oak")
    mesh.box((0, 2.52, 3.87), (4.5, .13, .85), "planks")
    mesh.box((-1.35, .86, 3.81), (1.8, .18, .66), "planks")
    mesh.box((-1.35, .61, 3.83), (1.5, .46, .60), "oak")
    for x in (-2.72, -.70, 1.00, 2.72):
        mesh.box((x, 1.95, 3.54), (.19, 3.9, .20), "oak")
    mesh.box((0, 2.75, 3.55), (5.65, .17, .18), "oak")
    for a, b in [((-2.65, 3.68, 3.57), (-1.98, 2.82, 3.57)),
                 ((2.65, 3.68, 3.57), (1.98, 2.82, 3.57))]:
        beam(mesh, a, b, .12, "oak", 4)

    front, back, eave, ridge = 3.85, -3.85, 3.9, 6.55
    half = 3.1
    for side in (-1, 1):
        a, b = (side * half, eave, front), (side * half, eave, back)
        c, d = (0, ridge, back), (0, ridge, front)
        mesh.quad_out(a, b, c, d, (side, 1, 0),
                      uv("tile", 0, 0), uv("tile", 1, 0), uv("tile", 1, 1), uv("tile", 0, 1))
    for z, side in ((front, 1), (back, -1)):
        mesh.tri_out((-half, eave, z), (half, eave, z), (0, ridge, z), (0, 0, side),
                     uv("plaster", 0, 0), uv("plaster", 1, 0), uv("plaster", .5, 1))
        beam(mesh, (-half, eave, z), (0, ridge, z), .12, "oak", 4)
        beam(mesh, (half, eave, z), (0, ridge, z), .12, "oak", 4)
    mesh.box((0, ridge, 0), (.15, .12, 7.7), "tile")
    return mesh


def main():
    destination = Path(sys.argv[sys.argv.index("--") + 1]) if "--" in sys.argv else SOURCE
    bpy.ops.wm.read_factory_settings(use_empty=True)
    collection = bpy.data.collections.new(COLLECTION)
    bpy.context.scene.collection.children.link(collection)
    material = atlas_material()
    obj = build_object(shop_house(), "medieval-reference-shop", (0, 0, 0), material)
    for owner in list(obj.users_collection):
        owner.objects.unlink(obj)
    collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.file.pack_all()
    destination.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(destination.resolve()), compress=True)


if __name__ == "__main__":
    main()
