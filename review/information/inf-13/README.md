# INF-13 · Regional airport

A blue and amber twin-prop shuttle serves a small glazed terminal with a sheltered entrance, rooftop panels, an observation room and a lit strip. The island has at most one airfield. The aircraft lands, pauses on the centreline for four seconds, accelerates, climbs, banks and returns on a repeating 71-second circuit. This is a stylized local flight. The animation does not model passenger boarding, taxiways or flights between islands.

## Watch the approach

Run from the repository root. The installed Timeline starts on final approach at seed 5, year 8610. Leave the camera in place for about 18 seconds to see the landing and departure.

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 \
EVOLVING_REVIEW_VIEW="$PWD/review/information/inf-13/views/live.json" \
"$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

For fixed views, omit EVOLVING_PLAY_REVIEW and substitute any file in [views](views).

## Matched gallery

Each pair shows INF-12 (1c5304e) on the left and INF-13 on the right at the same camera, hour, weather and animation time.

[Terminal](terminal.jpg) · [Takeoff](takeoff.jpg) · [Banked turn](circuit.jpg) · [Dusk](dusk.jpg) · [Overhead](overhead.jpg)

## Geometry and replay

The runway is 106 × 12 m, with an adjoining 8 × 24 m apron. The planner uses the Modern strip and terrain shoulder construction after Information Age streets, rail, promenade and ferry reservations. The additional tower mask excludes high-rise footprints even on the upper part of the circuit. Search order is deterministic. If no site qualifies the airport is omitted.

```sh
EVOLVING_DEV=1 EVOLVING_INF13_CHECK=1 build/bin/civheadless riverreview \
  review/information/inf-13/views/terminal.json build/inf-13 --no-ids
```

Use EVOLVING_INF13_CHECK=matrix to allow omissions and check for leftover geometry. The required-presence check compares the submitted instances to replay, checks the apron building, 26 edge lamps, ground seams and wheel contacts, and samples 1,201 poses for clearance and continuity. A blocked-strip fixture and a tower placed inside a banked turn must both fail clearance. These are visual geometry checks for a fictional island.

## Development matrix

| Island seed | Year 8610 | Year 9300 | Year 9990 |
|---|---|---|---|
| 1 | Present | Same site | Same site |
| 3 | Present | Same site | Same site |
| 5 | Present | Omitted | Same site as 8610 |
| 10 | Present | Omitted | Omitted |
| 2, 4, 6, 7, 8, 9, 11 | Omitted | Untested | Untested |

The airport is a visual placement recalculated from each layout. It has no persistent land reservation between simulation years. It can disappear and reappear. Each accepted site submitted 202 parts and 1,056 shoulder triangles. The peak displacement above the strip was 38.04 m.

Seed 3 exposed a validation error during development. The original check applied the clearance for buildings to paving, fields and rail. The revised check keeps those surfaces in the ground and low-flight tests and uses actual building footprints for overhead clearance. The original seed 3 circuit passed, and inserting a tower into the turn still caused rejection.

## Installed Timeline

One uninterrupted playback shows [landing roll](installed-start.jpg), [stop beside the terminal](installed-middle.jpg) and [departure](installed-end.jpg). These are window captures. They do not measure frame rate.

[Terminal](installed-terminal.jpg) · [Takeoff](installed-takeoff.jpg) · [Banked turn](installed-circuit.jpg) · [Dusk](installed-dusk.jpg) · [Overhead](installed-overhead.jpg)

The five matched comparisons and installed views were inspected. The apron has a sheltered airside entrance. There is no connecting landside road in this pass.

The release executable matched the development coordinates across all 11 seeds. The INF-03 through INF-12 checks ran alongside the airport check. Seed 5 at 8610 repeated its geometry, river mesh and terrain hashes. The INF-01 reference, MOD-04 shops, MOD-11 rail, MOD-12 port, MOD-13 airport and MOD-21 transition checks passed.

Scripts/verify.sh rebuilt the apps and verified the saver. Scripts/install.sh installed matching bundles for the saver, Companion, Player and Timeline. Timeline navigation passed and Player initialized Metal on the M3 Pro.
