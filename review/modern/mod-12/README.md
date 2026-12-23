# MOD-12 · Working coastal port

At year 7800, follow the paved lane to a small warehouse, a pile-supported landing and a yellow portal crane. The crane lifts a corrugated cargo box, rolls it out over the stern of a motor lighter and sets it down. The vessel clears the berth, travels 26 m offshore and backs in to unload. The 48-second loop is visual. There is no change to trade or settlement history.

## Matched views

MOD-11 is on the left, MOD-12 on the right. Both use identical seeded camera, weather and clock settings. The dark shoreline strip seen in the seed 8 baseline remains visible.

| View | Seed | Seconds |
|---|---:|---:|
| [Crane transfer](loading.jpg) | 8 | 4.6 |
| [Cargo aboard](berth.jpg) | 8 | 8 |
| [Under way](coaster.jpg) | 8 | 17 |
| [Overhead](overhead.jpg) | 8 | 22 |
| [Second harbour](harbour.jpg) | 10 | 5 |

## Watch in Timeline

Run from the repository root. Omit EVOLVING_PLAY_REVIEW to hold the saved frame.

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/modern/mod-12/views/berth.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Checks

```sh
EVOLVING_DEV=1 EVOLVING_MOD12_CHECK=1 build/bin/civheadless riverreview \
  review/modern/mod-12/views/harbour.json build/mod-12 --no-ids
```

The port needs a sheltered coast, a dry warehouse, connected paving, a supported pier and navigable water clear of river mouths and banks. A 0.45 m draft requires at least 0.25 m under the keel. The planner probes the swept area at half-metre intervals. The diagnostic reads the hull vertex buffer and submitted instances, checks for unpaired triangle edges and samples 481 times. A deliberately grounded approach must fail. EVOLVING_MOD12_EXPECT_EMPTY=1 is a separate test for saved views where the port should be absent.

## Installed review and results

[Loading](installed-loading.jpg) · [Under way](installed-coaster.jpg) · [Second harbour](installed-harbour.jpg) · [50 live Timeline frames](motion.jpg)

The close camera follows the berth, so the boat leaves the frame offshore and returns stern first. Use the overhead camera for the whole trip.

| Year 7800 | Result |
|---|---|
| Seed 8, town 21 | Working port, minimum sampled under-keel clearance 8.666 m |
| Seed 10, town 28 | Working port, minimum sampled under-keel clearance 1.066 m |
| Seeds 1–7, 9 and 11 | No eligible port found. Separate checks confirmed no residual landing, crane or cargo vessel. |

All five release views passed the geometry checks, including rejection of a grounded approach. Rail checks passed across all 11 seeds. Earlier Modern reference checks passed in development. Three development renders matched release byte for byte. Under way differed by one RGB level in one pixel and the second harbour differed by up to six levels in 8,440 pixels. The cross-build cause is unresolved. Both release images repeated byte for byte.

Build, verify, install, Timeline navigation and Player launch passed. The saver presented 53 frames during the 1.5-second smoke check. Sustained performance remains part of MOD-22.
