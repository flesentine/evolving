# IND-14 · Industrial release review

## Final installed validation · Pass

The installed Industrial runtime at `5c53bd13e0558fcf6e64665b67528176653b79da` passed all three unlocked presentation tests. [Raw measurements](unlocked-performance.tsv) include elapsed time and actual Metal presentation counts. The [installed gallery](#installed-software) shows the six fresh Timeline captures from this runtime. The evidence update changes only review files.

| Year and seed | First display, Renaissance → Industrial | Change | Sustained fps, Renaissance → Industrial |
|---|---:|---:|---:|
| 6210 · 1 | 9.86 → 7.77 s | −21.16% | 30.021 → 30.052 |
| 6800 · 8 | 10.34 → 9.07 s | −12.26% | 30.240 → 30.212 |
| 7390 · 7 | 11.95 → 8.15 s | −31.81% | 30.507 → 30.101 |

Each pair ran baseline first on the same Apple M3 Pro at 2560 × 1600 with the saved overhead daylight camera and playback enabled. Each run recorded more than 60 seconds after first display. Industrial started faster in every pair and averaged above 30 fps. The largest frame-rate decline was 1.33%. These are averages from one pair per view. Player launched and Timeline navigation passed. Review, CI and verification of the landed installer remain separate release gates.

## Original comparisons

Compare the Renaissance release `c756c0fc9ebd53f7946e9272d84692af66017406` on the **left** with Industrial runtime `13621437cd21cfe766e4dba39f42c7a29797efe9` on the **right**. The original evidence commit adds only review files. See the optimization follow-up below for subsequent changes. Each pair uses the same saved view, including animation time, with byte-identical replay records. The JPEGs are scaled from native Metal renders.

## Gallery

### Zorenfell · seed 1 · year 6210

![Zorenfell · seed 1 · year 6210](./early-street-daylight.jpg)

| Scale | Daylight | Dusk | Rain |
|---|---|---|---|
| Street | [Pair](early-street-daylight.jpg) · [Camera](views/early-street-daylight.json) | [Pair](early-street-dusk.jpg) · [Camera](views/early-street-dusk.json) | [Pair](early-street-rain.jpg) · [Camera](views/early-street-rain.json) |
| Overhead | [Pair](early-overhead-daylight.jpg) · [Camera](views/early-overhead-daylight.json) | [Pair](early-overhead-dusk.jpg) · [Camera](views/early-overhead-dusk.json) | [Pair](early-overhead-rain.jpg) · [Camera](views/early-overhead-rain.json) |
| Island | [Pair](early-island-daylight.jpg) · [Camera](views/early-island-daylight.json) | [Pair](early-island-dusk.jpg) · [Camera](views/early-island-dusk.json) | [Pair](early-island-rain.jpg) · [Camera](views/early-island-rain.json) |

### Wynelton · seed 8 · year 6800

![Wynelton · seed 8 · year 6800](./middle-street-daylight.jpg)

| Scale | Daylight | Dusk | Rain |
|---|---|---|---|
| Street | [Pair](middle-street-daylight.jpg) · [Camera](views/middle-street-daylight.json) | [Pair](middle-street-dusk.jpg) · [Camera](views/middle-street-dusk.json) | [Pair](middle-street-rain.jpg) · [Camera](views/middle-street-rain.json) |
| Overhead | [Pair](middle-overhead-daylight.jpg) · [Camera](views/middle-overhead-daylight.json) | [Pair](middle-overhead-dusk.jpg) · [Camera](views/middle-overhead-dusk.json) | [Pair](middle-overhead-rain.jpg) · [Camera](views/middle-overhead-rain.json) |
| Island | [Pair](middle-island-daylight.jpg) · [Camera](views/middle-island-daylight.json) | [Pair](middle-island-dusk.jpg) · [Camera](views/middle-island-dusk.json) | [Pair](middle-island-rain.jpg) · [Camera](views/middle-island-rain.json) |

### Coranwick · seed 7 · year 7390

![Coranwick · seed 7 · year 7390](./late-street-daylight.jpg)

| Scale | Daylight | Dusk | Rain |
|---|---|---|---|
| Street | [Pair](late-street-daylight.jpg) · [Camera](views/late-street-daylight.json) | [Pair](late-street-dusk.jpg) · [Camera](views/late-street-dusk.json) | [Pair](late-street-rain.jpg) · [Camera](views/late-street-rain.json) |
| Overhead | [Pair](late-overhead-daylight.jpg) · [Camera](views/late-overhead-daylight.json) | [Pair](late-overhead-dusk.jpg) · [Camera](views/late-overhead-dusk.json) | [Pair](late-overhead-rain.jpg) · [Camera](views/late-overhead-rain.json) |
| Island | [Pair](late-island-daylight.jpg) · [Camera](views/late-island-daylight.json) | [Pair](late-island-dusk.jpg) · [Camera](views/late-island-dusk.json) | [Pair](late-island-rain.jpg) · [Camera](views/late-island-rain.json) |

Replay a pair from the repository root using either build and the same JSON.

```sh
build/bin/civheadless riverreview review/industrial/ind-14/views/middle-street-daylight.json build/wharf --no-ids
```

## Mill skyline repair

![Old roof caps and repaired slopes](roofs.jpg)

This crop compares the Industrial build before and after the repair at the [same mill camera](../ind-11/views/mill-day.json). A flat cap previously touched only the ridge. Two pitches now meet along all four edges. Chimney shafts on numbered Industrial homes extend down to the wall plate. The original asset bounds and variant IDs are unchanged. Only the 30 numbered Industrial meshes and 15 inherited Renaissance mansards were rebuilt. The repair also appears in earlier towns using these same Renaissance variants.

Run `python3 Scripts/check_industrial_roofs.py` against the candidate, or pass another checkout's `Assets/Buildings/variants` directory. The test reads the exported triangle indices and looks for one slope above and one below each break edge to millimetre precision. All 30 original mansards failed. All 30 replacements passed.

## Repeatability and placement

[44 paired results](check-matrix.tsv) · [Counts, hashes and clearance in metres](seed-results.tsv)

For each seed 1–11 and each year 6800 and 7410, both builds ran `civheadless determinism YEAR SEED` and `civheadless river SEED YEAR`. Both runs of each city's geometry matched within each build. River reports matched byte for byte between builds, including nearest object clearance. Submitted terrain hashes and river mesh hashes matched across all 22 pairs. No submitted static placement violations were reported.

Industrial homes, street access, works and freight replace generic placements. CityBuilder geometry hashes changed for seeds 2, 3, 4, 5, 6 and 8 at year 6800. Settlement and building counts did not change. The city hash does not cover every final renderer batch. Separate submitted geometry checks verified 153 connected doors, the freight line and train replay, 99 berth probes, all three worker cycles, 441 cart poses, smoke, station access and suppression. The Zorenfell watermill and Coranwick textile mill retained their boundary-year transforms through the respective transitions.

## Installed software

`./Scripts/verify.sh` invoked `./Scripts/build.sh` and passed on the final asset set. `./Scripts/install.sh` installed the saver and apps in the user account. The installed saver and both apps' embedded saver executables matched the verified binary. The saver displayed 48 frames in the 1.5-second smoke test. Player launched with Metal at year 5010. The installed Timeline passed navigation and displayed all six views below.

| Year | Overhead | Street |
|---|---|---|
| 6210 | [Daylight](installed/early-overhead-daylight.jpg) | [Terrace](installed/early-street-daylight.jpg) |
| 6800 | [Daylight](installed/middle-overhead-daylight.jpg) | [Wharf in rain](installed/middle-street-rain.jpg) |
| 7390 | [Daylight](installed/late-overhead-daylight.jpg) | [Mill at dusk](installed/late-street-dusk.jpg) |

Launch a reviewed view from the repository root.

```sh
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/industrial/ind-14/views/middle-street-rain.json" "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Original native presentation and startup

[All five matched runs, elapsed seconds and frame counts](native-performance.tsv)

Apple M3 Pro, 2560 × 1600. The same Timeline-identified host loaded each saver with the overhead daylight record and playback enabled. Each measurement counted actual Metal presentations after first display. The table uses the first pair for 6210 and the reverse-order repeats for 6800 and 7390.

| Year | First display, baseline → Industrial | Change | Sustained fps, baseline → Industrial |
|---|---|---|---|
| 6210 | 7.05 → 7.52 s | +6.72% | 31.99 → 32.00 |
| 6800 | 8.04 → 9.36 s | +16.44% | 31.57 → 31.89 |
| 7390 | 8.90 → 10.07 s | +13.23% | 33.55 → 32.65 |

All three exceeded 30 fps. Both later years exceeded the 10% startup investigation threshold in both orders. The initial middle-year candidate interval was 59.995 seconds, which tripped the duration assertion. Both repeat pairs requested 60.25 seconds and recorded at least 60 seconds per run. The original measurements remain in the table file.

Additional macOS process sampling during setup, separate from frame timing, found that street clearance was the largest named Industrial cost. The final five-second windows sampled every 3 ms starting six seconds after launch. There were 131 samples in `WorldScene.clipIndustrialStreets` at 6800 and 169 at 7390, including polygon clipping in `FieldSurface.exclude`. This accounts for part of the delay. House and works placement also contributed. Simulation replay itself took milliseconds. Keep the clearance checks intact when optimizing the second street mesh pass. This result prompted the optimization below.

Review and CI must target the published head. Verify the merged installer separately before closing the release epic.

## Startup optimization follow-up

[Setup measurements](startup-setup.tsv) · [66 paired checks](startup-checks.tsv)

Street clipping now processes independent triangle batches concurrently. The merge preserves source order and triangle winding. The shared convex clipper removes adjacent duplicates as it emits vertices. Strictly convex triangles and quads can recover the original hull order directly. Collinear, backtracking and larger polygons still use the general hull.

Using the same 2560 × 1600 daylight overhead scenes on the M3 Pro, the following times span the terrain completion log to Metal initialization. Each scene ran once per version, in the order shown.

| Year | Renaissance | Original Industrial | Optimized Industrial | Change vs Renaissance |
|---|---:|---:|---:|---:|
| 6210 | 6.080 s | 6.891 s | 4.618 s | −24.05% |
| 6800 | 6.954 s | 8.082 s | 5.536 s | −20.39% |
| 7390 | 7.713 s | 8.874 s | 6.070 s | −21.30% |

Build, verification and installation passed. The installed saver ran, Player loaded Metal and Timeline navigation and six scene loads passed. The first attempt ran on a locked desktop. The final installed validation above records the subsequent unlocked runs.

All 66 determinism and river comparisons against the original Industrial build matched byte for byte, including submitted terrain and river hashes at years 2336, 6800 and 7410 across seeds 1–11. The Industrial fixtures and both era transitions passed. A separate comparison of 200,000 seeded polygon cuts against the old Swift implementation matched vertex order and all vertex attributes.

Of 27 saved render pairs, 25 matched byte for byte immediately. The middle island rain view differed by up to two RGB levels on its first capture and matched on repeat. The late island daylight view differed on repeat in 399 of 3,888,000 RGB components, by at most 13 levels. No visible shape change was apparent on inspection. The cause of that small difference remains unconfirmed.
