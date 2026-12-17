"""Industrial dray and articulated cob. Metres, +Z forward, axle along X."""
from pathlib import Path
import math
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from author_industrial_train import drum
from author_neolithic_livestock import ellipsoid, tube
from build_buildings import MB
from build_industrial_reference import COLLECTION, SOURCE
from build_variants import build_object


def horse():
    m = MB()
    ellipsoid(m, (0, 1.22, 0), (.345, .393, .878), 'planks')
    ellipsoid(m, (0, 1.30, -.54), (.35, .38, .424), 'planks')
    ellipsoid(m, (0, 1.26, .50), (.318, .405, .35), 'planks')
    tube(m, [(0, 1.28, .42), (0, 1.61, .62), (0, 1.90, .84)],
         [.315, .242, .148], 'planks', 12)
    tube(m, [(0, 1.53, .21), (0, 1.83, .54), (0, 2.03, .805)],
         [.095, .092, .076], 'dark')
    tube(m, [(0, 1.49, -.84), (0, 1.23, -1.02), (0, .69, -1.09), (0, .42, -1.16)],
         [.08, .084, .115, .043], 'dark')
    ellipsoid(m, (0, 1.86, .939), (.166, .208, .209), 'planks')
    tube(m, [(0, 1.92, .98), (0, 1.78, 1.15), (0, 1.602, 1.294)],
         [.15, .137, .112], 'planks')
    ellipsoid(m, (0, 1.60, 1.30), (.122, .113, .126), 'door')
    tube(m, [(0, 1.712, 1.213), (0, 1.671, 1.248)], [.139, .136], 'dark')
    # Leather collar and girth with brass mounts and cheek straps.
    tube(m, [(0, 1.23, .48), (0, 1.19, .57)], [.423, .412], 'door', 16)
    tube(m, [(0, 1.22, -.09), (0, 1.22, -.015)], [.403, .405], 'dark', 16)
    for s in (-1, 1):
        tube(m, [(s*.082, 1.99, .879), (s*.11, 2.12, .899), (s*.134, 2.199, .92)],
             [.054, .043, .006], 'planks')
        ellipsoid(m, (s*.153, 1.909, 1.013), (.024, .027, .033), 'dark')
        ellipsoid(m, (s*.08, 1.618, 1.39), (.023, .016, .021), 'dark')
        tube(m, [(s*.11, 2.01, .87), (s*.172, 1.85, .969), (s*.123, 1.69, 1.241)],
             [.026, .024, .019], 'door')
        tube(m, [(s*.398, 1.27, .52), (s*.39, 1.12, -.26), (s*.357, 1.20, -.74)],
             [.042, .041, .052], 'door')
        ellipsoid(m, (s*.408, 1.21, .53), (.047, .064, .064), 'thatch')
    return m


def parts():
    # Limb segments are normalized from the joint at Y=0 to the next at Y=-1.
    upper, lower, hoof = MB(), MB(), MB()
    tube(upper, [(0, 0, 0), (0, -.39, 0), (0, -1, 0)], [.154, .127, .076], 'planks')
    tube(lower, [(0, .04, 0), (0, -.62, 0), (0, -1, 0)], [.081, .057, .075], 'door')
    ellipsoid(hoof, (0, .133, 0), (.092, .09, .10), 'daub')
    drum(hoof, (0, .046, .023), 1, .092, .104, 'dark', 12)
    wheel = MB()
    for i in range(32):
        def point(j):
            a = j * math.tau / 32
            return (0, .468*math.cos(a), .468*math.sin(a))
        tube(wheel, [point(i), point(i+1)], [.032, .032], 'metal')
    for i in range(12):
        a = i * math.tau / 12
        tube(wheel, [(0, 0, 0), (0, .46*math.cos(a), .46*math.sin(a))], [.034, .024], 'oak')
    drum(wheel, (0, 0, 0), 0, .18, .102, 'metal')
    cart = MB()
    drum(cart, (0, .5, 0), 0, 1.60, .069, 'dark')
    cart.box((0, .69, 0), (1.19, .125, 1.84), 'oak')
    for s in (-1, 1):
        cart.box((s*.435, .58, 0), (.115, .155, 1.74), 'door')
        for y in (.829, 1.011):
            cart.box((s*.565, y, 0), (.065, .145, 1.84), 'planks')
            cart.box((0, y, s*.891), (1.10, .145, .055), 'planks')
        for z in (-.805, 0, .805):
            cart.box((s*.611, .915, z), (.047, .467, .058), 'metal')
        for z in (-.40, .40):
            cart.box((s*.255, 1.046, z), (.485, .59, .748), 'planks')
            for dz in (-.259, .259):
                cart.box((s*.255, 1.05, z+dz), (.498, .603, .051), 'oak')
    shaft = MB()
    shaft.box((0, 0, 0), (.076, .082, 1), 'oak')
    return dict(horse=horse(), upper=upper, lower=lower, hoof=hoof, dray=cart, wheel=wheel, shaft=shaft)


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
    collection = bpy.data.collections[COLLECTION]
    atlas = collection.objects["industrial-reference-mill-street"].data.materials[0]
    for i, (name, mesh) in enumerate(parts().items()):
        key = "industrial-cart-" + name
        if existing := bpy.data.objects.get(key):
            bpy.data.objects.remove(existing, do_unlink=True)
        obj = build_object(mesh, key, (121 + i*2, 0, 0), atlas)
        for owner in list(obj.users_collection):
            owner.objects.unlink(obj)
        collection.objects.link(obj)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    main()
