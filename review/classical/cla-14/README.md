# Classical release acceptance

The Bronze release at `fc76e2cdd1cd86b68750c37d227a4243c3bcdd3e` is on the left. The repaired Classical runtime is on the right. Each pair uses the same saved camera, seed, year, hour, weather, animation time and viewport.

## Matched Metal gallery

| Settlement and camera | Daylight | Dusk | Rain |
|---|---|---|---|
| Belfell, seed 10, street | [Daylight](inland-street-daylight.jpg) | [Dusk](inland-street-dusk.jpg) | [Rain](inland-street-rain.jpg) |
| Belfell, seed 10, overhead | [Daylight](inland-overhead-daylight.jpg) | [Dusk](inland-overhead-dusk.jpg) | [Rain](inland-overhead-rain.jpg) |
| Belfell, seed 10, island | [Daylight](inland-island-daylight.jpg) | [Dusk](inland-island-dusk.jpg) | [Rain](inland-island-rain.jpg) |
| Galebridge, seed 1, street | [Daylight](port-street-daylight.jpg) | [Dusk](port-street-dusk.jpg) | [Rain](port-street-rain.jpg) |
| Galebridge, seed 1, overhead | [Daylight](port-overhead-daylight.jpg) | [Dusk](port-overhead-dusk.jpg) | [Rain](port-overhead-rain.jpg) |
| Galebridge, seed 1, island | [Daylight](port-island-daylight.jpg) | [Dusk](port-island-dusk.jpg) | [Rain](port-island-rain.jpg) |

All six rows use year 2750. The other comparisons cover [Beladale in 2010](early-beladale.jpg), [Norimton in 3490](late-norimton.jpg), and [Corewatch in 3510](medieval-corewatch.jpg). [Saved views](views) can be replayed in the CLI or Timeline.

The transition fixture closes the loop with the exact [Bronze and Medieval retention checks](../cla-13/README.md).

### Open a saved view on the Mac

From the repository root, launch the installed Timeline with a saved camera.

