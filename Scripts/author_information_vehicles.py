"""Information Age street vehicles. Metres, +Z forward, tyre contacts at Y=0."""
from pathlib import Path
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from author_modern_vehicles import PaintMesh, quad, rod, wheel
from build_information_reference import COLLECTION, SOURCE
from build_variants import build_object

# Width, length, half-track, half-wheelbase, radius, paint.
FLEET = {
    "hatch": (1.72, 3.72, .75, 1.20, .30, "tile"),
    "taxi": (1.82, 4.54, .80, 1.39, .32, "thatch"),
    "crossover": (1.90, 4.56, .83, 1.40, .36, "marble"),
    "pickup": (1.96, 5.18, .86, 1.60, .39, "turf"),
    "courier": (1.98, 5.02, .87, 1.60, .36, "plaster"),
    "shuttle": (2.06, 5.64, .90, 1.86, .37, "slate"),
}


def make(kind):
    width, length, track, axle, r, paint = FLEET[kind]
    w, l = width / 2, length / 2
    m = PaintMesh()
    box = m.box
    tall = kind in ("courier", "shuttle")
    belt = 2 * r + .04
    top = 1.14 if tall else belt + .23
    box((0, .43, 0), (2 * track - .26, .30, length - .25), "dark")
    for s in (-1, 1):
        for z in (-axle, axle):
            wheel(m, s * track, z, r, .205)
    for lo, hi in [(-l, -axle-r), (-axle+r, axle-r), (axle+r, l)]:
        box((0, (.28+belt)/2, (hi+lo)/2), (width, belt-.28, hi-lo), paint)
    box((0, (belt+top)/2, 0), (width, top-belt, length), paint)
    for s in (-1, 1):
        box((0, .33, s*l), (width+.015, .13, .10), "dark")
        box((0, .49, s*l), (.46, .12, .038), "marble")
        box((s*(w-.21), top-.14, l), (.36, .105, .055), "marble")
        box((s*(w-.16), top-.16, -l), (.24, .18, .045), "tile")
    box((0, .65, l), (width-.90, .11, .045), "dark")

    # Sloping windscreen and side pillars meet the roof at the same ring.
    roof, back, rear, nose, front = {
        "hatch": (1.44, -1.81, -1.49, 1.16, .43),
        "taxi": (1.48, -1.77, -1.05, 1.35, .48),
        "crossover": (1.72, -2.18, -1.78, 1.33, .61),
        "pickup": (1.83, -.35, -.32, 1.55, 1.11),
        "courier": (2.04, .25, .25, 2.14, 1.62),
        "shuttle": (2.53, -l, -l, l, l-.21),
    }[kind]
    lower = w - .045
    upper = w - (.07 if tall else .155)
    for s in (-1, 1):
        quad(m, [(s*lower, top, back), (s*lower, top, nose), (s*upper, roof, front),
                 (s*upper, roof, rear)], (s, 0, 0), "glass")
        count = 6 if kind == "shuttle" else (1 if kind in ("pickup", "courier") else 2)
        for i in range(count+1):
            a = back + (nose-back)*i/count
            b = rear + (front-rear)*i/count
            rod(m, (s*lower, top, a), (s*upper, roof, b), .083, "dark")
        box((s*w, top+.08, nose-.25), (.18, .10, .16), "metal")
        box((s*w, top-.08, front-.62), (.033, .045, .19), "metal")
    for s, a, b in [(1, nose, front), (-1, back, rear)]:
        quad(m, [(-lower, top, a), (lower, top, a), (upper, roof, b), (-upper, roof, b)],
             (0, 0, s), "glass")
    box((0, roof, (rear+front)/2), (upper*2+.1, .095, front-rear+.11), paint)
    if kind == "hatch":
        box((0, roof+.05, -1.49), (1.45, .06, .37), "dark")
        box((0, roof+.055, -.32), (1.18, .023, .98), "glass")
    elif kind == "taxi":
        box((0, roof+.15, -.25), (.64, .21, .26), "dark")
        box((0, roof+.16, -.25), (.52, .12, .28), "marble")
        for s in (-1, 1):
            for i in range(12):
                box((s*w, .77+.09*(i%2), -.99+i*.18), (.02, .09, .18), "dark")
    elif kind == "crossover":
        for s in (-1, 1):
            box((s*.65, roof+.09, -.61), (.07, .09, 2.14), "metal")
            box((s*w, .32, 0), (.10, .15, 2.02), "dark")
        box((0, roof+.056, -.53), (1.08, .02, 1.28), "glass")
    elif kind == "pickup":
        box((0, top+.022, -1.47), (1.74, .05, 2.13), "dark")
        for s in (-1, 1):
            box((s*(w-.06), top+.15, -1.47), (.12, .30, 2.23), paint)
            box((s*.21, top+.09, -1.45), (.05, .08, 1.85), "metal")
        box((0, top+.15, -l+.05), (width, .30, .1), paint)
    elif kind == "courier":
        box((0, 1.74, -1.115), (width, 1.22, 2.79), "plaster")
        box((0, 2.36, -1.115), (width+.04, .10, 2.83), "marble")
        for s in (-1, 1):
            box((s*w, 1.59, -1.12), (.04, .34, 2.72), "tile")
            box((s*w, 1.88, -1.12), (.04, .11, 2.72), "slate")
        box((0, 1.64, -l), (.04, 1.41, .05), "metal")
    else:
        box((0, roof+.13, -.68), (1.45, .19, 2.20), "concrete")
        box((0, 2.32, l-.04), (1.76, .28, .22), "dark")
        box((0, 2.32, l+.08), (.90, .11, .03), "thatch")
        for s in (-1, 1):
            box((s*w, 1.0, 0), (.035, .18, length), "tile")
        box((-w, 1.29, 1.01), (.10, 2.07, .99), "dark")
        for z in (.78, 1.24):
            box((-w-.055, 1.36, z), (.025, 1.75, .39), "glass")
    return m


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
    collection = bpy.data.collections[COLLECTION]
    atlas = collection.objects["information-reference-cafe"].data.materials[0]
    for i, kind in enumerate(FLEET):
        name = "information-vehicle-" + kind
        if bpy.data.objects.get(name):
            raise FileExistsError(name)
        obj = build_object(make(kind), name, (i * 5, -36, 0), atlas)
        for owner in list(obj.users_collection):
            owner.objects.unlink(obj)
        collection.objects.link(obj)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    main()
