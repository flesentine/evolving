"""Author the Classical clothing and hand props in the shared Blender library."""
import math
from pathlib import Path
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from author_bronze_craft import beam
from author_neolithic_people import limb, patch, profile
from build_buildings import MB
from build_classical_reference import COLLECTION, SOURCE
from build_variants import build_object


def tunic(tile, edge):
    mesh = MB()
    profile(mesh, [(-.28, 0, 0), (-.28, .242, .141), (-.23, .237, .139),
                   (-.05, .188, .123), (.035, .170, .119), (.23, .190, .127),
                   (.415, .222, .133), (.462, .116, .078), (.477, .069, .062),
                   (.477, 0, 0)], tile, 12)
    profile(mesh, [(-.263, .244, .143), (-.231, .240, .141)], edge, 12)
    profile(mesh, [(.008, .179, .125), (.049, .177, .123)], "oak", 12)
    mesh.box((.029, .029, .13), (.047, .040, .021), "metal")
    mesh.box((-.042, .399, .129), (.027, .092, .014), edge)
    mesh.box((.042, .399, .129), (.027, .092, .014), edge)
    return mesh


def cloak():
    mesh = MB()
    # Short shoulder cape pinned at the right collar, with the front left open.
    for i in range(12):
        a, b = (1.12 + j * (math.tau - 2.37) / 12 for j in (i, i + 1))

        def cloth(angle, shoulder):
            fold = math.cos(angle * 6) * .011
            if shoulder:
                return (.237 * math.sin(angle), .437, .150 * math.cos(angle))
            edge = .71 * max(0, math.cos(angle))
            return ((.272 + fold) * math.sin(angle), -.16 + edge, (.178 + fold) * math.cos(angle))

        points = [cloth(a, True), cloth(b, True), cloth(b, False), cloth(a, False)]
        tile = "daub" if i % 3 == 1 else "oak"
        tex = [patch(tile, u, v) for u, v in [(0, 1), (1, 1), (1, 0), (0, 0)]]
        out = (math.sin((a + b) / 2), 0, math.cos((a + b) / 2))
        mesh.quad_out(*points, out, *tex)
        inner = [(x * .977, y, z * .969) for x, y, z in points]
        mesh.quad_out(*inner, tuple(-x for x in out), *tex)
    profile(mesh, [(.441, .228, .146), (.478, .111, .089), (.488, .079, .071)], "daub", 12)
    mesh.box((.113, .419, .144), (.056, .054, .020), "metal")
    return mesh


def shoe():
    mesh = MB()
    profile(mesh, [(0, 0, 0), (0, .061, .112), (.031, .062, .114),
                   (.041, .058, .107), (.041, 0, 0)], "door", 10, centre=(0, .042))
    profile(mesh, [(.030, .056, .107), (.057, .057, .105), (.079, .043, .081),
                   (.090, .030, .041), (.090, 0, 0)], "planks", 10, centre=(0, .046))
    for z in (.105, .057, -.016):
        beam(mesh, (-.049, .049, z), (.046, .052, z + .023), .022, "oak")
    profile(mesh, [(.084, .048, .043), (.105, .045, .040)], "door", 10)
    return mesh


def hand_jar():
    mesh = MB()
    profile(mesh, [(0, 0, 0), (0, .071, .066), (.077, .079, .074), (.204, .128, .119),
                   (.341, .137, .128), (.432, .092, .085), (.473, .065, .058),
                   (.515, .061, .056), (.526, .077, .072), (.544, .077, .071),
                   (.544, .060, .055), (.502, .049, .044), (.424, .074, .068),
                   (.332, .114, .104), (.10, .062, .056), (.075, 0, 0)], "brick", 20)
    for sign in (-1, 1):
        points = [(sign*x, y, 0) for x, y in [(.059, .504), (.139, .491), (.182, .427), (.167, .349), (.127, .321)]]
        for a, b in zip(points, points[1:]):
            beam(mesh, a, b, .031, "brick", 8)
    return mesh


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
    exports = bpy.data.collections[COLLECTION]
    atlas = exports.objects["classical-reference-shop"].data.materials[0]
    group = exports.children.get("Civilian Clothing")
    if group is None:
        group = bpy.data.collections.new("Civilian Clothing")
        exports.children.link(group)
    parts = [
        ("tunic-flax", tunic("thatch", "brick")),
        ("tunic-madder", tunic("brick", "oak")),
        ("cloak", cloak()),
        ("sleeve", limb([(-1, 0, 0), (-1, .066, .060), (-.33, .081, .067),
                         (0, .076, .066), (0, 0, 0)], "daub")),
        ("leg", limb([(-1, 0, 0), (-1, .042, .038), (-.53, .056, .051),
                      (-.16, .074, .064), (0, .076, .070), (0, 0, 0)], "planks")),
        ("shoe", shoe()),
        ("jar", hand_jar()),
    ]
    for i, (suffix, mesh) in enumerate(parts):
        name = "classical-person-" + suffix
        if name in bpy.data.objects:
            bpy.data.objects.remove(bpy.data.objects[name], do_unlink=True)
        obj = build_object(mesh, name, (i * 2, -14, 0), atlas)
        for owner in list(obj.users_collection):
            owner.objects.unlink(obj)
        group.objects.link(obj)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE))


if __name__ == "__main__":
    main()
