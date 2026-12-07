# REN-01 · Pelorgate print shop

Seed 1, year 5010. The tiled brick shop has an open frontage with a screw press, stock, and a worker. It is a review prototype. Within the saved scene, paving near the manor follows the submitted terrain so the shop can connect to an existing street. The normal Renaissance layout uses its existing streets. The manor retains its exact Medieval transform.

| View | Matched comparison |
|---|---|
| Original manor view | [Street context](street.jpg) |
| Printer and press | [Close frontage](shop-street.jpg) |
| Shop and inherited manor | [Overhead](shop-overhead.jpg) |
| Pelorgate island | [Island](island.jpg) |

The left panels show the landed Medieval release at `f33a9a6`. Both panels use the same camera, weather, and animation time. The press and worker are staged for the reference. Animated work belongs to REN-09.

From the repository root, open the prototype in the installed Timeline.

```sh
EVOLVING_DEV=1 EVOLVING_REN01=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/renaissance/ren-01/views/shop-street.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

The editable mesh is in [renaissance.blend](../../../Assets/Renaissance/renaissance.blend). The scoped export and contact sheet belong to REN-02.

## Validation

Build, verify, and install passed. All four matched renders verified the submitted shop, connected approach, and inherited manor. The ordinary year-5010 determinism output matched the baseline. Player rendered year 5010, Timeline navigation passed, and the installed Timeline rendered the close, overhead, and island views. The display was locked during capture, so the gallery uses native-renderer stills. The installed saver presented 53 frames in 1.5 seconds.
