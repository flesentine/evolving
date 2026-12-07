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

[Paired matrix](check-matrix.tsv) · [Per-seed results](seed-results.tsv) · [Initial fixture results](fixtures.tsv)

Build, verification, and installation passed. The installed saver presented 51 frames in its short smoke test. Player and Timeline launched, and Timeline passed its navigation check. Installed captures include the [inland district](installed/inland-overhead-daylight.jpg), [rain at the quay](installed/port-street-rain.jpg), and [Industrial mill](installed/industrial-daylight.jpg).

Nine targeted fixtures passed. The traffic fixture's dry route and berth checks passed, but its draw check still expected the cart ox to be the sole animal in its batch. The test now compares the complete batch, including the pasture cattle. The corrected fixture is pending a rerun.

## Performance and release

The display locked before the first timed baseline frame. The matched 60-second presentation runs and Industrial first-display comparison remain pending. The 51-frame smoke test is a separate launch check. The candidate narrows the Industrial source replay, and the exact-transition fixture still passes.

The release remains in draft. The authoring scripts require the protected maintainer path. Epic 6 requires review, CI, and verification of the landed build.
