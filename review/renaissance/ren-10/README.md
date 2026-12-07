# REN-10 · Yards, gardens, and animals

Seed 1 at year 5750. Comparison views use the same camera, weather, hour and animation time. REN-09 appears on the left.

| View | What to look for |
|---|---|
| [Backyard](yard.jpg) | A kitchen garden with a rear rail fence with a side path to the street. A worker and a hen use separate lanes. |
| [Town edge](pasture.jpg) | Sheep and cattle use dry ground beyond the houses and fields. |

Installed Timeline screenshots are available for the [backyard](installed-yard.jpg) and [pasture](installed-pasture.jpg).

Yards are fitted behind eligible merchants' homes and courtyard houses. The planner omits sites where the beds, worn ground or side access would cross an existing footprint. Hens use three procedural poses. Sheep and cattle reuse the existing livestock meshes and grazing cycles.

The release build produced three inhabited yards and 58 pasture routes in this fixture. The check verified submitted yard surfaces and fence and plant instances, dry street connections, worker and hen clearance, supported hooves, and exact direct-open and scrub draw transforms. REN-09 work-loop checks passed. The seed 1 city, terrain and river hashes matched the baseline.

Build, verification and installation passed. The installed saver presented 47 frames in its 1.5-second smoke test. The installed Player rendered, and the installed Timeline rendered both saved views and passed its navigation check.

From the repository root, open the installed Timeline at the saved backyard, with animation playing. Use `pasture.json` for the town edge.

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/renaissance/ren-10/views/yard.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

The headless check opens the same scene directly and via scrubbing.

```sh
build/bin/civheadless renaissanceyardcheck build/ren-10-check 1 5750
```
