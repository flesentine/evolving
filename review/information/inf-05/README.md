# INF-05 · Skyline authoring checkpoint

**Pending.** The models are exported but have not been integrated into the renderer. The installed build remains INF-04.

[Blender comparison sheet](contact-sheet.jpg) · [Editable source](../../../Assets/Information/information.blend) · [Initial authoring script](../../../Scripts/author_information_towers.py)

Each pair shows the detailed model followed by its distance version. The models share an entrance facing +Z in runtime coordinates, a foundation extending 1.6 m below the floor and the same bounding box. Height includes rooftop equipment above the floor.

| Form | Height in metres | Detail triangles | Distance triangles |
|---|---:|---:|---:|
| Courts | 32.17 | 696 | 168 |
| Exchange | 45.10 | 564 | 180 |
| Lantern | 29.17 | 408 | 216 |
| Spire | 51.10 | 708 | 228 |
| Terraces | 29.17 | 696 | 216 |
| Twins | 35.17 | 768 | 228 |

Two clean Blender exports matched each other and the runtime files. All 430 previous runtime meshes retained their hashes. Use the [INF-02 exporter](../inf-02/README.md) for edits.

Remaining work includes deterministic placement with terrain, water, street and prior building clearance, distance switching, submitted mesh checks, matched native views, installation and Timeline inspection.
