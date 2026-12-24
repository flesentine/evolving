"""Coranwick's early motor-age grocer and adjoining bay-front house, in metres.

Create the initial editable source once. Export edits with build_modern_reference.py.
"""
import math
from pathlib import Path
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_buildings import MB, uv
from build_modern_reference import COLLECTION, SOURCE
from build_variants import atlas_material, build_object

NAME = "modern-reference-high-street"


def saloon(mesh, x):
    box = mesh.box
    # Running boards, upright glazed cabin, bonnet, grille and bumper.
    box((x, .40, 1.12), (1.6, .14, 3.7), "dark")
    box((x, .68, .64), (1.49, .53, 2.65), "metal")
    box((x, 1.27, .61), (1.36, .69, 2.14), "glass")
    for side in (-1, 1):
        for z in (-.45, .58, 1.66):
            box((x + side * .68, 1.25, z), (.075, .7, .085), "dark")
        box((x + side * .78, .74, 1.12), (.21, .10, 3.63), "dark")
        box((x + side * .57, .86, 2.89), (.21, .22, .16), "marble")
    box((x, 1.65, .61), (1.52, .13, 2.34), "dark")
    box((x, .75, 2.28), (1.05, .6, 1.19), "metal")
    box((x, .77, 2.89), (.75, .53, .06), "dark")
    for i in range(-3, 4):
        box((x + i * .096, .77, 2.93), (.035, .52, .04), "concrete")
    box((x, .37, 3.04), (1.69, .09, .10), "concrete")
    for side in (-1, 1):
        for z in (-.06, 2.47):
            for radius, offset, material in ((.34, .9, "dark"), (.16, .92, "concrete")):
                def rim(i, width):
                    angle = math.pi * i / 6
                    return (x + side * width, .34 + radius * math.cos(angle), z + radius * math.sin(angle))
                for i in range(12):
                    a, b = rim(i, offset), rim(i + 1, offset)
                    mesh.tri_out((a[0], .34, z), a, b, (side, 0, 0),
                                 uv(material, .5, .5), uv(material, 0, 0), uv(material, 1, 0))
                    mesh.quad_out(a, b, rim(i + 1, .71), rim(i, .71), (0, a[1] - .34, a[2] - z),
                                  uv(material, 0, 0), uv(material, 1, 0),
                                  uv(material, 1, 1), uv(material, 0, 1))


def frontage():
    m = MB()
    box = m.box
    # Keep a single runtime mesh, with selectable parts for editing in Blender.
    groups = {"Foundation": 0}
    box((0, -.47, 0), (12.7, .94, 7), "concrete")
    groups["Saloon"] = len(m.v)
    saloon(m, -5)
    groups["House"] = len(m.v)
    # Rendered upper walls, projecting bay and chimney pots.
    box((-1.36, 1.42, -.12), (4.78, 2.84, 6.76), "brick")
    box((-1.36, 4.06, -.12), (4.78, 2.44, 6.76), "plaster")
    m.gable_roof(4.78, 6.76, 5.28, 1.84, .19, "tile", "plaster", cx=-1.36, cz=-.12)
    box((-2.84, 6.37, -.53), (.62, 2.7, .63), "brick")
    for x in (-3, -2.68):
        box((x, 7.86, -.53), (.2, .33, .2), "tile")
    box((-1.92, 1.21, 3.33), (2.38, 2.42, .46), "plaster")
    box((-1.92, 2.49, 3.35), (2.58, .16, .72), "slate")
    for x, y, z, width in [(-1.92, 1.45, 3.57, 2.16), (-2.47, 4.03, 3.28, 1.37),
                           (-.23, 4.03, 3.28, 1.37)]:
        box((x, y, z), (width, 1.38, .09), "glass")
        for i in (-1, 0, 1):
            box((x + i * width / 2, y, z + .05), (.08, 1.44, .075), "marble")
        for dy in (-.7, .31, .7):
            box((x, y + dy, z + .05), (width + .15, .075, .09), "marble")
    groups["Grocer"] = len(m.v)
    # Flat parapet, paired display windows and striped canvas canopy.
    box((3.62, 1.86, -.07), (5.31, 3.72, 6.78), "brick")
    box((3.62, 3.76, -.07), (5.47, .16, 6.95), "concrete")
    box((3.62, 3.25, 3.37), (5.27, .63, .17), "oak")
    for x, width in [(2.34, 2.24), (5.42, 1.21)]:
        box((x, 1.51, 3.35), (width, 1.85, .14), "glass")
        box((x, .56, 3.43), (width + .1, .15, .26), "marble")
        for dx in (-.5, 0, .5):
            box((x + dx * width, 1.5, 3.45), (.07, 1.86, .1), "oak")
    groups["Doors and steps"] = len(m.v)
    for x in (.14, 4.15):
        box((x, 1.11, 3.37), (1, 2.22, .24), "door")
        box((x, .065, 3.53), (1.13, .13, .4), "concrete")
        box((x, 1.63, 3.5), (.66, .77, .05), "glass")
    groups["Awning"] = len(m.v)
    for i in range(13):
        x = 1.22 + .4 * i
        mat = "tile" if i % 2 == 0 else "marble"
        m.quad_out((x-.2, 2.95, 3.39), (x+.2, 2.95, 3.39),
                   (x+.2, 2.57, 4.32), (x-.2, 2.57, 4.32), (0, 1, 1),
                   uv(mat, 0, 0), uv(mat, 1, 0), uv(mat, 1, 1), uv(mat, 0, 1))
        box((x, 2.49, 4.32), (.4, .17, .055), mat)
    groups["Streetlamp"] = len(m.v)
    # Cast iron post and globe on the drive side, clear of the pedestrian lane.
    box((-3.72, 1.74, 4.64), (.12, 5.28, .12), "dark")
    box((-3.72, -.03, 4.64), (.26, 1.65, .26), "metal")
    for y, width, height, mat in [(4.29,.49,.12,"dark"), (4.6,.37,.52,"marble"),
                                  (4.92,.55,.12,"dark"), (5.04,.26,.14,"metal")]:
        box((-3.72, y, 4.64), (width, height, width), mat)
    return m, groups


def main():
    if SOURCE.exists():
        raise FileExistsError(f"{SOURCE} already exists. Export edits with build_modern_reference.py")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mesh, groups = frontage()
    obj = build_object(mesh, NAME, (0, 0, 0), atlas_material())
    stops = list(groups.values())[1:] + [len(mesh.v)]
    for (name, start), stop in zip(groups.items(), stops):
        obj.vertex_groups.new(name=name).add(list(range(start, stop)), 1.0, "REPLACE")

    collection = bpy.data.collections.new(COLLECTION)
    bpy.context.scene.collection.children.link(collection)
    for owner in list(obj.users_collection):
        owner.objects.unlink(obj)
    collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.context.scene.unit_settings.system = "METRIC"
    SOURCE.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    main()
