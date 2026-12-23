# MOD-11 · Diesel branch lines

A double-ended diesel railcar shuttles between two small stations. Watch for the yellow cab ends, roof grille, paired wheelsets, sheltered benches, platform edge and stairs. The railcar brakes, stays four seconds and departs in reverse. One straight line is fitted per eligible Modern island. This is visual local service. There is no passenger economy, timetable between towns or train boarding animation.

## Gallery

Each pair shows the local MOD-10 build on the left and MOD-11 on the right at the same camera, time and weather. Seed 5 at year 7800 has an 84 m line and a rural terminus. Seed 6 has walking connections to streets at both ends.

[Departure](station.jpg) · [In motion](run.jpg) · [Rural terminus](arrival.jpg) · [Whole route](overhead.jpg) · [Both streets connected](connected.jpg)

## Replay

Run from the repository root. This opens the installed Timeline in motion. Omit EVOLVING_PLAY_REVIEW for the exact still. Substitute any saved [view](views) to change the camera.

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/modern/mod-11/views/connected.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Validation

```sh
EVOLVING_DEV=1 EVOLVING_MOD11_CHECK=1 build/bin/civheadless riverreview \
  review/modern/mod-11/views/connected.json build/mod-11 --no-ids
```

The check compares the current station, body and axle instance buffers with replay. It measures grade from indexed rail vertices, checks submitted street connections and clearance, and samples wheel centres against both rail strips at 241 times per round trip. A blocked track fixture must reject the fit. The error below is the maximum absolute difference between rail distance and authored wheel radius. A line requires two supported platforms and at least one street connection. A rural stop can open onto dry ground.

Development runs at year 7800 with the same Modern simulation inputs as the bus matrix.

| Seed | Track (m) | Maximum grade | Street approaches | Wheel error (mm) | Cycle (s) |
|---:|---:|---:|---:|---:|---:|
| 1 | 84 | 1.163% | 2 | 0.0047 | 30.00 |
| 2 | 84 | 1.562% | 2 | 0.0043 | 30.00 |
| 3 | 84 | 1.085% | 2 | 0.0028 | 30.00 |
| 4 | 128 | 3.260% | 1 | 0.0039 | 44.67 |
| 5 | 84 | 1.148% | 1 | 0.0055 | 30.00 |
| 6 | 84 | 2.077% | 2 | 0.0090 | 30.00 |
| 7 | 84 | 3.437% | 1 | 0.0098 | 30.00 |
| 8 | 84 | 2.313% | 1 | 0.0047 | 30.00 |
| 9 | 128 | 2.437% | 1 | 0.0059 | 44.67 |
| 10 | 128 | 2.404% | 1 | 0.0070 | 44.67 |
| 11 | 128 | 0.391% | 1 | 0.0057 | 44.67 |

15 of 22 platforms have a verified approach from a street.

## Installed review

[Station](installed-station.jpg) · [Rural terminus](installed-arrival.jpg) · [Street connections](installed-connected.jpg) · [Live movement sequence](motion.jpg)

Build, verify, install and native Timeline navigation passed. The saver smoke test presented 48 frames over 1.5 seconds. The 30 captured Timeline frames show the railcar stopping, reversing and reaching the other platform. MOD-03 through MOD-10 passed their reference regression checks.

All five release views passed geometry validation. Four images matched the development build byte for byte. At the rural terminus, 4,074 of 1,296,000 pixels differed by at most five levels per RGB channel between builds. The reason for that small difference is unresolved. Repeating the release capture produced a byte-identical PNG. The gallery uses the release captures.
