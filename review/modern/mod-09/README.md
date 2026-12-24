# MOD-09 · Moving road traffic

Seed 7, year 7410. Each matched pair shows the previous build at be9dee2 on the left and MOD-09 on the right. The saved cameras use the same hour, weather and animation time in both builds.

| Scene | Matched pair | Saved view |
|---|---|---|
| Lorry on a raised crossing | [Bridge](bridge.jpg) | [19.4 seconds](views/bridge.json) |
| Saloon turning with the road | [Bend](bend.jpg) | [12.2 seconds](views/bend.json) |
| Estate crossing a town junction | [Junction](junction.jpg) | [6.2 seconds](views/junction.json) |

[The bridge at 18.4, 19.4 and 20.4 seconds](travel.jpg)

## Replay

From the repository root, open the installed Timeline at the bridge. Add `EVOLVING_PLAY_REVIEW=1` before the executable to run the animation clock.

```sh
view="$PWD/review/modern/mod-09/views/bridge.json"
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$view" "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
EVOLVING_DEV=1 EVOLVING_MOD09_CHECK=1 build/bin/civheadless riverreview "$view" build/mod-09 --no-ids
```

## What changed

The saloon, estate and lorry share the parked models. Moving instances use separate Metal batches, including the shadow pass. The planner reads the asphalt triangles, fits the chassis to the four wheel contacts and samples each interval at quarter steps. Paint inlaid into town streets carries the same grade. Inter-town roads top out at 4.68 m, below the 5 m threshold for centre dashes. The old full-width marking plates are omitted in Modern. Verge lights use the MOD-07 street standard.

Each journey runs along one supported stretch at about 5 m/s. Departures are staggered to reserve shared space on bends, intersections and narrow bridges. A rejected departure is delayed or omitted. A car can enter or leave at a route endpoint. This pass does not simulate persistent town-to-town journeys or turns from one street onto another. The minibus and passengers belong to MOD-10. Background pedestrian scale remains MOD-17.

## Checks

The headless test reads the moving instance buffers after drawing, checks wheel and body support against indexed road surfaces, checks river crossings against deck intervals and water height, and measures vehicle separation between ticks over the entire repeat period. A perpendicular crossing fixture forces simultaneous arrivals across the clock wrap. Both vehicles must get through on separate reservations.

Year 7800, sampled at 4 seconds for the submitted vehicle count. The other measurements cover the routes and schedule.

| Seed | Lanes | Trips | Delayed | Drawn | Samples | Over water | Max tyre error (mm) | Min centre spacing (m) |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 47 | 49 | 2 | 8 | 7533 | 282 | 42.71 | 29.046 |
| 2 | 50 | 51 | 4 | 15 | 6684 | 153 | 44.74 | 7.954 |
| 3 | 50 | 53 | 1 | 10 | 8036 | 226 | 40.6 | 8.523 |
| 4 | 49 | 53 | 6 | 7 | 7996 | 0 | 44.02 | 8.084 |
| 5 | 60 | 62 | 9 | 19 | 9899 | 489 | 43.51 | 7.274 |
| 6 | 53 | 54 | 7 | 12 | 7144 | 193 | 44.52 | 9.441 |
| 7 | 44 | 45 | 5 | 17 | 6260 | 0 | 44.76 | 8.549 |
| 8 | 42 | 47 | 2 | 12 | 7408 | 96 | 42.9 | 8.0 |
| 9 | 51 | 54 | 2 | 7 | 7938 | 81 | 40.1 | 8.756 |
| 10 | 61 | 68 | 9 | 17 | 9499 | 0 | 38.7 | 7.32 |
| 11 | 56 | 60 | 5 | 16 | 8882 | 105 | 42.84 | 7.098 |

## Installed review

[Bridge](installed-bridge.jpg) · [Bend](installed-bend.jpg) · [Junction](installed-junction.jpg) · [Live sequence](motion.jpg)

In the 55-frame Timeline sequence the lorry crosses from left to right, then a car takes the bridge in the opposite direction. The reference scene at year 7410 scheduled 46 trips with four delays and 7.094 m minimum centre separation. Repeated development and release renders matched at all three saved cameras.

All eleven year-7800 runs passed across 87,279 positions, including 1,625 over water. The scheduler delayed 52 of 596 trips. Minimum centre separation was 7.098 m against a 6.5 m requirement. Maximum tyre error was 44.76 mm.

Build, verify and install passed. MOD-03 through MOD-08 passed the reference checks, including 89 entrances. Player launched on Metal. The installed saver presented 50 frames in a 1.5-second smoke test in the existing Industrial world. Sustained Modern performance remains part of MOD-22.
