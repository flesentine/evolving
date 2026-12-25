# INF-09 · Information Age street traffic

Seed 7, year 8610 at 11:00. The left side of each comparison is INF-08 (63f35a0). The right side uses the same saved view and animation time with local traffic enabled.

- [Approaching the crossing](approach.jpg) · [Waiting on red](red.jpg) · [Moving on green](green.jpg)
- [Entering the bend](enter.jpg) · [Halfway round](turn.jpg) · [Leaving the bend](exit.jpg) · [Neighbourhood](town.jpg)

## How it works

The planner uses the six INF-08 meshes. It checks the two edges of each tyre against the submitted asphalt and painted road triangles. A bumper or mirror may overhang the verge. Body clearance includes buildings, trees, road furniture, parking bays, other local journeys, water and banks. A turn must fit a complete quarter circle with a straight approach and exit. Each local route gets a separate corridor.

The signal clock reads the same phase and bias supplied to the lens material. Trips approach at 5 m/s and brake over 2 m to a point 4 m before the crossing centre. Each scheduled arrival falls in the red interval. The car waits through amber and accelerates from rest on green. The schedule is computed from the animation clock, so a saved time needs no simulation warm-up.

These are short, repeating visual journeys. Vehicles appear and disappear at route endpoints. Existing inter-town traffic and the simulation economy are unchanged. A street with insufficient room for a trip receives no new traffic.

## Replay

From the project root, replace red with any of the seven view names.

```sh
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/information/inf-09/views/red.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"

EVOLVING_DEV=1 EVOLVING_INF09_CHECK=1 build/bin/civheadless riverreview \
  review/information/inf-09/views/red.json build/inf-09 --no-ids
```

The check compares submitted instance transforms with direct replay. It samples mesh tyre vertices every 12.5 cm, checks turn headings independently of road pitch and verifies braking clearance, waiting and departure. It also checks the seven signal offsets at 60 Hz for ten minutes of animation time.

## Release checks

All 11 release seeds passed at year 8610. The development and release runs matched on reported trip positions, headings, schedules, parked vehicles, crossings, signals, cycle lanes, towers and pedestrian links. Across 308 trips the largest tyre error remained below the moving traffic limit of 45 mm. Seed 8 had no qualifying controlled approach. The planner left those crossings free. The 16-turn cap limits the number of local routes per island.

| Seed | Signal trips | Turns | Straight trips | Worst tyre error (mm) |
|---:|---:|---:|---:|---:|
| 1 | 3 | 16 | 15 | 34.157 |
| 2 | 6 | 16 | 7 | 43.999 |
| 3 | 1 | 16 | 12 | 31.732 |
| 4 | 3 | 16 | 4 | 39.728 |
| 5 | 5 | 16 | 7 | 38.018 |
| 6 | 2 | 16 | 10 | 28.903 |
| 7 | 3 | 16 | 12 | 36.681 |
| 8 | 0 | 16 | 3 | 41.978 |
| 9 | 2 | 16 | 11 | 37.851 |
| 10 | 2 | 16 | 7 | 29.357 |
| 11 | 1 | 16 | 16 | 18.118 |

Seed 7 also passed development checks at years 9300 and 9990. The first had 30 journeys and the second had 29. The year 8610 scene used all six models.

## Installed Timeline

- [Approach](installed-approach.jpg) · [Red](installed-red.jpg) · [Green](installed-green.jpg)
- [Entry](installed-enter.jpg) · [Turn](installed-turn.jpg) · [Exit](installed-exit.jpg) · [Neighbourhood](installed-town.jpg)

All seven installed window captures were inspected. The hatchback stops before the zebra, advances on green and follows the curved path at the separate turn site. An earlier candidate beneath a tower was excluded after adding the fallback building reservations to the route test.

The build, saver verification and installation passed. All installed bundles matched the build. Native Timeline navigation and Player Metal startup passed on the M3 Pro. Seed 7 year 8610 determinism passed, as did the Harimfell café, Modern shops, Modern traffic and Modern transition checks. Performance sign-off remains part of INF-22.
