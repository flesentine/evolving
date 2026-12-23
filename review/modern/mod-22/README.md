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

## Installed applications

[Crossing at night](installed-early-street-rain.jpg) · [Working port](installed-port-street-day.jpg) · [Water tower at dusk](installed-late-street-dusk.jpg)

The installed saver, Companion, Player and Timeline matched the local build. Player initialized Metal at year 7325. Timeline passed its native navigation check and displayed the three saved scenes. To explore the port from the repository root, run

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 EVOLVING_REVIEW_VIEW="$PWD/review/modern/mod-22/views/port-street-day.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Technical checks

[Seed results](matrix.tsv) compare `civheadless determinism YEAR SEED` and `civheadless river SEED YEAR` for seeds 1–11 at years 7800 and 8610. The city hash measures CityBuilder, which precedes many renderer placements. See [MOD-21](../mod-21/README.md) for submitted tower checks and both era transitions.
All 88 commands completed successfully. All 22 pairs matched byte for byte for both the river report and determinism report, including submitted terrain and river mesh hashes. No submerged trees, buildings or road crossings were reported. Modern plot replacements and props occur after the shared city generation stage. The added port, street lighting and tower are visible in the pairs above.

The distant daylight island almost disappears in strong rain on both builds. The angular harbour shoreline is also present in the Industrial baseline. Neither issue is resolved in this release.

## Native performance

[Raw presentation counts and times](performance.tsv) come from an Apple M3 Pro at 2560 × 1600. For each overhead daylight view, the Industrial saver ran first, followed by Modern in the same Timeline-identified checkbundle host. Each run recorded launch to first presentation separately from 60 seconds of actual Metal presentations with playback enabled. These are single pairs, not averages across repeated launches.

| Scene | Industrial → Modern first display | Change | Industrial → Modern fps | Change |
|---|---:|---:|---:|---:|
| Crossing · 7410 | 8.875 → 10.380 s | +16.96% | 31.560 → 30.084 | −4.68% |
| Port · 7800 | 7.101 → 11.245 s | +58.36% | 30.163 → 30.078 | −0.28% |
| Tower · 8590 | 7.835 → 10.431 s | +33.13% | 33.275 → 30.044 | −9.71% |

All six timed runs completed. Modern sustained the 30 fps target on average, but every startup exceeded the 10% regression threshold. At the port, simulation replay took 7 ms and 6 ms respectively. The interval from replay completion to Metal initialization grew from about 5.48 to 9.40 seconds. This includes scene preparation in EvolvingSaver.swift. A separate startup sample showed ModernFrontage.place and fit repeatedly checking street masks through FieldSurface.Mask.intersects. Measure candidate rejection and intersection costs before changing placement order. The sample does not isolate the full delay.

Two additional port launches (one sampled, one unsampled) initialized Metal but timed out waiting five seconds for a presentation. The desktop was confirmed locked on the repeat. Neither launch contributed to the six timed runs. Repeat with an unlocked display after addressing startup.

## Release decision

Hold for startup work and renewed measurements. The proposed change spans 45 source files, 17 asset files, six scripts and 371 review files. Its size and script changes exclude automatic merge. Require current-head review, macOS build and detection checks, then verify the landed build before sign-off.
