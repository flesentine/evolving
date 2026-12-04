"""Add a pointed gate vault to the editable Medieval library."""

import math
import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_buildings import MB, uv
from build_medieval_reference import COLLECTION, SOURCE
from build_variants import build_object


def vault():
    mesh = MB()
    # Local X runs with the road, Z across it. The spring lies at Y=0.
    # These match the clear span and depth axes used by gatehouse placement.
    width = .84
    height = 1.10
    sections = 12

    def underside(z):
        # Two circular arcs meet at the crown. Both spring points retain the
        # same clear span as the unadorned gate footprint.
        return (math.sqrt(1.2 ** 2 - (abs(z) + .31) ** 2)
                - math.sqrt(1.2 ** 2 - (width + .31) ** 2)) * 1.02

    def wall_uv(z, y):
        return uv("stone", (z + 1) * .5, y / height)

    edge = [-1] + [-width + 2 * width * i / sections for i in range(sections + 1)] + [1]
    for a, b in zip(edge, edge[1:]):
        ya, yb = (underside(z) if abs(z) < width else 0 for z in (a, b))
        for end in (-.5, .5):
            mesh.quad_out((end, ya, a), (end, yb, b), (end, height, b), (end, height, a),
                          (end, 0, 0), wall_uv(a, ya), wall_uv(b, yb), wall_uv(b, height), wall_uv(a, height))
        mesh.quad_out((-.5, ya, a), (.5, ya, a), (.5, yb, b), (-.5, yb, b),
                      (0, -1, 0), uv("stone", 0, 0), uv("stone", 1, 0),
                      uv("stone", 1, 1), uv("stone", 0, 1))
        if abs(a) <= width and abs(b) <= width:
            for end in (-1, 1):
                front = end * .505
                mesh.quad_out((front, ya, a), (front, yb, b), (front, yb + .10, b), (front, ya + .10, a),
                              (end, 0, 0), uv("plaster", 0, 0), uv("plaster", 1, 0),
                              uv("plaster", 1, 1), uv("plaster", 0, 1))

    for side in (-1, 1):
        z = float(side)
        mesh.quad_out((-.5, 0, z), (.5, 0, z), (.5, height, z), (-.5, height, z),
                      (0, 0, side), uv("stone", 0, 0), uv("stone", 1, 0),
                      uv("stone", 1, 1), uv("stone", 0, 1))
    mesh.box((0, height - .08, 0), (1, .16, 2), "stone")
    for end in (-.425, .425):
        for i in range(5):
            mesh.box((end, height + .075, (i - 2) * .38), (.15, .15, .21), "stone")
    return mesh


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
    collection = bpy.data.collections[COLLECTION]
    material = collection.objects["medieval-reference-shop"].data.materials[0]
    name = "medieval-gate-vault"
    if existing := bpy.data.objects.get(name):
        bpy.data.objects.remove(existing, do_unlink=True)
    obj = build_object(vault(), name, (55, 0, 0), material)
    for owner in list(obj.users_collection):
        owner.objects.unlink(obj)
    collection.objects.link(obj)
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    main()
