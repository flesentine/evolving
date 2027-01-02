# INF-07 · Crossings, signals and cycle lanes

Each comparison uses seed 7, year 8610 and the same saved view in both builds. INF-06 is on the left and INF-07 is on the right.

- [Street level](crossing.jpg) · [Overhead](overhead.jpg) · [Neighbourhood](town.jpg)
- [Cycle lane](lane.jpg) · [Bicycle stencil](cycle.jpg)
- [Red](red.jpg) · [Green](green.jpg) at the same camera and hour with different animation times.

The planner inlays zebra stripes into the actual carriageway. It checks the path across the street and both landings. Where necessary a short kerb extension joins a nearby footway. Both signal posts need clear, dry ground. Their lenses use the existing signal material with a shared deterministic phase per crossing. Vehicle responses remain part of INF-09.

Cycle lanes use clear verges between side streets, keeping the existing asphalt width. A lane needs both ends, an unobstructed 1.6 m strip and a nearby entrance, park or crossing. The bicycle, chevron and white edge stripes split the green surface into separate faces. The planner checks the cut faces before accepting the lane. Where no lane fits, the existing verge remains.

## Reproduce

From the repository root after building and installing, launch the saved view or run the submitted geometry check.

```sh
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/information/inf-07/views/crossing.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"

EVOLVING_DEV=1 EVOLVING_INF07_CHECK=1 build/bin/civheadless riverreview \
  review/information/inf-07/views/crossing.json build/inf-07 --no-ids
```

## Validation

The development run enabled INF-03 through INF-07 together at year 8610. Tests check stripe area and continuity, signal parts and foundations, path obstructions, submitted cycle paint and connections to side streets. Seed 1 exposed a degenerate face from a stencil cut during development. The corrected mesh passed the same check.

| Seed | Crossings | Signal posts | Cycle lanes |
|---:|---:|---:|---:|
| 1 | 9 | 18 | 39 |
| 2 | 14 | 28 | 51 |
| 3 | 2 | 4 | 31 |
| 4 | 12 | 24 | 35 |
| 5 | 8 | 16 | 46 |
| 6 | 10 | 20 | 48 |
| 7 | 10 | 20 | 47 |
| 8 | 9 | 18 | 34 |
| 9 | 12 | 24 | 45 |
| 10 | 6 | 12 | 38 |
| 11 | 9 | 18 | 46 |
| Total | 101 | 202 | 460 |

Seed 7 also passed in years 9300 and 9990, with nine crossings and 18 signal posts in both years and 45 and 46 cycle lanes respectively.

The release run passed all 11 seeds and reproduced the reported crossing centres, signal and cycle lane coordinates, towers, gardens and pedestrian links from development. Build, verification, installation, seed 7 determinism at year 8610, the Modern shop and street checks, the Harimfell café and the Modern transition passed. The four installed bundles matched the build. Player initialized Metal and Timeline navigation passed.

All seven pairs above are native headless renders. Three alternating runs per version with geometry diagnostics disabled gave a median of 6.70 s for INF-06 and 7.01 s for INF-07 (+4.6%) to generate the crossing PNG and view record. These times include process startup and file output. Display timing and sustained frame rate remain part of INF-22.

## Installed Timeline — Pass

The installed bundle matched the build for `3b6b0f3`. All seven windows opened at seed 7, year 8610. Visual inspection confirmed the crossing meets the paths on both sides, the cycle lane meets both side streets, and the bicycle and chevron are legible. The same dusk signal showed red and green at the saved animation times. The native navigation test passed. Timeline includes the app controls and uses the window aspect ratio.

[Crossing](installed-crossing.jpg) · [Overhead](installed-overhead.jpg) · [Neighbourhood](installed-town.jpg) · [Lane](installed-lane.jpg) · [Bicycle stencil](installed-cycle.jpg) · [Red](installed-red.jpg) · [Green](installed-green.jpg)
