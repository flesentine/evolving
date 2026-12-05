"""Create the editable Pelorgate print shop and export its reference mesh."""

import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_buildings import MB
from build_neolithic_reference import export
from build_renaissance_reference import COLLECTION, SOURCE
from build_variants import atlas_material, build_object

NAME = "renaissance-reference-print-shop"


def workshop():
    mesh = MB()
    mesh.box((0, -.31, 0), (5.8, .62, 7), "stone")
    mesh.box((0, .04, 0), (5.65, .08, 6.95), "planks")
    mesh.box((0, 2.25, -3.28), (5.75, 4.5, .44), "brick")
    for sign in (-1, 1):
        mesh.box((sign * 2.64, 2.25, -.04), (.46, 4.5, 6.58), "brick")
        mesh.box((sign * 2.29, 1.21, 3.1), (1.02, 2.42, .57), "stone")
        mesh.box((sign * 1.30, 3.47, 3.43), (1.30, 1.45, .20), "stone")
        mesh.box((sign * 1.30, 3.47, 3.55), (.94, 1.09, .10), "glass")
        mesh.box((sign * 1.30, 3.47, 3.62), (.09, 1.09, .08), "oak")
    mesh.box((0, 3.45, 3.21), (5.7, 2.1, .43), "brick")
    mesh.box((0, 2.46, 3.48), (5.85, .23, .38), "stone")
    mesh.box((0, 4.46, 3.48), (5.85, .20, .38), "stone")
    mesh.gable_roof(5.7, 6.9, 4.5, 2.1, .21, "tile", "brick")
    mesh.box((0, 2.51, 3.79), (2.12, .35, .18), "oak")
    for x in [-.64, 0, .64]:
        mesh.box((x, 2.5, 3.90), (.26, .21, .05), "plaster")

    # Open workshop facing the street. The press is behind the threshold.
    for x in (-1.05, .25):
        mesh.box((x, 1.14, 2.08), (.18, 2.16, .19), "oak")
    mesh.box((-.40, 2.13, 2.08), (1.48, .24, .48), "oak")
    mesh.box((-.40, .78, 2.08), (1.50, .18, 1.18), "oak")
    mesh.box((-.40, 1.17, 2.11), (.91, .18, .73), "planks")
    mesh.box((-.40, 1.64, 2.08), (.13, .84, .14), "metal")
    mesh.box((-.13, 1.55, 2.08), (.95, .075, .075), "oak")
    mesh.box((-.40, .90, 2.21), (.57, .06, .45), "plaster")
    mesh.box((1.38, .65, 1.32), (1.22, 1.13, .59), "oak")
    for z in (1.15, 1.41, 1.53):
        mesh.box((1.38, 1.24, z), (.86, .065, .14), "plaster")
    return mesh


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    obj = build_object(workshop(), NAME, (0, 0, 0), atlas_material())
    collection = bpy.data.collections.new(COLLECTION)
    bpy.context.scene.collection.children.link(collection)
    for owner in list(obj.users_collection):
        owner.objects.unlink(obj)
    collection.objects.link(obj)
    bpy.context.preferences.filepaths.save_version = 0
    SOURCE.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)
    export([obj], SOURCE.parent.parent / "Buildings" / "variants")


if __name__ == "__main__":
    main()
