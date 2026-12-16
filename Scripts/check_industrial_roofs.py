"""Check the actual indexed CIVM roof seams in metres, including inherited homes."""
import json
import struct
import sys
from collections import Counter
from pathlib import Path


def seam_errors(folder, entry):
    spec = entry["spec"]
    industrial = entry["era"] == "industrial"
    width, depth = spec["width"], spec["depth"]
    level = (0.8 if industrial else 1.1) + spec["floor_h"] * spec["storeys"]
    rise = spec["roof_h"] * (0.9 if industrial else 0.8)
    fraction = 0.62 if industrial else 0.70
    data = (folder / (entry["name"] + ".civmesh")).read_bytes()
    magic, version, count, indices = struct.unpack_from("<4sIII", data)
    if (magic, version, indices) != (b"CIVM", 1, entry["triangles"] * 3):
        raise ValueError(entry["name"])

    # Quantize in millimetres so the float32 export and design coordinates agree.
    def key(point):
        return tuple(round(v * 1000) for v in point)

    corners = [key((x * width * fraction / 2, level + rise, z * depth * fraction / 2))
               for x, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    vertices = [key(struct.unpack_from("<3f", data, 40 + i * 32)) for i in range(count)]
    sides = Counter()
    for tri in struct.iter_unpack("<III", data[40 + count * 32:]):
        a, b, c = [vertices[i] for i in tri]
        for p, q, other in ((a, b, c), (b, c, a), (c, a, b)):
            if p in corners and q in corners and other[1] != p[1]:
                sides[frozenset((p, q)), other[1] > p[1]] += 1
    return sum(sides[frozenset((corners[i - 1], corners[i])), above] != 1
               for i in range(4) for above in (True, False))


if __name__ == "__main__":
    folder = Path(sys.argv[1] if len(sys.argv) > 1 else "Assets/Buildings/variants")
    roofs = [row for row in json.loads((folder / "manifest.json").read_text())
             if row["era"] in ("industrial", "renaissance") and row["spec"]["roof"] == "mansard"]
    failed = [row["name"] for row in roofs if seam_errors(folder, row)]
    print(f"{len(roofs)} mansards, {len(failed)} failed", *failed)
    sys.exit(1 if failed or not roofs else 0)
