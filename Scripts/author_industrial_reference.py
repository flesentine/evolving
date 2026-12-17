"""Author the Zorenfell terrace pair and attached workshop in Blender."""
from pathlib import Path
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_buildings import MB
from build_industrial_reference import COLLECTION, SOURCE
from build_neolithic_reference import export
from build_variants import atlas_material, build_object

NAME = "industrial-reference-mill-street"


def frontage():
    mesh = MB()
    mesh.box((0, -.71, 0), (12.6, 1.42, 7), "stone")
    mesh.box((-2.15, 2.55, -.08), (8.25, 5.1, 6.8), "brick")
    mesh.gable_roof(8.25, 6.8, 5.1, 1.55, .16, "slate", "brick", cx=-2.15)
    for x in (-5.25, -1.14):
        mesh.box((x, 1.09, 3.36), (.92, 2.08, .16), "door")
        mesh.box((x, .09, 3.43), (1.1, .18, .33), "stone")
        mesh.box((x, 2.21, 3.4), (1.1, .18, .21), "stone")
        for wx, y in [(x + 1.53, 1.53), (x + .75, 3.82)]:
            mesh.box((wx, y, 3.36), (.98, 1.38, .16), "stone")
            mesh.box((wx, y, 3.46), (.77, 1.14, .09), "glass")
            mesh.box((wx, y, 3.52), (.75, .075, .06), "oak")
        mesh.box((x + 1, 6.21, -.68), (.54, 1.78, .48), "brick")
        mesh.box((x + 1, 7.12, -.68), (.66, .14, .60), "stone")

    # Two piers and a lintel frame an open workshop entrance.
    mesh.box((4.15, 1.71, -3.29), (4.32, 3.42, .38), "brick")
    mesh.box((6.10, 1.71, -.04), (.34, 3.42, 6.55), "brick")
    for x in (2.27, 6.03):
        mesh.box((x, 1.5, 3.29), (.5, 3.0, .41), "brick")
    mesh.box((4.15, 3.12, 3.29), (4.32, .60, .42), "brick")
    mesh.box((4.15, 2.8, 3.52), (4.32, .16, .25), "stone")
    mesh.gable_roof(4.15, 6.88, 3.42, .9, .14, "slate", "brick", cx=4.17)
    mesh.box((4.76, .94, 1.7), (1.9, .18, .79), "planks")
    for x in (4.02, 5.5):
        mesh.box((x, .45, 1.7), (.14, .9, .73), "oak")
    return mesh


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    model = build_object(frontage(), NAME, (0, 0, 0), atlas_material())
    collection = bpy.data.collections.new(COLLECTION)
    bpy.context.scene.collection.children.link(collection)
    for owner in list(model.users_collection):
        owner.objects.unlink(model)
    collection.objects.link(model)
    SOURCE.parent.mkdir(parents=True, exist_ok=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)
    export([model], SOURCE.parent.parent / "Buildings" / "variants")


if __name__ == "__main__":
    main()
