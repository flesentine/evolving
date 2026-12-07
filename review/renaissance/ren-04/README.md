# REN-04 · Squares and old quarters

Seed 1, year 6190, Zorunmere. The left panels show the REN-03 build. The right panels show the REN-04 build with the same seed, camera, hour, weather, and animation time.

| View | What to inspect |
|---|---|
| [Riverside square](square.jpg) | The tiled square follows the terrace and joins the existing town streets. |
| [Old quarter overhead](old-quarter.jpg) | A paved walk leaves the square, crosses the joined streets, and reaches the retained churchyard without crossing the river or the raised road. |

[Installed Timeline screenshot](installed-timeline.jpg)

The planner fits the square and entrances to the submitted terrain, checking buildings, fields, road approaches, banks, and wet ground. It first looks for a square site that can also reach the retained churchyard. A square can still serve the street when the churchyard has no clear route. Sites without a supported street connection omit the square.

The final headless renderer verified four linked squares at seed 1, year 6190, three at seed 1, year 5010, and one at seed 3, year 6190. Each fixture reproduced the same submitted street and paving buffers when opened directly or reached by scrubbing. At seed 8, year 5750, the planner placed two squares with street access. The churchyard-link check reported no qualifying walk at that fixture. The REN-01 print shop and inherited manor and the REN-03 house clearance check passed again.

Build, verification, and installation passed. The installed Timeline rendered both saved views and passed its navigation test. The installed Player rendered year 5010, and the saver presented 46 frames in its 1.5-second host smoke test. Seed 1 terrain and river mesh hashes matched REN-03 at years 5010 and 6190.

Reproduce the submitted-mesh check and open the saved overhead view from the repository root.

```sh
build/bin/civheadless renaissancesquarecheck build/ren-04-check 1 6190

EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/renaissance/ren-04/views/old-quarter.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```
