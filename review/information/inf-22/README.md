# INF-22 · Information Age release review

The comparisons show Modern release `905881b` on the left and Information Age runtime `0cf8a88` on the right. The headless Metal renderer used the same 1440 × 900 views, weather, season and animation time. The review compares the recorded view files before pairing the frames.

## Gallery

| Site | Scale | Day | Dusk | Rain |
|---|---|---|---|---|
| 8610 · Crossing · seed 7 | street | [Pair](early-street-day.jpg) · [View](views/early-street-day.json) | [Pair](early-street-dusk.jpg) · [View](views/early-street-dusk.json) | [Pair](early-street-rain.jpg) · [View](views/early-street-rain.json) |
| 8610 · Crossing · seed 7 | overhead | [Pair](early-overhead-day.jpg) · [View](views/early-overhead-day.json) | [Pair](early-overhead-dusk.jpg) · [View](views/early-overhead-dusk.json) | [Pair](early-overhead-rain.jpg) · [View](views/early-overhead-rain.json) |
| 8610 · Crossing · seed 7 | island | [Pair](early-island-day.jpg) · [View](views/early-island-day.json) | [Pair](early-island-dusk.jpg) · [View](views/early-island-dusk.json) | [Pair](early-island-rain.jpg) · [View](views/early-island-rain.json) |
| 9300 · Ferry · seed 5 | street | [Pair](port-street-day.jpg) · [View](views/port-street-day.json) | [Pair](port-street-dusk.jpg) · [View](views/port-street-dusk.json) | [Pair](port-street-rain.jpg) · [View](views/port-street-rain.json) |
| 9300 · Ferry · seed 5 | overhead | [Pair](port-overhead-day.jpg) · [View](views/port-overhead-day.json) | [Pair](port-overhead-dusk.jpg) · [View](views/port-overhead-dusk.json) | [Pair](port-overhead-rain.jpg) · [View](views/port-overhead-rain.json) |
| 9300 · Ferry · seed 5 | island | [Pair](port-island-day.jpg) · [View](views/port-island-day.json) | [Pair](port-island-dusk.jpg) · [View](views/port-island-dusk.json) | [Pair](port-island-rain.jpg) · [View](views/port-island-rain.json) |
| 9990 · Observatory · seed 7 | street | [Pair](late-street-day.jpg) · [View](views/late-street-day.json) | [Pair](late-street-dusk.jpg) · [View](views/late-street-dusk.json) | [Pair](late-street-rain.jpg) · [View](views/late-street-rain.json) |
| 9990 · Observatory · seed 7 | overhead | [Pair](late-overhead-day.jpg) · [View](views/late-overhead-day.json) | [Pair](late-overhead-dusk.jpg) · [View](views/late-overhead-dusk.json) | [Pair](late-overhead-rain.jpg) · [View](views/late-overhead-rain.json) |
| 9990 · Observatory · seed 7 | island | [Pair](late-island-day.jpg) · [View](views/late-island-day.json) | [Pair](late-island-dusk.jpg) · [View](views/late-island-dusk.json) | [Pair](late-island-rain.jpg) · [View](views/late-island-rain.json) |

## Harimfell through the transition

[Detail](site-detail.jpg) · [Overhead](site-overhead.jpg) · [9990](site-late.jpg) · [9999](site-boundary.jpg) · [10010](site-inherited.jpg)

The hilltop is different from the original INF-21 location. Use the [new close camera](views/site-detail.json) or [inherited camera](views/site-inherited.json). Old saved cameras remain valid and retain their world coordinates.

The initial startup profile showed that direct entry into the Near Future rebuilt a chain of earlier eras just to find one foundation. The renderer now derives the site once from the year-9999 settlement, road and woodland survey. The search allows room for the older water tower and the later railway. The current scene checks the site again. A retained foundation reserves its clearing against new crops and tree growth. Parking also rejects obstructed plots before testing full lane coverage.

## Installed Timeline

[Crossing in rain](installed-early-street-rain.jpg) · [Ferry](installed-port-street-day.jpg) · [Dusk](installed-late-street-dusk.jpg) · [Near Future](installed-site-inherited.jpg)

From the repository root, run

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 \
EVOLVING_REVIEW_VIEW="$PWD/review/information/inf-22/views/port-street-day.json" \
"$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

Remove EVOLVING_PLAY_REVIEW to freeze the stored frame.

## Display performance

[Timing data](performance.tsv) pairs a fresh saver launch with 60 seconds of Metal presentations after first display. The checkbundle host used the Timeline identifier to load each saved view with playback enabled. The displayed seed, year and viewport were checked for both builds.

