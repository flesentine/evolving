"""Modern street fleet. Dimensions in metres, forward +Z, tyre plane Y=0."""
from math import cos, sin, tau
from pathlib import Path
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_buildings import MB, uv
from build_modern_reference import COLLECTION, SOURCE
from build_variants import build_object


class PaintMesh(MB):
    def box(self, centre, size, island):
        # Sample one swatch. Full atlas tiles put masonry courses on the bonnet.
        start = len(self.f)
        super().box(centre, size, island)
        for _, uvs, _ in self.f[start:]:
            uvs[:] = [uv(island, .36, .46)] * len(uvs)


def quad(m, points, normal, paint):
    m.quad_out(*points, normal, *([uv(paint, .5, .5)] * 4))


def wheel(m, x, z, r, width):
    # Annular tyres leave the bicycle spokes visible.
    inner = r * .82 if not x else r * .56
    for i in range(16):
        a, b = i * tau / 16, (i + 1) * tau / 16

        def point(side, t, radius):
            return (x + side * width / 2, r + radius * cos(t), z + radius * sin(t))

        radial = (0, cos(a), sin(a))
        quad(m, [point(s, t, r) for s, t in [(-1, a), (1, a), (1, b), (-1, b)]], radial, "dark")
        if not x:
            quad(m, [point(s, t, inner) for s, t in [(-1, a), (1, a), (1, b), (-1, b)]],
                 -Vector(radial), "metal")
        for s in [-1, 1]:
            quad(m, [point(s, a, r), point(s, b, r), point(s, b, inner), point(s, a, inner)],
                 (s, 0, 0), "dark")
            if x:
                m.tri_out((x + s * width * .6, r, z), point(s, a, inner), point(s, b, inner),
                          (s, 0, 0), *([uv("concrete", .5, .5)] * 3))


def rod(m, a, b, w, paint):
    a, b = Vector(a), Vector(b)
    v = (b - a).normalized()
    right = v.cross(Vector((1, 0, 0))).normalized()
    up = right.cross(v)
    edges = [right, up, -right, -up]
    for u, n in zip(edges, edges[1:] + edges[:1]):
        quad(m, [p + (u + n * s) * (w / 2) for p, s in [(a, 1), (b, 1), (b, -1), (a, -1)]], u, paint)


def bicycle():
    m = PaintMesh()
    for z in [-.55, .55]:
        wheel(m, 0, z, .335, .055)
        for i in range(6):
            a = tau * i / 12
            d = Vector((0, .29 * cos(a), .29 * sin(a)))
            centre = Vector((0, .335, z))
            rod(m, centre - d, centre + d, .009, "metal")
    rear, crank, seat = (0, .335, -.55), (0, .29, -.09), (0, .88, -.23)
    head = (0, .84, .34)
    for a, b in [(rear, crank), (rear, seat), (crank, seat), (seat, head), (crank, head),
                 (head, (0, .335, .55)), (head, (0, 1.06, .29))]:
        rod(m, a, b, .045, "tile")
    m.box((0, .92, -.23), (.18, .075, .26), "dark")
    m.box((0, 1.06, .29), (.61, .044, .045), "metal")
    m.box((0, .29, -.09), (.32, .045, .08), "dark")
    first = len(m.v)
    rod(m, crank, (.23, 0, -.18), .027, "dark")
    # Cut the kickstand foot flush with the tyre contact plane.
    m.v[first:] = [(x, 0 if y < .03 else y, z) for x, y, z in m.v[first:]]
    return m


