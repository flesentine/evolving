"""Add the MOD-03 housing family to the editable Modern collection."""
from pathlib import Path
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_buildings import MB
from build_modern_reference import COLLECTION, SOURCE
from build_variants import build_object


def house(kind, width, height, doors, windows, stacks, wall, roof):
    """Metres, +Z toward the pavement. Each opening has a level walk to the gate."""
    m = MB()
    half = width / 2
    m.box((0, -.8, .75), (width + .7, 1.6, 7.4), "stone")
    m.box((0, height / 2, 0), (width, height, 5.2), wall)
    m.box((0, .22, 0), (width + .08, .44, 5.28), "brick")
    if kind in ("semi", "bungalow"):
        m.hip_roof(width, 5.2, height, 1.75, .32, roof)
    else:
        m.gable_roof(width, 5.2, height, 2, .32, roof, wall)
    m.box((0, height - .08, 2.75), (width + .6, .16, .25), "plaster")
    for x in stacks:
        m.box((x, height + 1.2, -.45), (.56, 2.5, .62), "brick")
        m.box((x, height + 2.49, -.45), (.67, .12, .72), "stone")
        for dx in (-.14, .14):
            m.box((x + dx, height + 2.7, -.45), (.19, .32, .19), "tile")

    def window(x, y, z, w):
        m.box((x, y, z), (w, 1.28, .12), "plaster")
        m.box((x, y, z + .08), (w - .15, 1.12, .065), "glass")
        m.box((x - .16*w, y, z + .13), (.07, 1.12, .05), "plaster")
        m.box((x, y + .29, z + .13), (w - .12, .06, .05), "plaster")
        m.box((x, y - .67, z), (w + .12, .11, .35), "stone")

    for x in windows:
        bay = kind == "semi" or (kind == "detached" and x < 0)
        w = 1.4 if kind == "terrace" else 2
        if bay:
            m.box((x, 1.2, 2.85), (2.24, 2.4, .56), "brick")
            m.gable_roof(2.24, .8, 2.4, .48, .13, roof, wall, cx=x, cz=2.85)
        window(x, 1.45, 3.15 if bay else 2.63, w)
        if height > 4:
            window(x, 4.04, 2.63, w)
    for x in doors:
        m.box((x, 1.1, 2.65), (1.08, 2.2, .14), "plaster")
        m.box((x, 1.07, 2.75), (.92, 2.12, .09), "door")
        m.box((x, 1.64, 2.81), (.62, .53, .05), "glass")
        m.box((x, 2.24, 2.9), (1.34, .13, .74), "slate")
        m.box((x, .036, 3.55), (1.2, .072, 1.8), "concrete")
    # Split both the lawn and the low boundary hedge at each path.
    left = -half - .3
    for right in [x - .6 for x in doors] + [half + .3]:
        centre = (left + right) / 2
        m.box((centre, .025, 3.55), (right - left, .05, 1.76), "turf")
        m.box((centre, .32, 4.21), (right - left, .64, .36), "turf")
        left = right + 1.2
    return kind, m


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
    collection = bpy.data.collections[COLLECTION]
    atlas = collection.objects["modern-reference-high-street"].data.materials[0]
    for index, (kind, mesh) in enumerate([
        house("terrace", 9.3, 5.3, [-3.9, -.8, 2.3], [-2.45, .65, 3.75], [-1.55, 1.55], "brick", "slate"),
        house("semi", 8.4, 5.2, [-3.39, 3.39], [-1.43, 1.43], [0], "plaster", "tile"),
        house("bungalow", 6.6, 2.8, [0], [-1.92, 1.92], [1.6], "brick", "tile"),
        house("detached", 7.6, 5.6, [.33], [-2, 2.49], [-3], "plaster", "slate"),
    ]):
        name = "modern-" + kind
        if existing := bpy.data.objects.get(name):
            bpy.data.objects.remove(existing, do_unlink=True)
        obj = build_object(mesh, name, (17 + index * 13, 0, 0), atlas)
        for owner in list(obj.users_collection):
            owner.objects.unlink(obj)
        collection.objects.link(obj)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    main()
