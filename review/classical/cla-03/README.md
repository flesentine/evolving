# CLA-03 · Classical houses and shops

The normal Classical renderer now fits three new forms to residential, commercial, and port plots. The modest timber-and-plaster house has a low slate roof. The tiled shop-house adapts the Beladale prototype to a narrower street plot and keeps its shaded pottery display. The masonry courtyard house has two tiled wings and an open court reached through a street-facing passage.

The houses fit the ground between existing street ribbons and face back toward the lane. Each foundation is set to the highest submitted terrain sample beneath its footprint. A plot can use a courtyard house only when it is large enough and the full footprint clears nearby structures, roads, fields, banks, and water. A smaller house can fit where a courtyard cannot. The placement skips a plot when no candidate fits. Entrances reserve space toward the lane. Street surfaces and their elevations are part of CLA-04.

[Blender library](../../../Assets/Classical/classical.blend) · [Updated contact sheet](contact-sheet.png)

## Replay

From the repository root, run the submitted mesh and placement fixture.

```sh
build/bin/civheadless classicalhousecheck build/cla-03-fixture
```

Open the installed Timeline at a saved close view. Substitute `shop-house` or `courtyard-house` to inspect the other forms.

```sh
EVOLVING_DEV=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/classical/cla-03/views/timber-house-close.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Matched views

CLA-02 is on the left and CLA-03 is on the right. All six comparisons use saved seed-8 cameras at year 2010. The raised kerbs and legacy aqueduct are visible in the street views. Their geometry is covered by CLA-04 and CLA-06.

| House | Close | Overhead |
|---|---|---|
| Timber-and-plaster | [Comparison](timber-house-close.jpg) | [Comparison](timber-house-overhead.jpg) |
| Tiled shop | [Comparison](shop-house-close.jpg) | [Comparison](shop-house-overhead.jpg) |
| Masonry courtyard | [Comparison](courtyard-house-close.jpg) | [Comparison](courtyard-house-overhead.jpg) |

The fixture passed 1,350 roof probes against uploaded, front-facing triangles. Entrance probes passed for all three models. It found 62 houses at year 2010, 93 at 2750, and 133 at 3490. At each year, all three forms appeared, every footprint passed the ground and placement checks, and the same world inputs produced the same submitted transforms. Bronze inheritance passed across seeds 1, 8, and 10, and the opt-in CLA-01 prototype remained available.

## Mac verification

Build, verify, and install passed. The installed Player rendered year 2010, Timeline navigation passed, and each of the three saved close views completed Metal frames in the installed Timeline. The Mac was locked during installation testing. The gallery uses offscreen frames from the production Metal renderer.

The seed-8, year-2010 river diagnostic checked the submitted Classical houses and reported zero static placement violations. River mesh and submitted terrain hashes matched the CLA-02 build.