def motor(kind, paint, width, length, track, axle, radius):
    m = PaintMesh()
    box = m.box
    w, l = width / 2, length / 2
    for s in [-1, 1]:
        for z in [-axle, axle]:
            wheel(m, s * track, z, radius, .21)
    # Sills between the wheels, with open arches below the belt line.
    belt = radius * 2 + .025
    box((0, .43, 0), (2 * track - .24, .34, length - .12), "dark")
    for lo, hi in [(-l, -axle-radius), (-axle+radius, axle-radius), (axle+radius, l)]:
        box((0, (belt + .29)/2, (hi+lo)/2), (width, belt-.29, hi-lo), paint)
    top = 1.1 if width > 1.8 else .88
    box((0, (belt+top)/2, 0), (width, top-belt, length), paint)
    for s in [-1, 1]:
        box((0, .36, s*l), (width+.025, .12, .11), "metal")
        box((0, .51, s*l), (.46, .13, .04), "plaster")
        box((s*(w-.19), .675, l), (.25, .16, .047), "marble")
        box((s*(w-.18), .67, -l), (.23, .16, .05), "tile")
    for y in [.61, .68, .75]:
        box((0, y, l), (width-.88, .042, .035), "dark")
    if kind in ("saloon", "estate"):
        back = -l+.1 if kind == "estate" else -1.51
        rear = back+.12 if kind == "estate" else -1.03
        roof = 1.48 if kind == "estate" else 1.39
        # Raked windscreen, narrower greenhouse and contrasting pillars.
        for s in [-1, 1]:
            quad(m, [(s*.8, top, back), (s*.8, top, 1.11), (s*.68, roof, .57),
                     (s*.68, roof, rear)], (s, 0, 0), "glass")
            for a, b in [(back, rear), (-.27, -.27), (1.11, .57)]:
                rod(m, (s*.8, top, a), (s*.68, roof, b), .075, paint)
            for z in [-1.03, -.11]:
                box((s*w, .79, z), (.035, .044, .18), "metal")
        for s, a, b in [(1, 1.11, .57), (-1, back, rear)]:
            quad(m, [(-.8, top, a), (.8, top, a), (.68, roof, b), (-.68, roof, b)],
                 (0, 0, s), "glass")
        box((0, roof, (rear+.57)/2), (1.44, .085, .68-rear), "plaster" if kind == "saloon" else paint)
        if kind == "estate":
            for z in [-1.56, -.13]:
                box((0, roof+.08, z), (1.55, .075, .08), "metal")
    else:
        bus = kind == "minibus"
        back = -l if bus else l-1.56
        height = 2.47 if bus else 2.14
        box((0, (top+height)/2, (back+l)/2), (width, height-top, l-back), "plaster")
        box((0, height, (back+l)/2), (width+.05, .13, l-back+.08), paint)
        box((0, 1.62, l), (width-.16, .8, .04), "glass")
        for s in [-1, 1]:
            n = 5 if bus else 1
            step = (l-back)/n
            for i in range(n):
                box((s*w, 1.63, back+(i+.5)*step), (.043, .79, step-.11), "glass")
            box((s*w, 1.13, (back+l)/2), (.048, .12, l-back), paint)
        if bus:
            box((0, 1.67, -l), (width-.22, .82, .04), "glass")
            box((0, 2.24, l), (1.37, .29, .06), "dark")
            for x in [-.43, .43]:
                box((x, 2.24, l+.04), (.16, .13, .03), "thatch")
            # Folding doors between axles, with a recessed dark step.
            box((-w-.032, 1.18, 0), (.024, 1.82, 1.03), "dark")
            for z in [-.25, .25]:
                box((-w-.049, 1.53, z), (.015, .99, .42), "glass")
                box((-w-.049, .72, z), (.015, .51, .42), paint)
            box((-w-.066, .29, 0), (.14, .06, 1.04), "metal")
        else:
            box((0, 1.82, -.83), (width+.04, 1.94, length-1.71), "concrete")
            for s in [-1, 1]:
                box((s*(w+.02), 1.51, -.83), (.04, .32, length-1.7), paint)
                for z in [-l+.08, back-.18]:
                    box((s*(w+.02), 1.83, z), (.06, 1.94, .065), "metal")
    return m


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
    collection = bpy.data.collections[COLLECTION]
    atlas = collection.objects["modern-reference-high-street"].data.materials[0]
    models = {"saloon": motor("saloon", "tile", 1.68, 4.18, .77, 1.28, .31),
              "estate": motor("estate", "slate", 1.68, 4.58, .77, 1.37, .31),
              "minibus": motor("minibus", "tile", 1.94, 5.32, .87, 1.62, .37),
              "lorry": motor("lorry", "turf", 1.87, 5.12, .84, 1.52, .39),
              "bicycle": bicycle()}
    for i, (name, mesh) in enumerate(models.items()):
        key = "modern-" + name
        if existing := bpy.data.objects.get(key):
            bpy.data.objects.remove(existing, do_unlink=True)
        obj = build_object(mesh, key, (i * 4, -20, 0), atlas)
        for owner in list(obj.users_collection):
            owner.objects.unlink(obj)
        collection.objects.link(obj)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    main()
