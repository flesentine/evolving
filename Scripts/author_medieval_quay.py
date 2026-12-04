"""Add the Medieval cargo store and moored coaster to the Blender library."""

import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from author_bronze_craft import beam
from build_buildings import MB, uv
from build_medieval_reference import COLLECTION, SOURCE
from build_variants import build_object


def store():
    mesh = MB()
    mesh.box((0, -1.19, 0), (3.96, 2.38, 3.38), "stone")
    mesh.box((0, 1.36, -.17), (3.96, 2.72, 3.04), "planks")
    for side in (-1, 1):
        mesh.box((side * 1.34, 1.36, 1.51), (1.28, 2.72, .34), "plaster")
        mesh.box((side * 1.87, 1.36, 1.71), (.18, 2.72, .15), "oak")
        mesh.box((side * .76, 1.36, 1.71), (.16, 2.72, .15), "oak")
        beam(mesh, (side * 1.77, .20, 1.72), (side * .88, 1.67, 1.72), .12, "oak", 4)
    mesh.box((0, 2.44, 1.51), (1.43, .56, .34), "oak")
    mesh.box((0, 1.06, 1.35), (1.42, 2.11, .22), "dark")
    mesh.box((-.36, 1.03, 1.49), (.70, 2.05, .13), "planks")
    beam(mesh, (-.65, .18, 1.58), (-.08, 1.94, 1.58), .10, "oak", 4)
    # Keep the eaves within the dry store reservation.
    mesh.gable_roof(3.96, 3.38, 2.72, 1.56, .13, "tile", "plaster")
    return mesh


def coaster():
    mesh = MB()
    # Longitudinal stations with a narrow stern and a rising bow. Draft is
    # 0.29 m below the waterline. Each ring is a separate visible strake.
    stations = [(-2.82, .035, .70), (-2.18, .62, .51), (-1.10, .91, .42),
                (.15, 1.01, .40), (1.38, .83, .49), (2.24, .49, .65), (2.81, .035, .89)]

    def point(station, side, band):
        z, beam_half, sheer = station
        scale = [.34, .67, .88, 1.0][band]
        height = [-.29, -.11, .14, sheer][band]
        return (beam_half * scale * side, height, z)

    for side in (-1, 1):
        for aft, fore in zip(stations, stations[1:]):
            for band in range(3):
                edge = "planks" if band == 1 else "oak"
                a, b = point(aft, side, band), point(fore, side, band)
                c, d = point(fore, side, band + 1), point(aft, side, band + 1)
                mesh.quad_out(a, b, c, d, (side, -0.35, 0),
                              uv(edge, 0, 0), uv(edge, 1, 0), uv(edge, 1, 1), uv(edge, 0, 1))
            beam(mesh, point(aft, side, 3), point(fore, side, 3), .075, "planks", 4)
    for aft, fore in zip(stations, stations[1:]):
        for i, y in [(0, -.29), (2, .17)]:
            a, b = point(aft, -1, i), point(fore, -1, i)
            c, d = point(fore, 1, i), point(aft, 1, i)
            mesh.quad_out((a[0], y, a[2]), (b[0], y, b[2]), (c[0], y, c[2]), (d[0], y, d[2]),
                          (0, -1 if i == 0 else 1, 0), uv("planks", 0, 0), uv("planks", 1, 0),
                          uv("planks", 1, 1), uv("planks", 0, 1))
    for station, normal in [(stations[0], -1), (stations[-1], 1)]:
        for i in range(3):
            mesh.quad_out(point(station, -1, i), point(station, 1, i),
                          point(station, 1, i + 1), point(station, -1, i + 1),
                          (0, 0, normal), uv("oak", 0, 0), uv("oak", 1, 0), uv("oak", 1, 1), uv("oak", 0, 1))
    for z, width in [(-1.72, 1.14), (-.68, 1.55), (.96, 1.42), (1.94, .81)]:
        mesh.box((0, .31, z), (width, .10, .33), "planks")
        for side in (-1, 1):
            mesh.box((side * width * .33, .22, z), (.14, .16, .21), "oak")
    mesh.box((0, 1.58, .35), (.13, 2.81, .13), "oak")
    beam(mesh, (-.77, 2.12, .35), (.79, 2.54, .35), .075, "oak", 4)
    beam(mesh, (-.73, 2.08, .35), (.75, 2.49, .35), .11, "plaster", 6)
    return mesh


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
    collection = bpy.data.collections[COLLECTION]
    material = collection.objects["medieval-reference-shop"].data.materials[0]
    for name, mesh, offset in [("medieval-quay-store", store(), 74),
                               ("medieval-moored-coaster", coaster(), 84)]:
        if existing := bpy.data.objects.get(name):
            bpy.data.objects.remove(existing, do_unlink=True)
        obj = build_object(mesh, name, (offset, 0, 0), material)
        for owner in list(obj.users_collection):
            owner.objects.unlink(obj)
        collection.objects.link(obj)
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    main()
