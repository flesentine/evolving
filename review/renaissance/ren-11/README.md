# REN-11 · Late watermill

Seed 1, year 6100, reach 0. Both comparisons use identical cameras, weather, daylight and animation time. REN-10 appears on the left.

| View | What to inspect |
|---|---|
| [River side](mill.jpg) | The paddles dip into the existing channel. A timber trestle supports the axle on the bank. |
| [Loading yard](yard.jpg) | The back door opens to a dry yard, with grain crates grouped to one side. |

The installed Timeline captures show the [wheel at two seconds](installed-mill.jpg), [the same view at four seconds](installed-mill-motion.jpg), and the [loading yard](installed-yard.jpg).

The renderer selects at most one site between years 5950 and 6199. The mill uses the existing river surface and terrain. Its wheel is visual.

Open the exact saved wheel view in the installed Timeline. Run this from the repository root, or use `mill-motion.json` for the second wheel phase and `yard.json` for the loading yard. To let the wheel run, add `EVOLVING_PLAY_REVIEW=1` to the environment.

```sh
EVOLVING_DEV=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/renaissance/ren-11/views/mill.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

Reproduce the working and rejected-site checks with the headless renderer.

```sh
build/bin/civheadless renaissancemillcheck build/ren-11-check 1 6100
```

The packaged renderer verified site rejection, dry supports, wheel immersion and clearance, and matching direct-open and scrub transforms. REN-10's yard regression passed. The seed 1 year 6100 city, terrain and river hashes matched REN-10. Build, verification and installation passed. The installed saver presented 42 frames in its 1.5-second smoke test, Player rendered, and Timeline passed its navigation check.
