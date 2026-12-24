# MOD-22 · Modern release review

Industrial baseline `05ae6cce61aa86ab2be7fbc1b8a1116c04a05ddd` is on the left, Modern runtime `f28c9d758835358b3373beb31cda99b61b207072` on the right. The gallery and reports are separate from the tested runtime. Both versions used the same 1440 × 900 camera records, animation times, seasons and weather. Each JPEG combines the two native Metal frames at reduced size.

## Matched views

| Site | Scale | Day | Dusk | Rain |
|---|---|---|---|---|
| 7410 · Crossing, seed 7 | street | [Pair](early-street-day.jpg) · [View](views/early-street-day.json) | [Pair](early-street-dusk.jpg) · [View](views/early-street-dusk.json) | [Pair](early-street-rain.jpg) · [View](views/early-street-rain.json) |
| 7410 · Crossing, seed 7 | overhead | [Pair](early-overhead-day.jpg) · [View](views/early-overhead-day.json) | [Pair](early-overhead-dusk.jpg) · [View](views/early-overhead-dusk.json) | [Pair](early-overhead-rain.jpg) · [View](views/early-overhead-rain.json) |
| 7410 · Crossing, seed 7 | island | [Pair](early-island-day.jpg) · [View](views/early-island-day.json) | [Pair](early-island-dusk.jpg) · [View](views/early-island-dusk.json) | [Pair](early-island-rain.jpg) · [View](views/early-island-rain.json) |
| 7800 · Port, seed 8 | street | [Pair](port-street-day.jpg) · [View](views/port-street-day.json) | [Pair](port-street-dusk.jpg) · [View](views/port-street-dusk.json) | [Pair](port-street-rain.jpg) · [View](views/port-street-rain.json) |
| 7800 · Port, seed 8 | overhead | [Pair](port-overhead-day.jpg) · [View](views/port-overhead-day.json) | [Pair](port-overhead-dusk.jpg) · [View](views/port-overhead-dusk.json) | [Pair](port-overhead-rain.jpg) · [View](views/port-overhead-rain.json) |
| 7800 · Port, seed 8 | island | [Pair](port-island-day.jpg) · [View](views/port-island-day.json) | [Pair](port-island-dusk.jpg) · [View](views/port-island-dusk.json) | [Pair](port-island-rain.jpg) · [View](views/port-island-rain.json) |
| 8590 · Harimfell, seed 7 | street | [Pair](late-street-day.jpg) · [View](views/late-street-day.json) | [Pair](late-street-dusk.jpg) · [View](views/late-street-dusk.json) | [Pair](late-street-rain.jpg) · [View](views/late-street-rain.json) |
| 8590 · Harimfell, seed 7 | overhead | [Pair](late-overhead-day.jpg) · [View](views/late-overhead-day.json) | [Pair](late-overhead-dusk.jpg) · [View](views/late-overhead-dusk.json) | [Pair](late-overhead-rain.jpg) · [View](views/late-overhead-rain.json) |
| 8590 · Harimfell, seed 7 | island | [Pair](late-island-day.jpg) · [View](views/late-island-day.json) | [Pair](late-island-dusk.jpg) · [View](views/late-island-dusk.json) | [Pair](late-island-rain.jpg) · [View](views/late-island-rain.json) |

The crossing uses midnight rain to show wet road reflections. The other rain views use afternoon light. All three use precipitation 0.85. The island views show the limits of distant visibility in heavy weather. The port also shows the angular shoreline documented in [MOD-20](../mod-20/README.md).

## Unlocked display acceptance

All six runs completed on an Apple M3 Pro at 2560 × 1600. Each pair used the same saved overhead daylight view, Industrial first and then the optimized Modern saver at `3051f941d9d2a273cb861a76aa786607185e332e`. The host verified the displayed seed, year and viewport. First display was timed separately from the subsequent 60 seconds of Metal presentations.

| Scene | Industrial → Modern first display | Startup change | Industrial → Modern fps |
|---|---:|---:|---:|
| Crossing · 7410 | 8.389 → 5.761 s | −31.33% | 30.084 → 30.266 |
| Port · 7800 | 7.389 → 6.098 s | −17.47% | 30.201 → 30.616 |
| Tower · 8590 | 7.763 → 5.786 s | −25.47% | 30.478 → 30.071 |

[Raw unlocked measurements](performance-unlocked.tsv) show all three Modern scenes averaged at least 30 fps and reached the display faster than Industrial. The largest frame rate decline was 1.34% at the tower.

## Installed applications

[Crossing in rain](installed-early-street-rain.jpg) · [Working port](installed-port-street-day.jpg) · [Water tower at dusk](installed-late-street-dusk.jpg)

The installed saver, Companion, Player and Timeline matched the local build. Player initialized Metal at year 7325. Timeline passed its native navigation check and displayed the three saved scenes. To explore the port from the repository root, run

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 EVOLVING_REVIEW_VIEW="$PWD/review/modern/mod-22/views/port-street-day.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Technical checks

