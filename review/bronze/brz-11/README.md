# BRZ-11 Late Bronze communal enclosure

One eligible settlement can gain a larger oval enclosure from year 1700
through year 1999. It has a low stone-and-earth bank, a broad entrance,
and a roughly 20 × 16 m shared clearing. A footpath connects it to a
settlement court. The bank uses the same stone geometry as Bronze paddocks
at a larger scale, and the clearing and approach follow the submitted terrain.

The planner reserves the enclosure and approach after ordinary paddocks,
harvest stations, workshops, and herds are placed. It checks roads, houses,
forest, crops, bank footprints, livestock corridors and water. If a complete
dry boundary and connected court cannot fit, the island receives no enclosure.

## Matched views

All three pairs use seed 8 at year 1990. BRZ-10 is on the left and BRZ-11 is on the
right.

- [Settlement, paddock, and communal approach](settlement-before-after.jpg)
- [Overhead view of the enclosure](overhead-before-after.jpg)
- [Entrance and shared court](entrance-before-after.jpg)
- [All three views in the installed Timeline](timeline-enclosure.jpg)

## Explore in the installed Timeline

From the repository root, run this command to open the saved entrance view.

```sh
EVOLVING_DEV=1 EVOLVING_NEO01=0 \
  EVOLVING_NEO01_VIEW="$PWD/review/bronze/brz-11/views/entrance.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

Use `overhead.json` for a view of the whole boundary, or `settlement.json` for
the approach and its source court.

## Repeat the checks

```sh
./Scripts/verify.sh
build/bin/civheadless bronzecommunalcheck build/brz-11
build/bin/civheadless bronzeenclosurecheck build/brz-11-paddocks
build/bin/civheadless bronzeherdmotioncheck build/brz-11-herds
./Scripts/install.sh
```

The checker reads the submitted bank and ground triangles to verify terrain
support, dry clearance, and connection through the open entrance to the
interior court. It checks a suitable flat fixture and flooded, steep, occupied
and out-of-era fixtures, then exercises the late-year boundaries in the
native renderer.

Seed 8 produced one enclosure at years 1700, 1990 and 1999, and none at 1699
or 2000. Seeds 1 and 10 also produced one enclosure each at year 1990. The
seed-8 year-1990 build submitted 1,880 bank triangles and 248 ground
triangles, and reproduced the submitted geometry exactly after a rebuild.

The ordinary paddock and herd-motion regressions passed. The city, river,
and submitted terrain hashes matched BRZ-10 at seed 8/year 1990 and seed
1/year 2336. Build, verify, and install passed. The installed saver
presented frames at year 1990, Player rendered year 1990, and Timeline
navigation and all three installed views passed.
