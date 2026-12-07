# REN-07 · Boats, carts, and draft animals

Seed 1, year 5750, Galebridge. The left panels show REN-06. The right panels show REN-07 at the same camera, weather, and animation time.

| View | What to inspect |
|---|---|
| [Sailing boat](boat.jpg) | A small boat sails a continuous loop beside the surveyed quay. |
| [Ox and loaded cart](cart.jpg) | The cart and animated draft ox travel the dry loading lane and back out without turning in place. |

[Installed Timeline screenshot](installed-timeline.jpg) · [Installed playback, two seconds apart](installed-motion.jpg)

The boat's turning envelope must fit entirely inside the submitted ocean mesh. The calculation clips the actual terrain triangles against the envelope to check the shallowest point. The cart uses the existing wheel and hoof support checks throughout the loading lane and reserves the full outline of the ox and cart. A missing berth or a blocked lane suppresses its traffic.

The Galebridge fixture checked 481 hull poses and 716 cart poses, including all four draft gaits. Native traffic draw buffers matched when opening directly and after scrubbing. The boat renders were byte-identical. The cart renders differed by one colour level at 17 pixels. The fixture rejected a closed lane and a missing berth. The REN-06 harbour check and the seed 1 terrain and river mesh comparison passed.

Build, verification, and installation passed. The installed saver presented 47 frames in its 1.5-second smoke test. Player rendered year 5010. The installed Timeline rendered both views, passed navigation, and showed the boat and cart in different positions during playback.

From the repository root, repeat the traffic check or open the saved cart view.

```sh
build/bin/civheadless renaissancetrafficcheck build/ren-07-check 1 5750

EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/renaissance/ren-07/views/cart.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```
