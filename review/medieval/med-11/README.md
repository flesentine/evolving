# MED-11 · Medieval livestock and cart traffic

Sheep graze, cattle feed, and pigs root on dry ground by the barns. The reused livestock meshes follow deterministic out-and-back routes with feeding and turning poses. The Medieval ox cart now uses a surveyed loading lane. It pulls in, pauses, and backs out. It checks the quay first, then eligible market and farm lanes. In the seed 1 review world it uses the Galebridge quay at all three checked years.

The cart checks its full swept footprint, wheel and hoof support on submitted pavement, and clearance from buildings, workers, fields, and river banks. The island gets at most one cart. A world without a valid loading stretch has none. Through traffic on the old generic Medieval cart paths was removed.

## Matched views

Seed 1, year 4250. The left panel shows MED-10. The right panel shows the same camera, weather, and animation time in MED-11.

| View | Matched render |
|---|---|
| Sheep grazing | [Comparison](sheep.jpg) |
| Cattle feeding | [Comparison](cattle.jpg) |
| Pig rooting | [Comparison](pig.jpg) |
| Galebridge cart | [Comparison](cart.jpg) |

From the repository root, open the exact loading lane and play the animation:

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/medieval/med-11/views/cart.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Reproduce the checks

```sh
./Scripts/verify.sh
build/bin/civheadless medievaltraffic build/med-11-views 1 4250
build/bin/civheadless medievaltraffic build/med-11-early 1 3510
build/bin/civheadless medievaltraffic build/med-11-late 1 4990
```

## Validation

| Seed 1 year | Livestock routes | Poses per route | Cart poses |
|---:|---:|---:|---:|
| 3510 | 29 | 241 | 716 |
| 4250 | 33 | 241 | 716 |
| 4990 | 27 | 241 | 716 |

All three checks passed hoof and wheel support, full cart clearance, blocked and missing lane rejection, and exact submitted pose replay after direct-open and scrub. The first independent check found a brief loss of cart support between samples. The final planner checks the complete swept corridor against pavement and checks wheel and hoof support every 9 mm with 15 mm of reserve. The independent check resamples at 7 mm or finer.

The Medieval worker and gate regressions and the Classical cart and livestock regression passed. Seed 1 determinism output, river mesh hashes, and submitted terrain hashes matched MED-10 at years 4250 and 5010. The full verify script passed world compatibility and transfer, lifecycle, bundle loading, and the three era renders.

The installer updated the saver, Player, and Timeline. Player rendered the Medieval world at year 4250, Timeline navigation passed, and the installed Timeline completed Metal frames for all four saved views. The display was locked during capture, so the gallery uses matched native-renderer stills. The installed saver presented 54 frames in its 1.5-second smoke test.
