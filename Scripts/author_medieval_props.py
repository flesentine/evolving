"""Add hand-scale trade and household objects to the Medieval library."""

import math
import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_buildings import MB, uv
from build_medieval_reference import COLLECTION, SOURCE
from build_variants import build_object


def rings(mesh, profile, finish, sides=12):
    """Build an upright surface of revolution in the writer's Y-up coordinates."""
    for index, ((y0, r0), (y1, r1)) in enumerate(zip(profile, profile[1:])):
        material = finish[index] if isinstance(finish, list) else finish
        for segment in range(sides):
            a = math.tau * segment / sides
            b = math.tau * (segment + 1) / sides
            def point(y, r, angle):
                return r * math.cos(angle), y, r * math.sin(angle)
            middle = (a + b) / 2
            mesh.quad_out(point(y0, r0, a), point(y0, r0, b),
                          point(y1, r1, b), point(y1, r1, a),
                          (math.cos(middle), r0 - r1, math.sin(middle)),
                          uv(material, 0, 0), uv(material, 1, 0),
                          uv(material, 1, 1), uv(material, 0, 1))
    for y, radius, sign in [(*profile[0], -1), (*profile[-1], 1)]:
        material = finish[-1] if isinstance(finish, list) else finish
        for i in range(sides):
            a, b = math.tau * i / sides, math.tau * (i + 1) / sides
            mesh.tri_out((0, y, 0), (radius * math.cos(a), y, radius * math.sin(a)),
                         (radius * math.cos(b), y, radius * math.sin(b)), (0, sign, 0),
                         uv(material, .5, .5), uv(material, 0, 0), uv(material, 1, 0))


def barrel():
    mesh = MB()
    rings(mesh, [(-.12, .23), (.06, .23), (.12, .26), (.15, .275),
                 (.32, .285), (.48, .275), (.51, .255), (.68, .23)],
          ["planks", "oak", "metal", "planks", "planks", "metal", "planks"])
    return mesh


def hamper():
    mesh = MB()
    rings(mesh, [(-.12, .19), (.03, .21), (.26, .27), (.30, .27)], "thatch")
    for x, z in [(-.10, -.065), (.09, -.07), (.015, .12)]:
        mesh.box((x, .30, z), (.12, .10, .12), "plaster")
    return mesh


def pitcher():
    mesh = MB()
    rings(mesh, [(-.12, .115), (.015, .13), (.105, .155), (.22, .127),
                 (.29, .08), (.34, .083), (.36, .102)], "tile")
    mesh.box((.15, .19, 0), (.07, .14, .055), "tile")
    return mesh


def crate():
    mesh = MB()
    mesh.box((0, .15, 0), (.68, .54, .48), "planks")
    for z in (-.25, .25):
        for x in (-.24, .24):
            mesh.box((x, .15, z), (.11, .54, .035), "oak")
    return mesh


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
    collection = bpy.data.collections[COLLECTION]
    material = collection.objects["medieval-reference-shop"].data.materials[0]
    for i, (kind, mesh) in enumerate([("barrel", barrel()), ("hamper", hamper()),
                                      ("pitcher", pitcher()), ("crate", crate())]):
        name = "medieval-prop-" + kind
        if existing := bpy.data.objects.get(name):
            bpy.data.objects.remove(existing, do_unlink=True)
        obj = build_object(mesh, name, (92 + i * 2, 0, 0), material)
        for owner in list(obj.users_collection):
            owner.objects.unlink(obj)
        collection.objects.link(obj)
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    main()
