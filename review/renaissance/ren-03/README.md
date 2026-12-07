# REN-03 · Houses and workshops

Seed 1, year 6190. Each comparison uses the same camera, light, weather, and animation time. The left panel is the pre-REN-03 build and the right panel is the updated build.

| Comparison | What to look for |
|---|---|
| [Merchant houses](merchant-house.jpg) | Brick frontages, slate roofs, and doors clear of the street. |
| [Printing workshop](printing-workshop.jpg) | An open frontage under a tile roof, with the press set back from the entrance. |
| [Courtyard houses](courtyard-house.jpg) | Open central courts, low wings, and exposed doorways. |
| [Overhead district](district-overhead.jpg) | Houses sit inside the blocks and paving follows the terrain. |

[Installed Timeline screenshot](installed-timeline.jpg)

The old lot centers sat on street crossings. The new houses fit inside adjoining blocks and reserve a clear space in front of the entrance. Larger plots get the first opportunity to fit a courtyard house. Some original houses remain as fallbacks. Renaissance paving now follows the submitted terrain using the existing Classical and Medieval paving code. Steep stretches can still interrupt a street. Route and square connectivity is tracked under REN-04.

The native renderer verified foundation clearance and checked the submitted footprints against streets, roads, banks, paving, and water for 91 merchant houses, 25 workshops, and 20 courtyard houses. The exported roofs passed 1,445 upward coverage probes, and the courtyard remained open overhead. Replaying the overhead bookmark produced a byte-identical PNG. Seed 1 terrain and river mesh hashes matched the baseline at years 5010 and 6190. The year-5010 Pelorgate reference print shop and inherited manor still pass.

Build, verification, and installation passed on the Mac. The installed saver presented 50 frames in its 1.5-second host smoke test. The installed Player rendered year 5010, and the installed Timeline rendered all four saved views at year 6190 and passed its navigation check.

From the repository root, replay the geometry check or open the same view in the installed Timeline.

```sh
EVOLVING_REN03=1 build/bin/civheadless riverreview \
  review/renaissance/ren-03/views/district-overhead.json build/ren-03-check --no-ids

EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/renaissance/ren-03/views/district-overhead.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```