[Seed results](matrix.tsv) compare `civheadless determinism YEAR SEED` and `civheadless river SEED YEAR` for seeds 1–11 at years 7800 and 8610. The city hash measures CityBuilder, which precedes many renderer placements. See [MOD-21](../mod-21/README.md) for submitted tower checks and both era transitions.
All 88 commands completed successfully. All 22 pairs matched byte for byte for both the river report and determinism report, including submitted terrain and river mesh hashes. No submerged trees, buildings or road crossings were reported. Modern plot replacements and props occur after the shared city generation stage. The added port, street lighting and tower are visible in the pairs above.

The distant daylight island almost disappears in strong rain on both builds. The angular harbour shoreline is also present in the Industrial baseline. Neither issue is resolved in this release.

## Startup repair · 2ff1dd300db63e150abdd66f5a11cce69837a284

The installed fix avoids constructing clipped polygons for clearly separated or overlapping convex placement masks. Ambiguous contacts still use the original clipper. Uncut canonical triangles and quads can reuse their storage. Street checks visit each potentially wet face once in the first bucket shared by the segment and triangle bounds. The exact segment clip and final interval ordering are preserved.

| Daylight overhead view | Industrial | Previous Modern | Installed fix |
|---|---:|---:|---:|
| Crossing · 7410 | 5.676 s | 7.857 s | 3.655 s |
| Port · 7800 | 5.282 s | 7.774 s | 3.772 s |
| Tower · 8590 | 5.764 s | 8.103 s | 3.733 s |

Each row is one matched sequence in the same Timeline-identified host on the M3 Pro. These are the log intervals from replay completion to Metal initialization, with the display locked. They isolate scene preparation and exclude first presentation. All nine launches loaded the requested record at 2560 × 1600.

Before lock, the port reached first display in 5.401 s against Industrial's 6.795 s. Its 60-second result was 22.526 fps versus 30.136 fps. The following crossing run timed out waiting for a presentation and the session was confirmed locked. The timing of the lock is uncertain. The unlocked measurements above replace that interrupted run.

- Clean verify (including build) and install passed. All four installed bundles matched build outputs. Player initialized Metal, and installed Timeline navigation passed.
- The 11-seed matrix regenerated identically. At 2336, seed 1 determinism passed and all 11 river checks passed with zero submerged trees, buildings or crossings. All 48 narrow-channel fixtures also check reversed 160 m spans. No intentional diagnostic changes.
- A separate comparison of 200,000 generated triangles and rectangles matched the prior clipper. The year-2336 normal and water-hidden stills were inspected, though visibility was poor in both.
- 26 of 27 native PNGs matched the prior Modern gallery on the first run. The late rainy street frame differed in 2,981 of 1,296,000 pixels by at most 8/255 per channel. Repeated launches of **both** binaries reproduced both identical variants. The variation predates this repair. Gallery images above remain the original comparisons.

## Original native performance before repair

[Raw presentation counts and times](performance.tsv) come from an Apple M3 Pro at 2560 × 1600. For each overhead daylight view, the Industrial saver ran first, followed by Modern in the same Timeline-identified checkbundle host. Each run recorded launch to first presentation separately from 60 seconds of actual Metal presentations with playback enabled. These are single pairs, not averages across repeated launches.

| Scene | Industrial → Modern first display | Change | Industrial → Modern fps | Change |
|---|---:|---:|---:|---:|
| Crossing · 7410 | 8.875 → 10.380 s | +16.96% | 31.560 → 30.084 | −4.68% |
| Port · 7800 | 7.101 → 11.245 s | +58.36% | 30.163 → 30.078 | −0.28% |
| Tower · 8590 | 7.835 → 10.431 s | +33.13% | 33.275 → 30.044 | −9.71% |

All six timed runs completed. Modern sustained the 30 fps target on average, but every startup exceeded the 10% regression threshold. At the port, simulation replay took 7 ms and 6 ms respectively. The interval from replay completion to Metal initialization grew from about 5.48 to 9.40 seconds. This includes scene preparation in EvolvingSaver.swift. A separate startup sample showed ModernFrontage.place and fit repeatedly checking street masks through FieldSurface.Mask.intersects. Measure candidate rejection and intersection costs before changing placement order. The sample does not isolate the full delay.

Two additional port launches (one sampled, one unsampled) initialized Metal but timed out waiting five seconds for a presentation. The desktop was confirmed locked on the repeat. Neither launch contributed to the six timed runs.

## Tower ranking review

After the timed runs, review found that pad selection mixed foundation depth in metres with ground elevations in world units. The planner now compares the sampled minimum elevations directly, retaining the earlier candidate on ties. The transition test also converts foundation depth to world units before checking ground support.

The corrected build passed verify, installation, Timeline navigation and moderntransition for seeds 1–11. The seed 7 year-8590 daylight street PNG matched the previous build byte for byte. The installed dusk view was inspected again. Other towns with several eligible pads can now select higher ground. The performance table above records the earlier runtime.

## Release decision

Local acceptance passed. The installed crossing, port and tower views above were captured again after the repair. Require a clean review and successful macOS build and detection checks on the final PR commit. The change spans 48 source files, 17 asset files, six scripts and 372 review files. Its size and script changes exclude automatic merge. Verify the landed build before sign-off.
