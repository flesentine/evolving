# MOD-14 · Roadside factory

A brick works with three sawtooth roof bays, a banded stack and a recessed loading shutter. A forklift lifts a strapped pallet, sets it on the flatbed, withdraws, then collects it for the return leg. This 16-second visual loop keeps the lorry parked. It does not change the simulation economy or create a freight route.

## Watch in the installed Timeline

From the repository root, use the following command. For a still, omit EVOLVING_PLAY_REVIEW and replace live.json with works.json, yard.json, loading.json or overhead.json.

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/modern/mod-14/views/live.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Matched Metal renders

Seed 9, year 7800, 14:00. Left is the local MOD-13 build. Right is MOD-14 at the same saved camera and animation time.

[Road and factory](works.jpg) · [Loading yard](yard.jpg) · [Pallet transfer](loading.jpg) · [Overhead](overhead.jpg)

## Placement and replay

The planner checks stable road order, rejects bridge approaches and reserves a dry plot outside fields, streets, trees, buildings, railway and port reservations. It checks low aircraft clearance, a 0.75 m maximum sampled terrain range and a 12 m driveway to the asphalt. At year 7800, seeds 9, 10 and 11 accepted one works each. Seeds 1 through 8 omitted the works and submitted no factory boxes or wheels.

```sh
EVOLVING_DEV=1 EVOLVING_MOD14_CHECK=1 build/bin/civheadless riverreview \
  review/modern/mod-14/views/loading.json build/mod-14 --no-ids
```

Use EVOLVING_MOD14_CHECK=empty for a rejected site. For an accepted site the check compares the drawn boxes and wheel instances against replay, checks ten tyre contacts and the road connection, samples 161 loading poses, and checks the skid height and fork withdrawal at the handoff.

## Installed checks

[Factory](installed-works.jpg) · [Handoff](installed-loading.jpg) · [Live sequence](installed-sequence.jpg)

Build, saver verification, installation and Timeline navigation passed. The sequence samples the 50 installed window captures in reading order. The pallet remains on the lorry while the forklift reverses, then returns with the forklift. The older oversized pedestrians visible in the background are tracked separately under MOD-17.

Rail and airport checks passed for seeds 1–11, plus port checks on 8 and 10. Three release stills matched the development images byte for byte. The first release loading image differed in 2,609 of 1,296,000 pixels by at most five levels per channel. The second release render matched development exactly. The initial variation is unexplained. Submitted instance replay passed on both runs.
