# REN-06 · Harbour

Seed 1, year 5750. The left panels show REN-05. The right panels show REN-06 with the same camera, hour, weather, and animation time.

| View | What to inspect |
|---|---|
| [Galebridge landing](landing.jpg) | A timber quay supported by six piles, a dry storehouse, and a brick cargo apron. |
| [Galebridge overhead](overhead.jpg) | The paved route connects the apron to the town streets. |
| [Rejected exposed coast](rejected.jpg) | The surveyed shore stays clear of harbour construction. |

[Installed Timeline screenshot](installed-timeline.jpg)

Renaissance harbours use the submitted terrain and river footprint to survey shelter, foundation grade, and berth depth. The site must support the landing, storehouse, and three walking lines from town to the quay. The fixture checks the actual water, deck, and paving meshes. The existing angular coastline is visible in close views.

Galebridge passed all 99 berth probes, storehouse and pile support checks, and direct-open versus scrub parity. The shoreline survey rejected exposed, steep, shallow, and river-mouth candidates. A separate probe at seed 8, year 5750, found shores that passed the coastal survey but no site that also fit the harbour and its land access.

Build, verification, and installation passed. The installed saver presented 48 frames in its 1.5-second smoke test. Player rendered year 5010. Timeline rendered all three saved views and passed its navigation check. The Classical harbour and Renaissance gate regressions passed. Seed 1 river and submitted terrain hashes at year 5750 matched REN-05.

From the repository root, repeat the geometry check or open the saved landing view.

```sh
build/bin/civheadless renaissanceharbourcheck build/ren-06-check 1 5750

EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/renaissance/ren-06/views/landing.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```
