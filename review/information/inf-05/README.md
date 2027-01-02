# INF-05 · Information Age skyline

Six tower forms replace eligible fallback lots after the INF-03 homes and INF-04 shops have reserved their buildings and front paths. The planner favours the least represented form, breaking ties with the seeded lot choice. If no full-size tower and paved entrance fit, the original building stays.

[Blender comparison sheet](contact-sheet.jpg) · [Editable source](../../../Assets/Information/information.blend) · [Initial authoring script](../../../Scripts/author_information_towers.py)

Each pair shows the detailed model followed by its distance version. The models share an entrance facing +Z in runtime coordinates, a foundation extending 1.6 m below the floor and the same bounding box. Height includes rooftop equipment above the floor.

| Form | Height in metres | Detail triangles | Distance triangles |
|---|---:|---:|---:|
| Courts | 32.17 | 708 | 168 |
| Exchange | 45.10 | 576 | 180 |
| Lantern | 29.17 | 408 | 216 |
| Spire | 51.10 | 708 | 228 |
| Terraces | 29.17 | 696 | 216 |
| Twins | 35.17 | 768 | 228 |

Two clean Blender exports matched each other and the runtime files. All 430 previous runtime meshes retained their hashes. Use the [INF-02 exporter](../inf-02/README.md) for edits.

## Native comparisons

Seed 7, year 8610. Each pair uses the same saved camera and time with INF-04 on the left and INF-05 on the right.

- [Skyline](skyline.jpg) · [Distant skyline](distant.jpg) · [Entrance](entrance.jpg)
- [Courts](courts.jpg) · [Exchange](exchange.jpg) · [Lantern](lantern.jpg) · [Spire](spire.jpg) · [Terraces](terraces.jpg) · [Twins](twins.jpg)
- [Near](detail-near.jpg) and [far](detail-far.jpg) frame the same Spire at different distances with adjusted fields of view. Compare the right halves. The change in fine window framing is visible. The renderer switches at 180 m from the camera to each foundation in both the colour and shadow passes.

## Reproduce

Run from the repository root after building and installing. The saved view sets the camera without forcing any tower placement.

```sh
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/information/inf-05/views/skyline.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"

EVOLVING_DEV=1 EVOLVING_INF05_CHECK=1 EVOLVING_INF04_CHECK=1 EVOLVING_INF03_CHECK=1 \
  build/bin/civheadless riverreview review/information/inf-05/views/skyline.json build/inf-05 --no-ids
```

## Checks

The placement check requires all six forms. It checks submitted foundations, the first full-width setback slab, footprint clearance, door lanes, connections to streets and a maximum 2 mm step at each threshold. The draw check verifies indexed bounds, triangle reduction, instance range coverage and actual colour mesh selection.

Seeds 1–11 at year 8610 passed the three combined frontage checks with 119 tower entrances in total. Seed 10 initially lacked Exchange. Searching additional plot offsets without reducing clearance yielded eight towers there. Seed 7 had 19 towers, 79 home entrances and 18 shop and flat entrances. Seed 7 also passed the tower checks at years 9300 and 9990 with 18 towers each.

The release executable reproduced all 119 development tower positions and facing directions. The near view submitted one detailed and 18 distant towers. The far view submitted 19 distant towers. The two skyline views switched from two detailed towers to none. All 11 camera pairs had identical saved view records.

Build, verification, installation and seed 7 year 8610 determinism passed. The Modern shop, Harimfell café and Modern transition checks passed. The installed saver, Player, Companion and Timeline bundles matched the build. Player and Timeline initialized Metal and the Timeline navigation check passed. The comparison images above are native headless renders.

## Installed Timeline — Pass

The installed Timeline bundle matched the build for `1f6289d`. All five windows opened at seed 7, year 8610. Visual comparison against the corresponding native renders confirmed the skyline, stepped profiles, rooftop equipment, glazing and paved doorway. The app adds controls and frames the scene at its own window aspect ratio. The native navigation check passed. Pedestrian scale remains separate work under INF-17.

[Skyline](installed-skyline.jpg) · [Spire](installed-spire.jpg) · [Terraces](installed-terraces.jpg) · [Twins](installed-twins.jpg) · [Entrance](installed-entrance.jpg)