| Scene | First display, seconds | Change | Presented fps | Change |
|---|---:|---:|---:|---:|
| early · 8610.0 | 7.894735 → 4.958439 | -37.19% | 30.166 → 29.952 | -0.71% |
| port · 9300.0 | 9.83312 → 5.805663 | -40.96% | 30.329 → 30.025 | -1.0% |
| late · 9990.0 | 7.564897 → 4.508014 | -40.41% | 30.215 → 29.985 | -0.76% |
| future · 10010.0 | 2.446689 → 2.108368 | -13.83% | 30.031 → 30.612 | 1.93% |

The [first candidate](performance-initial.tsv) at `63eae1a` took 18–32% longer to display the three Information Age scenes than the Modern release. Profiling traced the delay to replaying older eras to recover the Modern water tower. The final renderer reserves the tower before inherited buildings and infill and protects the site when fitting the airport. It can recover the same tower directly in the Information Age.

The table retains the first final-build measurements on an unlocked M3 Pro at 2560 × 1600. The crossing and observatory fell just below the 30 fps target. [Reverse-order repeats](repeat.tsv) measured 30.025 and 30.004 fps respectively, with first display 26.89% and 26.45% faster than baseline. All four scenes reached the target in testing. Two of six candidate samples were below it. The largest relative frame rate decrease was 1%.

## Reproduction and scope

The reference build came from a separate archive of Modern release `905881b`. The baseline CLI required relinking with the optimized Swift objects because temporary build paths had expired. No baseline source was changed. The candidate ran through `./Scripts/verify.sh` including the build, then `./Scripts/install.sh`. The installed saver, Player, Timeline and Companion bundles matched the build. The saver smoke test presented 47 frames in 1.5 seconds. Player launched with Metal, and Timeline navigation and the four installed views above were checked.

[Seed comparisons](matrix.tsv) cover seeds 1–11 in years 9300 and 10010. Run both commands for each combination from each build root.

```sh
build/bin/civheadless determinism 9300 1
build/bin/civheadless river 1 9300
```

All 22 deterministic runs and all 22 river logs matched the baseline byte for byte, including the submitted terrain and river mesh hashes. These logs do not describe every visual instance. The separate transition and activity checks exercise placement.

## Reading the gallery

At the crossing, look for paired signals, planting, paving and the shop windows at dusk. At the late site, the open slit and telescope remain distinct in the rain. Heavy precipitation (0.72) washes out the island at this distance on both builds. These additional pairs keep the same cameras and reduce precipitation to 0.18 so the terrain and street pattern remain visible.

| Year | Light rain | Camera |
|---|---|---|
| 8610 | [Pair](early-island-drizzle.jpg) | [View](views/early-island-drizzle.json) |
| 9300 | [Pair](port-island-drizzle.jpg) | [View](views/port-island-drizzle.json) |
| 9990 | [Pair](late-island-drizzle.jpg) | [View](views/late-island-drizzle.json) |

The ferry pairs show the street connections to both piers from above and the docking position under the canopy at close range.

## Placement checks

[Per-seed results](validation.tsv) cover INF-03 through INF-20 at year 8610, including 896 submitted lamps across 11 seeds. The transition checks passed on every seed for the 97-part water tower (8590, 8599, 8610) and 238-part observatory (9990, 9999, 10010), including direct entry, scrubbing and blocked-site suppression.

Reserving the tower earlier intentionally changes which clear pad wins. Relative to the pre-optimization candidate, all 11 towers remain in the same towns. Seven retain their coordinates. The horizontal moves at year 8599 were 40.4 m (seed 4), 72.5 m (5), 54.8 m (6) and 195.6 m (11). The new seed 7 observatory view is separate from these tower moves.

The gallery records local validation. Release still requires review and CI on the exact PR head, followed by verification of the landed build.

## PR 60 · Woodland seasons

Seed 5, year 8610, clear weather at 14:00. These pairs compare the first Information Age candidate `be13d9c` on the left with the woodland correction on the right. The [autumn pair](woodland-autumn.jpg) shows ochre foliage and the [winter pair](woodland-winter.jpg) shows the grey tint. The summer PNG was byte-identical across builds. The submitted tree check distinguished 407 conifers and 223 broadleaves from the garden trees.

Replay the [summer](views/woodland-summer.json), [autumn](views/woodland-autumn.json) and [winter](views/woodland-winter.json) views with the Timeline command above. To check the material markers and lamps, run

```sh
EVOLVING_DEV=1 EVOLVING_INF06_CHECK=1 EVOLVING_INF20_CHECK=1 \
  build/bin/civheadless riverreview review/information/inf-20/views/autumn.json build/woodland-check --no-ids
```
