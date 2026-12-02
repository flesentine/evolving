"""Add the Classical market furnishings to the editable export library."""
import math
from pathlib import Path
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from author_bronze_craft import beam
from author_neolithic_people import profile
from build_buildings import MB, uv
from build_classical_reference import COLLECTION, SOURCE
from build_variants import build_object


def pottery():
    mesh = MB()
    profile(mesh, [(0, 0, 0), (0, .08, .08), (.045, .087, .087), (.062, .14, .14),
                   (.132, .173, .173), (.155, .177, .177), (.159, .161, .161),
                   (.126, .152, .152), (.07, .099, .099), (.064, 0, 0)], "brick", 20)
    profile(mesh, [(0, 0, 0), (0, .058, .057), (.08, .11, .109), (.19, .12, .12),
                   (.29, .072, .066), (.333, .063, .062), (.35, .076, .073), (.369, .077, .074),
                   (.369, .063, .06), (.320, .048, .047), (.11, .09, .09), (.05, 0, 0)],
            "tile", 16, centre=(-.28, -.02))
    return mesh


def amphora():
    mesh = MB()
    profile(mesh, [(.035, 0, 0), (.075, .056, .055), (.20, .14, .13), (.37, .205, .189),
                   (.57, .226, .211), (.72, .21, .194), (.79, .119, .113), (.93, .085, .083),
                   (.948, .104, .101), (.986, .105, .103), (.989, .079, .077),
                   (.936, .061, .06), (.79, .091, .087), (.63, .166, .154), (.22, .07, .065),
                   (.18, 0, 0)], "daub", 20)
    for sign in (-1, 1):
        points = [(sign * x, y, 0) for x, y in
                  [(.088, .906), (.162, .903), (.216, .858), (.234, .778), (.206, .704)]]
        for a, b in zip(points, points[1:]):
            beam(mesh, a, b, .045, "daub", 8)
    mesh.box((0, .068, 0), (.51, .136, .46), "planks")
    return mesh


def basket():
    mesh = MB()
    profile(mesh, [(0, 0, 0), (0, .148, .115), (.035, .16, .124), (.245, .229, .177),
                   (.268, .232, .179), (.268, .214, .163), (.08, .149, .113), (.036, 0, 0)],
            "thatch", 20)
    for i in range(6):
        y, x = .04 + i * .041, .163 + i * .014
        profile(mesh, [(y, x, x*.78), (y+.010, x+.009, x*.78+.007),
                       (y+.017, x+.005, x*.78+.005)], "planks", 20)
    points = [(.226*math.cos(i*math.pi/12), .25+.23*math.sin(i*math.pi/12), 0) for i in range(13)]
    for a, b in zip(points, points[1:]):
        beam(mesh, a, b, .028, "thatch", 6)
    return mesh


def balance():
    mesh = MB()
    mesh.box((0, .019, 0), (.28, .038, .23), "oak")
    beam(mesh, (0, .033, 0), (0, .489, 0), .04, "metal", 8)
    beam(mesh, (-.32, .437, 0), (.32, .487, 0), .026, "metal", 8)
    for x, top, pan in [(-.29, .44, .145), (.29, .486, .191)]:
        for i in range(3):
            angle = i * math.tau / 3
            beam(mesh, (x, top, 0), (x+.095*math.cos(angle), pan+.021, .095*math.sin(angle)),
                 .009, "dark", 4)
        profile(mesh, [(pan-.019, 0, 0), (pan-.019, .068, .068),
                       (pan+.019, .108, .108), (pan+.019, .094, .094), (pan, .058, .058),
                       (pan, 0, 0)], "metal", 16, centre=(x, 0))
    profile(mesh, [(.032, .041, .041), (.083, .032, .032), (.096, .019, .019),
                   (.096, 0, 0)], "metal", 12, centre=(.08, .068))
    return mesh


def stall():
    mesh = MB()
    for x in (-.74, .74):
        beam(mesh, (x, 0, -.30), (x, .84, .25), .083, "oak")
        beam(mesh, (x, 0, .30), (x, .84, -.25), .083, "oak")
        beam(mesh, (x, .41, -.08), (x, .41, .08), .11, "metal", 8)
        mesh.box((x, .94, -.28), (.060, 1.88, .060), "oak")
        mesh.box((x, 1.62, .29), (.046, .40, .046), "oak")
        beam(mesh, (x, 1.34, .29), (x, .84, -.22), .042, "planks")
    for z in (-.252, 0, .252):
        mesh.box((0, .848, z), (1.75, .064, .249), "planks")
    for i in range(7):
        a, b = -.90 + i * 1.80 / 7, -.90 + (i+1) * 1.80 / 7
        tile = "plaster" if i % 2 else "brick"
        tex = [uv(tile, u, v) for u, v in [(0, 0), (1, 0), (1, 1), (0, 1)]]
        cloth = [(a, 1.89, -.37), (b, 1.89, -.37), (b, 1.70, .47), (a, 1.70, .47)]
        mesh.quad_out(*cloth, (0, 1, 0), *tex)
        mesh.quad_out(*[(x, y-.009, z) for x, y, z in cloth], (0, -1, 0), *tex)
        mesh.quad_out((a, 1.70, .47), (b, 1.70, .47), (b, 1.61, .47), (a, 1.61, .47),
                      (0, 0, 1), *tex)
    return mesh


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
    library = bpy.data.collections[COLLECTION]
    atlas = library.objects["classical-reference-shop"].data.materials[0]
    props = library.children.get("Market Props")
    if props is None:
        props = bpy.data.collections.new("Market Props")
        library.children.link(props)
    for i, make in enumerate((pottery, amphora, basket, balance, stall)):
        name = f"classical-market-{make.__name__}"
        if name in bpy.data.objects:
            bpy.data.objects.remove(bpy.data.objects[name], do_unlink=True)
        obj = build_object(make(), name, (i*3, -9, 0), atlas)
        for owner in list(obj.users_collection):
            owner.objects.unlink(obj)
        props.objects.link(obj)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE))


if __name__ == "__main__":
    main()
