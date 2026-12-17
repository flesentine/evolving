# IND-10 · Wynelton goods cart

Seed 8, year 6800. A draught horse pulls a two-wheel dray loaded with four crates. The team stops for four seconds, follows the wharf approach, turns onto a dry shoulder and returns. One circuit takes 44 seconds. The load stays aboard and does not change the economy. Sites without an eligible wharf and enough clear turning space omit the team.

## Watch the circuit

From the repository root, open the installed Timeline at the overhead camera. Omit EVOLVING_PLAY_REVIEW=1 to freeze the saved pose. The close cameras are fixed in place and the horse will leave the frame in live playback.

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/industrial/ind-10/views/overhead.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Matched views

Each pair shows IND-09 on the left and IND-10 on the right with identical camera, hour, weather and animation time.

[Resting](stop.jpg) · [Loaded dray](travel.jpg) · [Turning](turn.jpg) · [Whole circuit](overhead.jpg)

## Native checks

```sh
build/bin/civheadless industrialcartcheck build/ind-10 8 6800
```

- The checker projected all authored mesh vertices into the reserved area across 441 poses. It checked hoof contact, the stop and wheel motion. The largest sampled rim contact error was 4.81 mm.
- A blocked approach suppressed the cart. The four saved captures matched byte for byte between direct entry and scrubbing from year 6799.
- The workers, wharf, street and rail checks passed. Seed 8 at 6800 retained the IND-09 determinism output, including river mesh hash `4cdf3cfb2a9447a3` and submitted terrain hash `5159965847ff5c8d`.
- Two Blender exports matched byte for byte. Earlier Industrial meshes retained their checksums. The editable collection is in Assets/Industrial/industrial.blend. Regenerate with Scripts/author_industrial_cart.py and export with Scripts/build_industrial_reference.py.

## Installed Timeline

[Travel](installed-travel.jpg) · [Turn](installed-turn.jpg) · [Overhead](installed-overhead.jpg) · [24 live frames in reading order](live-overhead.jpg)

Build, verification, installation and Timeline navigation passed. The standard executable reproduced the four gallery frames byte for byte. The installed screensaver presented 45 frames in 1.5 seconds. The sustained performance test remains part of IND-14.
