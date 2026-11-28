# BRZ-10 Bronze Age herd routes

Sheep, cattle and pigs walk short routes between dry feeding spots. Each
animal has a stable phase. It walks, stops to graze or root, turns, and walks
back. The selected sheep in a suitable paddock walks single file out through
the existing gate and returns through the same opening.

The planner clears each animal's full swept corridor against foundations,
crops, lanes, banks, other animals and the authoritative wet footprint.
An animal without a usable route keeps its accepted BRZ-09 placement. The
movement changes the rendered herd. The simulation economy and history use
the existing models.

## Matched gate views

All three pairs use the same camera, seed 8 and year 1450. BRZ-09 is on the
left and BRZ-10 is on the right.

- [Sheep inside the pen](inside-before-after.jpg)
- [Sheep in the gate](gate-before-after.jpg)
- [Sheep outside the pen](outside-before-after.jpg)

## Watch the installed Timeline

[Normal-speed capture from the installed Timeline](gate-timeline.mp4) shows
the sheep walking out through the stone gate, pausing outside, and turning
back toward the opening. The camera stays at seed 8, year 1450.

From the repository root, run this to watch the normal-speed loop while the
camera and year stay fixed. The crossing can take several seconds to reach
the opening.

```sh
EVOLVING_DEV=1 EVOLVING_NEO01=0 EVOLVING_PLAY_REVIEW=1 \
  EVOLVING_NEO01_VIEW="$PWD/review/bronze/brz-10/views/gate.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

Leave off `EVOLVING_PLAY_REVIEW=1` to inspect the exact gate pose or replay
the [inside](views/inside.json) and [outside](views/outside.json) records.

## Repeat the checks

```sh
./Scripts/verify.sh
build/bin/civheadless bronzeherdmotioncheck build/brz-10
build/bin/civheadless bronzeherdplacementcheck build/brz-10-placement
build/bin/civheadless bronzeenclosurecheck build/brz-10-enclosures
build/bin/civheadless neolithicherds build/brz-10-neolithic
./Scripts/install.sh
```

The motion checker measures both directions through the submitted approach
and gate opening and samples each full route for speed, stationary feeding
and hoof support. It checks swept corridors against submitted meshes, compares
saved animation times with the Metal instances and repeats the saved frame
after a scene rebuild.

| Seed | Year | Walking routes | Gate routes | Pose probes |
|---:|---:|---:|---:|---:|
| 8 | 810 | 35 | 0 | 5,033 |
| 8 | 1450 | 46 | 1 | 6,763 |
| 8 | 1990 | 46 | 1 | 6,763 |
| 1 | 1450 | 44 | 2 | 6,709 |
| 10 | 1450 | 49 | 1 | 7,173 |

The early seed-8 scene has local walking routes. Its paddock group keeps
the gate clear and stays inside. Across the five cases, 220 routes and
32,441 pose probes passed. Seed 8 at year 1450 reproduced the saved gate
frame byte for byte after a rebuild.

The Bronze placement, enclosure, harvest and workshop regressions and the
Neolithic herd check passed. City, river and submitted terrain hashes matched
BRZ-09 at seed 8/year 1450 and seed 1/year 2336. Build, verify and install
passed. The installed saver and Player rendered year 1450, and Timeline
navigation and normal-speed gate review passed.
