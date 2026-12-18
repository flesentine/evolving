"""Build three pairs of Modern shopfronts in metres, facing +Z."""
from pathlib import Path
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_buildings import MB, uv
from build_modern_reference import COLLECTION, SOURCE
from build_variants import build_object


# Hand-lettered fascia signs. Each octal digit encodes one three-pixel row.
GLYPHS = dict(A="25755", B="65656", C="34443", E="74647", F="74644",
              H="55755", I="72227", K="55655", M="57755", N="57775",
              O="25552", R="65655", S="34216", T="72222", W="55575")


def sign(mesh, x, label, colour):
    mesh.box((x, 2.72, 2.72), (3.94, .65, .24), colour)
    for i, letter in enumerate(label):
        for row, bits in enumerate(GLYPHS[letter]):
            for col in range(3):
                if not int(bits) & (4 >> col):
                    continue
                u = x + ((i - (len(label) - 1) / 2) * 4 + col - 1) * .103
                y = 2.72 + (2 - row) * .103
                points = [(u + a * .052, y + b * .052, 2.85)
                          for a, b in [(-1, -1), (1, -1), (1, 1), (-1, 1)]]
                mesh.quad_out(*points, (0, 0, 1), *([uv("plaster", .5, .5)] * 4))


def pair(left, right, wall, roof):
    m = MB()
    box = m.box
    box((0, -.8, .8), (8.5, 1.6, 7.2), "stone")
    box((0, .02, 3.49), (8.5, .04, 1.82), "concrete")
    box((0, 2.9, 0), (8, 5.8, 5.2), wall)
    if roof == "tile":
        m.hip_roof(8, 5.2, 5.8, 1.65, .22, roof)
    else:
        m.gable_roof(8, 5.2, 5.8, 1.8, .22, roof, wall)
    box((0, 5.73, 2.69), (8.4, .14, .21), "plaster")
    box((0, 6.93, -.35), (.66, 2.4, .6), "brick")
    box((0, 8.16, -.35), (.78, .14, .72), "stone")
    for side, label in [(-1, left), (1, right)]:
        x = side * 1.32
        colour = {"BAKER": "oak", "CAFE": "tile", "BOOKS": "slate",
                  "NEWS": "brick", "CHEMIST": "turf", "BARBER": "dark"}[label]
        sign(m, side * 2, label, colour)
        for dx in (-.83, .83):
            u = side * 2 + dx
            box((u, 4.39, 2.63), (1.23, 1.59, .10), "plaster")
            box((u, 4.39, 2.7), (1.04, 1.4, .06), "glass")
            box((u, 4.65, 2.75), (1.07, .08, .05), "plaster")
        box((side * 3, 1.18, 2.66), (1.22, 2.32, .12), colour)
        box((side * 3, 1.43, 2.731), (1.01, 1.63, .04), "glass")
        box((side * 2.62, 1.05, 2.755), (.055, .36, .024), "metal")
        box((x, 1.2, 2.68), (2.35, 2.34, .16), colour)
        box((x, 1.39, 2.78), (2.13, 1.72, .06), "glass")
        if label in ("BAKER", "CAFE"):
            for i in range(9):
                u = x + (i - 4) * .26
                cloth = colour if i % 2 else "plaster"
                box((u, 2.31, 3.18), (.26, .10, 1.0), cloth)
                box((u, 2.21, 3.67), (.26, .18, .05), cloth)
            for i in range(3):
                box((x + (i - 1) * .61, .71, 2.96), (.48, .28, .31),
                    "thatch" if label == "BAKER" else "marble")
        elif label in ("BOOKS", "NEWS"):
            for y in (.61, 1.22):
                box((x, y, 2.92), (2.18, .08, .25), "oak")
                for i in range(7):
                    h = .32 + .05 * (i % 3)
                    box((x + (i - 3) * .28, y + .04 + h/2, 2.93), (.24, h, .14),
                        ("tile", "plaster", "oak", "turf")[i % 4] if label == "BOOKS" else "plaster")
        elif label == "CHEMIST":
            for width, height in [(1.16, .39), (.39, 1.16)]:
                box((x, 1.43, 2.87), (width, height, .09), "plaster")
        else:
            for i in range(9):
                box((x + .77, .86 + i * .15, 2.96), (.23, .15, .27), "tile" if i % 2 else "plaster")
    return m


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
    collection = bpy.data.collections[COLLECTION]
    atlas = collection.objects["modern-reference-high-street"].data.materials[0]
    for index, (kind, mesh) in enumerate([
        ("bakery-cafe", pair("BAKER", "CAFE", "brick", "slate")),
        ("books-news", pair("BOOKS", "NEWS", "plaster", "tile")),
        ("chemist-barber", pair("CHEMIST", "BARBER", "daub", "slate")),
    ]):
        name = "modern-" + kind
        if existing := bpy.data.objects.get(name):
            bpy.data.objects.remove(existing, do_unlink=True)
        obj = build_object(mesh, name, (70 + index * 13, 0, 0), atlas)
        for owner in list(obj.users_collection):
            owner.objects.unlink(obj)
        collection.objects.link(obj)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    main()
