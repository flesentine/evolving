# CLA-04 · Classical forums, streets, and blocks

Classical streets follow the submitted terrain triangles and meet inter-settlement roads where the grade allows it. The previous local street surface started 1.4 m above the sampled ground, with kerbs 0.55 m higher. Clipped street sections are kept where they still cover the lane. A shop or house now needs a continuous paved route to a street and a supported doorstep before its plot is accepted. Some plots from CLA-03 are skipped under the new access requirement.

Eligible larger towns get a forum with a paved court, a shaded market edge, and a tiled basilica frontage. Smaller towns can get a simple square. Both need a dry approach and clear space, so the square may sit beside the historical town centre. Legacy civic buildings and aqueducts visible in the small-square view come from the existing layout.

## Matched views

CLA-03 is on the left and CLA-04 is on the right. Each comparison uses the same seed, year, camera, lighting, and animation time.

| View | What to inspect |
|---|---|
| [Civic forum](forum.jpg) | The approach from the street, the open square and the market edge in front of the basilica. |
| [Small square](square.jpg) | The simple paved court and its connection through the town grid. |
| [Shop approach](shop-house-close.jpg) | The threshold and intermediate step from the street. |

The [forum](timeline-forum.jpg) and [small square](timeline-square.jpg) were also captured from the installed Evolving Timeline window.

## Replay

Run the placement and submitted mesh fixture from the repository root.

```sh
build/bin/civheadless classicalforumcheck build/cla-04-fixture
```

Open the installed Timeline at the saved forum view. Substitute `square.json` or `shop-house-close.json` to inspect the other views.

```sh
EVOLVING_DEV=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/classical/cla-04/views/forum.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Validation

The seed-8 fixture checked grades and wet-footprint clearance on submitted paving, inherited home clearance, and walkable connections at the doors and squares. It compared identical submitted paving and building transforms after opening directly and scrubbing from a year with the same settlement count and different populations.

| Year | Supported, dry paving triangles | Connected entrances | Forums | Small squares |
|---|---:|---:|---:|---:|
| 2010 | 20,643 | 57 | 2 | 14 |
| 2750 | 28,192 | 99 | 2 | 17 |
| 3490 | 46,108 | 145 | 3 | 19 |

The three housing forms passed roof, foundation, and deterministic replay checks. Bronze inheritance passed for seeds 1, 8, and 10, including the two exact inherited homes at Beladale in 2010. The CLA-01 reference replay also passed. Seed 8 at year 2010 had zero static river placement violations. The river mesh hash `4cdf3cfb2a9447a3` and submitted terrain hash `5159965847ff5c8d` matched CLA-03. Two isolated Blender exports agreed byte for byte, and the previously exported meshes kept their original bytes.

Build, verify, and install passed on the Mac. The installed saver presented 47 frames in a 1.5-second smoke test. The installed Player rendered year 2010, and Timeline navigation and both saved views passed. Sustained performance measurement is part of CLA-14.
