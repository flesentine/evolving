# IND-03 · Terraces, shops, and villas

The normal Industrial layout can now place brick terrace pairs on worker plots, shops on commercial plots, and villas on larger residential plots. The terrace has two doors and a shared slate ridge. The shop has a broad display window, and the villa has a hipped roof and a sheltered entrance.

Placement uses the existing settlement plots and submitted terrain. It checks the building envelope and door landings against wet ground, streets, rail, fields, and nearby structures. The existing building variant can remain where the authored form does not fit. Connecting the door landings to the street network belongs to IND-04. The opt-in IND-01 scene keeps its own review layout.

The meshes are in [industrial.blend](../../../Assets/Industrial/industrial.blend), with the authoring recipe in [author_industrial_houses.py](../../../Scripts/author_industrial_houses.py). [Blender contact sheet](contact-sheet.jpg)

## Matched views

The left frame shows IND-02. The right frame shows IND-03 at the same seed, year, camera, weather, and animation time. The raised street edges visible in these views are existing Industrial geometry. Street grading and connections belong to IND-04.

| Form | Street | Overhead |
|---|---|---|
| Brick terrace pair | [Comparison](brick-terrace-street.jpg) | [Comparison](brick-terrace-overhead.jpg) |
| Street shop | [Comparison](street-shop-street.jpg) | [Comparison](street-shop-overhead.jpg) |
| Garden villa | [Comparison](garden-villa-street.jpg) | [Comparison](garden-villa-overhead.jpg) |

## Validation

The native renderer checks the indexed roof meshes, foundations on the submitted terrain, and clear building and entrance footprints. The submitted instances below all passed in seed 1.

| Year | Terrace pairs | Shops | Villas |
|---|---:|---:|---:|
| 6210 | 56 | 22 | 1 |
| 6800 | 63 | 22 | 9 |
| 7390 | 59 | 18 | 10 |

The Renaissance transition check passed for the retained mill and for all submitted Industrial building transforms across direct open, scrubbing, and a direct jump. River and submitted terrain hashes matched IND-02 in seed 1 at all three review years. A fresh export from the saved Blender collection matched all four exported Industrial meshes byte for byte.

Build, verification, and installation passed. The installed saver presented 53 frames in 1.5 seconds, and Timeline navigation passed. I inspected the three installed year-6210 views. [Terrace capture](installed-brick-terrace.jpg) · [Shop capture](installed-street-shop.jpg) · [Villa capture](installed-garden-villa.jpg)

## Open a saved view

From the repository root, run the installed Timeline with the desired review record.

```sh
EVOLVING_DEV=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/industrial/ind-03/views/street-shop-street.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```
