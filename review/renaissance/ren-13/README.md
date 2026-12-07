# Renaissance release acceptance

The landed Medieval release at `f33a9a686ce82fc573320904a0d12c23936a9abe` is on the left. The Renaissance runtime at `de9f94fd419245193e0e6b2d91d4e71f94c38dd6` is on the right. Each pair uses the same seed, camera, hour, weather, and animation time.

## Matched Metal gallery

| Scene | Daylight | Dusk | Rain |
|---|---|---|---|
| Inland street | [Daylight](workshop-street-daylight.jpg) | [Dusk](workshop-street-dusk.jpg) | [Rain](workshop-street-rain.jpg) |
| Inland approach | [Daylight](inland-street-daylight.jpg) | [Dusk](inland-street-dusk.jpg) | [Rain](inland-street-rain.jpg) |
| Inland overhead | [Daylight](inland-overhead-daylight.jpg) | [Dusk](inland-overhead-dusk.jpg) | [Rain](inland-overhead-rain.jpg) |
| Inland island | [Daylight](inland-island-daylight.jpg) | [Dusk](inland-island-dusk.jpg) | [Rain](inland-island-rain.jpg) |
| Port street | [Daylight](port-street-daylight.jpg) | [Dusk](port-street-dusk.jpg) | [Rain](port-street-rain.jpg) |
| Port overhead | [Daylight](port-overhead-daylight.jpg) | [Dusk](port-overhead-dusk.jpg) | [Rain](port-overhead-rain.jpg) |
| Port island | [Daylight](port-island-daylight.jpg) | [Dusk](port-island-dusk.jpg) | [Rain](port-island-rain.jpg) |

The release cameras also cover [early Renaissance at 5010](early-daylight.jpg), [the coast at 5600](middle-daylight.jpg), and [the inherited mill at 6210](industrial-daylight.jpg).

Open a review camera in the installed Timeline from the repository root.

```sh
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/renaissance/ren-13/views/port-street-daylight.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Validation

All 44 paired checks passed for seeds 1–11 at years 5600 and 6210. Settlement counts, river meshes, and submitted terrain hashes matched, and the two builds produced identical river diagnostics. Renaissance house placement intentionally changed the city geometry at year 5600. The submitted mill and waterfront have separate geometry checks.

[Paired matrix](check-matrix.tsv) · [Per-seed results](seed-results.tsv) · [Fixture results](fixtures.tsv)

Build, verification, and installation passed. The installed saver presented 51 frames in its short smoke test. Player and Timeline launched, and Timeline passed its navigation check. Installed captures include the [inland district](installed/inland-overhead-daylight.jpg), [rain at the quay](installed/port-street-rain.jpg), and [Industrial mill](installed/industrial-daylight.jpg).

All ten targeted fixtures passed. The corrected traffic fixture verified the cart ox and pasture cattle together in their shared draw batch, along with the boat, axle, berth, and lane checks.

## Native performance

Both builds rendered the same saved scene on the Apple M3 Pro at 2560 × 1600. The two Renaissance scenes ran for 60 seconds. The Industrial view used a four-second window to check first display. Frame rates come from actual Metal presentations.

| View | Year | Window | Baseline first display | Candidate first display | Baseline fps | Candidate fps |
|---|---:|---:|---:|---:|---:|---:|
| Inland approach | 6190 | 60 s | 4.76 s | 6.73 s | 30.54 | 57.56 |
| Port landing | 5750 | 60 s | 5.26 s | 5.68 s | 30.04 | 32.80 |
| Industrial mill | 6210 | 4 s | 2.74 s | 6.99 s | 29.94 | 31.68 |

Both Renaissance views met the sustained 30 fps target. In reverse-order runs, first display remained slower inland (4.40 → 5.67 s) and in Industrial (2.80 → 7.92 s). The port delay grew from 8% in the original pair to 24% in reverse order.

Native startup samples showed Renaissance layout work and earlier Classical and Medieval landmark reconstruction on the main thread. In the Industrial sample, the renderer spent 360 samples in the first Industrial boundary replay, split between preparing the earlier layouts (165) and building the year-6199 source layout (195). The candidate skips source-year livestock and draw uploads once landmark placement is known. The exact-transition fixture still passes. The remaining first-display cost is visible in both run orders.

[Presentation timing](native-performance.tsv) · [Reverse-order first-display timing](reverse-startup.tsv)

## Release

[PR #57](https://github.com/flesentine/evolving/pull/57) carries this gallery and the tested runtime. The authoring scripts require the protected maintainer path. Epic 6 closes after review, the required checks, and verification of the landed build.