```sh
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/classical/cla-14/views/port-street-daylight.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Installed macOS build

`./Scripts/verify.sh` ran the native build, world compatibility, archive transfer, saver and lifecycle checks, and all three era renders. `./Scripts/install.sh` installed the candidate. The installed saver and both bundled copies matched the built executable. The installed saver drew 39 frames in a 1.5-second launch smoke test. Player opened year 2010. Timeline passed its native navigation check. The initial run captured six saved scenes. The follow-up recaptured the Belfell street and Galebridge overhead views in the table.

| Timeline location | Installed screenshots |
|---|---|
| Belfell | [Bath and water basin](timeline-inland-street-daylight.jpg) · [Town overhead at dusk](timeline-inland-overhead-dusk.jpg) |
| Galebridge | [Landing in rain](timeline-port-street-rain.jpg) · [Approach overhead](timeline-port-overhead-daylight.jpg) |
| Early and late Classical | [Beladale in 2010](timeline-early-beladale.jpg) · [Norimton in 3490](timeline-late-norimton.jpg) |

Two fresh Blender exports each produced 19 identical Classical meshes. Every mesh also matched the shipped runtime file. The export ran outside the app build.

The close waterfront view shows the stepped shoreline in both builds. The [matched repair view](galebridge-repair.jpg) compares the original Classical candidate on the left to the repair on the right. The detached paving segment is gone. The cargo approach still connects the landing to the town.

The renderer reuses intermediate cuts and builds independent groups of street patches in parallel. Overlapping patches keep their original evaluation order. Short clipped sections still draw when their submitted faces meet nearby paving or an approach road. Sections without a connection need at least 15 m of span to stand alone.

## Determinism and river geometry

All 44 paired checks passed across seeds 1–11 at years 2750 and 3510 (88 CLI runs). Both versions repeated deterministically. All 44 candidate checks were repeated after the repair and compared with the 44 saved Bronze results. The per-seed report was byte-identical to the initial report. All 22 seed/year pairs kept the same settlement counts, submitted terrain hashes and river mesh hashes. There were zero static wet-footprint violations. The only changed river diagnostic was nearest static object clearance, which increased in nine Classical cases as footprints moved. The shared geometry comparison excludes that one numeric field and preserves both values in the per-seed report.

Classical building counts and aggregate scene hashes differ in all 11 Classical cases. The candidate replaces dense fallback buildings with smaller groups of individually fitted houses, paths and civic works. Medieval building counts and aggregate hashes match the baseline in this diagnostic. The continuity fixture independently checks the submitted retained wall pieces.

- [Paired command results](check-matrix.tsv)
- [Per-seed hashes and placement differences](seed-results.tsv)

## Targeted fixtures

All 15 release fixtures passed, including roof and foundation support, forum and gate approaches, downhill supply, the port and bath, shop and dock props and work loops, cart clearance and suppression, the late arena, and both era transitions. [Fixture results](fixtures.tsv)

## Initial native display performance

Measured on the Apple M3 Pro at 2560 × 1600. The same native harness loaded the two saver bundles at the same saved weather and camera with animation running. Time to first actual Metal presentation is separate from the 60-second presentation count. [Raw measurement values](native-performance.tsv)

| View and run order | Bronze first display | Classical first display | Bronze fps | Classical fps |
|---|---:|---:|---:|---:|
| Belfell, initial | 13.91 s | 43.28 s | 19.46 | 16.15 |
| Galebridge, initial | 20.60 s | 23.09 s | 27.24 | 33.25 |
| Belfell, Classical first | 10.71 s | 15.77 s | 32.17 | 32.11 |

The initial run coincided with heavy system swapping. The reverse-order inland repeat met the 30 fps target on both builds, with a 0.16% Classical frame-rate decrease. The startup difference persisted. The inland repeat added 5.06 seconds (+47.21%). The port added 2.50 seconds (+12.13%). Corewatch at year 3510 added 1.94 seconds (+21.30%) in a separate launch check with a four-second presentation window.

A separate Galebridge startup profile collected 449 main-thread samples during scene build. Classical street generation accounted for 306, including 213 in polygon clipping and 57 in draping onto submitted terrain triangles. In the less pressured inland repeat, the interval from simulation replay to renderer readiness rose from 2.43 to 7.81 seconds. The release gate remains open for startup. Optimizing this path requires preserving the pavement clearance, submitted triangle support, and deterministic layouts checked above.

## Native performance after the paving repair

Replayed the same views on the same Mac with the repaired candidate first in each pair. Both 60-second runs cleared 30 fps. The measured startup difference still exceeds 10%. [Matched repair measurements](repair-performance.tsv)

| View | Bronze first display | Classical first display | Bronze fps | Classical fps |
|---|---:|---:|---:|---:|
| Belfell | 8.36 s | 10.88 s | 33.24 | 32.31 |
| Galebridge | 8.03 s | 12.37 s | 34.65 | 35.01 |
| Corewatch, 4-second launch check | 6.01 s | 7.85 s | 31.25 | 32.08 |

The candidate showed its first frame sooner than in the initial runs. The repaired Belfell scene took 4.30 seconds from replay to renderer readiness, compared with 7.81 seconds in the initial candidate repeat. Against the matched Bronze run, first display still took 2.52 seconds longer in Belfell and 4.34 seconds longer in Galebridge. In a follow-up Belfell profile, the main thread spent 62 of 178 scene-build samples waiting in street generation and 37 in the aqueduct stage.

## Release status

The repaired build is installed for testing. Galebridge’s detached paving is fixed. The PR remains in draft while the startup regression is open. The existing trusted auto-merge eligibility excludes this branch because of the file count and Blender authoring scripts. Use the protected maintainer release path after startup is resolved, an exact-head clean review and required CI pass, and the release is verified from `main`.
