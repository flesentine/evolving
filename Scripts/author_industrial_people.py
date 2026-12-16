"""Wharf workwear and goods. Metres, +Z forward, wheels turn around X."""
from pathlib import Path
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from author_industrial_train import drum
from author_neolithic_people import head, profile
from build_buildings import MB
from build_industrial_reference import COLLECTION, SOURCE
from build_variants import build_object


def models():
    coat = MB()
    profile(coat, [(-.09, 0, 0), (-.09, .19, .14), (.10, .17, .13),
                   (.38, .224, .14), (.45, .18, .108), (.48, 0, 0)], 'slate', 12)
    coat.box((0, .31, .126), (.09, .26, .028), 'plaster')
    for s in (-1, 1):
        coat.box((s*.068, .30, .129), (.046, .25, .036), 'dark')
    for y in (.02, .10, .18):
        coat.box((0, y, .139), (.019, .019, .018), 'oak')
    cap = head()
    profile(cap, [(.168, 0, 0), (.168, .107, .102), (.222, .12, .124),
                  (.261, .075, .073), (.27, 0, 0)], 'dark', 12)
    cap.box((0, .171, .11), (.18, .018, .094), 'slate')

    sack = MB()
    profile(sack, [(0, 0, 0), (0, .165, .122), (.09, .224, .172),
                   (.21, .219, .16), (.32, .197, .134), (.414, .098, .069),
                   (.44, .045, .039), (.51, .131, .078), (.52, 0, 0)], 'thatch', 12)
    # A gathered, off-centre neck with an uneven folded cloth edge.
    sack.v = [(x + max(0, y-.26)*.22, y + (z*.39 if y > .49 else 0), z)
              for x, y, z in sack.v]
    drum(sack, (.04, .44, 0), 1, .026, .066, 'oak')
    sack.box((.096, .402, .046), (.017, .091, .017), 'oak')
    barrel = MB()
    drum(barrel, (0, 0, 0), 0, .62, .356, 'planks', 32)
    for s in (-1, 1):
        drum(barrel, (s*.252, 0, 0), 0, .055, .38, 'metal', 32)
        drum(barrel, (s*.31, 0, 0), 0, .022, .308, 'oak', 24)
        drum(barrel, (s*.326, .195, 0), 0, .018, .04, 'dark')
    trolley = MB()
    trolley.box((0, .321, 0), (.57, .095, .88), 'oak')
    for s in (-1, 1):
        trolley.box((s*.245, .635, -.40), (.05, .69, .05), 'metal')
        trolley.box((s*.245, .97, -.48), (.056, .06, .25), 'oak')
        trolley.box((0, .18, s*.29), (.72, .054, .054), 'metal')
        trolley.box((s*.19, .24, 0), (.06, .115, .72), 'dark')
    wheel = MB()
    drum(wheel, (0, 0, 0), 0, .072, .18, 'dark', 24)
    drum(wheel, (0, 0, 0), 0, .08, .139, 'oak', 24)
    wheel.box((0, 0, 0), (.092, .25, .032), 'metal')
    return dict(coat=coat, cap=cap, sack=sack, barrel=barrel, trolley=trolley, wheel=wheel)


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
    collection = bpy.data.collections[COLLECTION]
    atlas = collection.objects["industrial-reference-mill-street"].data.materials[0]
    for i, (key, geometry) in enumerate(models().items()):
        name = 'industrial-worker-' + key
        if existing := bpy.data.objects.get(name):
            bpy.data.objects.remove(existing, do_unlink=True)
        obj = build_object(geometry, name, (110 + i*1.3, 0, 0), atlas)
        for owner in list(obj.users_collection):
            owner.objects.unlink(obj)
        collection.objects.link(obj)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == '__main__':
    main()
