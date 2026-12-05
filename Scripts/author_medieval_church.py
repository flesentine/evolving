"""Add a west-tower parish church to the editable Medieval library."""

import math
import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_buildings import MB, uv
from build_medieval_reference import COLLECTION, SOURCE
from build_variants import build_object


def roof(mesh):
    for side in (-1, 1):
        a = (side * 3.95, 4.75, 2)
        b = (side * 3.95, 4.75, -7.95)
        c, d = (0, 7.35, -7.95), (0, 7.35, 2)
        mesh.quad_out(a, b, c, d, (side, 1, 0),
                      uv("tile", 0, 0), uv("tile", 1, 0), uv("tile", 1, 1), uv("tile", 0, 1))
    for z, side in ((2, 1), (-7.95, -1)):
        mesh.tri_out((-3.95, 4.75, z), (3.95, 4.75, z), (0, 7.35, z),
                     (0, 0, side), uv("stone", 0, 0), uv("stone", 1, 0), uv("stone", .5, 1))
    mesh.box((0, 7.35, -2.975), (.19, .16, 9.95), "tile")


def west_door(mesh):
    wall_z = 7.1
    opening = .88
    spring = 1.66
    mesh.box((0, 5.88, wall_z), (4.9, 6.7, .40), "stone")
    for side in (-1, 1):
        mesh.box((side * 1.665, 1.265, wall_z), (1.57, 2.53, .40), "stone")
        mesh.box((side * .99, spring / 2, 7.34), (.22, spring, .21), "plaster")
    mesh.box((0, 1.25, 6.68), (1.81, 2.5, .17), "oak")
    # Individual voussoirs sit around the dark recessed door.
    for i in range(9):
        t0, t1 = (i + .05) * math.pi / 9, (i + .95) * math.pi / 9
        inner, outer = opening, opening + .22
        def point(radius, angle):
            return (radius * math.cos(angle), spring + radius * math.sin(angle), 7.45)
        mesh.quad_out(point(inner, t0), point(outer, t0), point(outer, t1), point(inner, t1),
                      (0, 0, 1), uv("plaster", 0, 0), uv("plaster", 1, 0),
                      uv("plaster", 1, 1), uv("plaster", 0, 1))
    mesh.box((0, 3.96, 7.34), (.40, .95, .18), "dark")
    for x in (-1.12, 1.12):
        mesh.box((x, 7.8, 7.34), (.66, 1.48, .20), "plaster")
        mesh.box((x, 7.8, 7.45), (.43, 1.23, .12), "dark")


def church():
    mesh = MB()
    mesh.box((0, -.75, -2.8), (7.4, 1.5, 9.8), "stone")
    mesh.box((0, -.75, 4.65), (4.9, 1.5, 5.3), "stone")
    mesh.box((0, 2.40, -2.8), (7.4, 4.8, 9.8), "stone")
    mesh.box((0, 4.61, 4.23), (4.9, 9.22, 4.47), "stone")
    west_door(mesh)
    roof(mesh)
    mesh.box((0, 7.67, -7.74), (.19, .66, .21), "plaster")
    mesh.box((0, 7.79, -7.74), (.54, .14, .21), "plaster")
    for side in (-1, 1):
        for z in (-5.7, -2.85, 0):
            mesh.box((side * 3.72, 2.85, z), (.20, 1.96, .68), "plaster")
            mesh.box((side * 3.84, 2.85, z), (.12, 1.64, .46), "dark")
        for z in (-6.8, -1.45, 1.15):
            mesh.box((side * 3.82, 1.58, z), (.48, 3.16, .42), "stone")
    mesh.box((0, 9.25, 4.64), (5.25, .29, 5.63), "stone")
    for x in (-2.39, 2.39):
        for z in (2.17, 4.65, 7.1):
            mesh.box((x, 9.69, z), (.48, .65, .58), "stone")
    for z in (2.17, 7.1):
        mesh.box((0, 9.69, z), (.67, .65, .47), "stone")
    return mesh


def wall():
    mesh = MB()
    mesh.box((0, -.10, 0), (1, .80, .94), "stone")
    # Broad coping and narrow seams stay visible against the grass.
    for i in range(8):
        x = (i + .5) / 8 - .5
        mesh.box((x, .40 - (i % 3) * .014, 0), (.117, .20, 1), "stone")
    return mesh


def marker():
    mesh = MB()
    mesh.box((0, -.11, 0), (1, .78, 1), "plaster")
    # Closed, curved cap on the face of the slab.
    for i in range(8):
        a, b = i * math.pi / 8, (i + 1) * math.pi / 8
        def tip(t, z):
            return (.50 * math.cos(t), .28 + .22 * math.sin(t), z)
        for z, side in ((.50, 1), (-.50, -1)):
            mesh.tri_out((0, .28, z), tip(a, z), tip(b, z), (0, 0, side),
                         uv("plaster", .5, 0), uv("plaster", 0, 1), uv("plaster", 1, 1))
        mesh.quad_out(tip(a, -.50), tip(a, .50), tip(b, .50), tip(b, -.50),
                      (math.cos((a + b) / 2), math.sin((a + b) / 2), 0),
                      uv("plaster", 0, 0), uv("plaster", 1, 0), uv("plaster", 1, 1), uv("plaster", 0, 1))
    mesh.box((0, .015, .50), (.50, .073, .001), "stone")
    mesh.box((0, .076, .50), (.10, .28, .001), "stone")
    return mesh


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
    collection = bpy.data.collections[COLLECTION]
    material = collection.objects["medieval-reference-shop"].data.materials[0]
    assets = [("medieval-parish-church", church(), 33),
              ("medieval-churchyard-wall", wall(), 43),
              ("medieval-grave-marker", marker(), 49)]
    for name, mesh, offset in assets:
        if existing := bpy.data.objects.get(name):
            bpy.data.objects.remove(existing, do_unlink=True)
        obj = build_object(mesh, name, (offset, 0, 0), material)
        for owner in list(obj.users_collection):
            owner.objects.unlink(obj)
        collection.objects.link(obj)
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    main()
