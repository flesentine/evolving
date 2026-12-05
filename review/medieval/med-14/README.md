# Medieval release acceptance

The merged Classical release at `9cc857b2fe5b51dccb4e6bf04141515c7cc2d4ff` is on the left. The Medieval runtime at `ee331159d5f087647138968128363ae5a924de53` is on the right. Each comparison uses identical saved view settings. The inland gallery shows Ravodale in year 4900. The port gallery shows Galebridge in year 4250. Both use seed 1.

## Matched Metal gallery

| Scene | Daylight | Dusk | Rain |
|---|---|---|---|
| Ravodale street | [Daylight](inland-street-daylight.jpg) | [Dusk](inland-street-dusk.jpg) | [Rain](inland-street-rain.jpg) |
| Ravodale overhead | [Daylight](inland-overhead-daylight.jpg) | [Dusk](inland-overhead-dusk.jpg) | [Rain](inland-overhead-rain.jpg) |
| Ravodale island | [Daylight](inland-island-daylight.jpg) | [Dusk](inland-island-dusk.jpg) | [Rain](inland-island-rain.jpg) |
| Galebridge street | [Daylight](port-street-daylight.jpg) | [Dusk](port-street-dusk.jpg) | [Rain](port-street-rain.jpg) |
| Galebridge overhead | [Daylight](port-overhead-daylight.jpg) | [Dusk](port-overhead-dusk.jpg) | [Rain](port-overhead-rain.jpg) |
| Galebridge island | [Daylight](port-island-daylight.jpg) | [Dusk](port-island-dusk.jpg) | [Rain](port-island-rain.jpg) |

[Early Medieval Corewatch](early-daylight.jpg) tests year 3510. [The transition gallery](../med-13/README.md) shows the retained landmarks on both sides of the era.

Whole-island heavy rain obscures most land detail in both builds. The [moderate-rain comparison](island-moderate-rain.jpg) shows the terrain through the haze. Street and overhead rain views keep the buildings and approaches visible.

From the repository root, open the Galebridge loading view in the installed Timeline.

```sh
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/medieval/med-14/views/port-street-daylight.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Determinism and rivers

All 44 paired checks passed across seeds 1–11 at years 4250 and 5010. Each build repeated deterministically. All 22 seed/year pairs kept the same settlement counts, river mesh hashes, and submitted terrain hashes. Both builds reported zero static wet-footprint violations. Nearest object clearance was the only river diagnostic to change. The per-seed report preserves the two values alongside the intentional building-placement differences.

- [Paired check results](check-matrix.tsv)
- [Per-seed hashes and clearance](seed-results.tsv)

Two fresh Blender exports matched all 19 shipped Medieval meshes byte for byte.

## Installed build

`./Scripts/verify.sh` passed world compatibility, archive transfer, saver and lifecycle checks, and all three era renders. `./Scripts/install.sh` installed the candidate. The installed saver and both apps’ bundled saver executables matched the build. Timeline passed its navigation check. The installed saver presented 48 frames in its 1.5-second launch smoke test.

## Targeted checks

All 14 targeted fixtures passed on the candidate. The checks cover houses and streets, parish grounds, gates, crofts, the Galebridge quay, work props and loops, dry animal and cart routes, the late manor on two seeds, and both era transitions. [Fixture results](fixtures.tsv)

## Startup investigation

The initial candidate sustained 39.43 fps at Ravodale and 35.46 fps at Galebridge. First display took 13.45% and 22.93% longer than the matched Classical runs. Reversing run order with a four-second presentation window reproduced the startup difference. The inland sampler attributed 37 samples to farm fitting, 23 to house fitting, and 17 to parish fitting on the main thread. River-footprint intersection accounted for 19 samples during the farm envelope check.

The final candidate filters disjoint water triangle bounds before clipping and checks existing plot reservations before evaluating river setbacks. The check retains the same submitted triangles and distances for every remaining candidate. The 44 candidate matrix outputs matched the initial candidate byte for byte. All 14 targeted fixtures passed again. The river fixtures and all 11 seed-2336 diagnostics passed, with zero submitted static wet-footprint violations.

Sixteen of the 19 main gallery PNGs matched byte for byte. In the three remaining images, the largest difference covered 5,433 of 1,296,000 pixels, with a maximum change of 8 levels per colour channel. Two island views differed at 65 and 10 pixels, respectively. The early view also varied on repeat rendering, while its terrain, river mesh, and placement diagnostics stayed identical. The moderate-rain still matched byte for byte.

- [Initial native timing](initial-native-performance.tsv)
- [Render parity](render-parity.tsv)
- [Year 2336 river regression](river-2336-results.tsv)

The fixed overhead river [water view](river-normal.jpg) and [terrain and paint isolation](river-paint.jpg) matched the initial candidate PNGs byte for byte. The installed Player rendered year 5010. The final installed Timeline captured [early Corewatch](installed/early-daylight.jpg), [the Ravodale manor](installed/inland-street-daylight.jpg), [its court at dusk](installed/inland-overhead-dusk.jpg), [Galebridge in rain](installed/port-street-rain.jpg), and [the loading lane from above](installed/port-overhead-daylight.jpg).

## Final native performance

Both builds ran the same saved scene for 60 seconds on the Apple M3 Pro at 2560 × 1600. Baseline ran first in each pair. First display measures the first actual Metal presentation. The sustained fps column uses the 60-second presentation count.

| Scene | Classical first display | Medieval first display | Classical fps | Medieval fps |
|---|---:|---:|---:|---:|
| Ravodale | 3.96 s | 3.28 s | 30.16 | 38.85 |
| Galebridge | 3.87 s | 3.03 s | 29.99 | 38.26 |

The final Medieval build cleared 30 fps and improved first display by 17.30% inland and 21.89% at the port. [Final presentation timings](native-performance.tsv)

## Release status

MED-14 passes local acceptance. The protected maintainer path applies because the release includes authoring scripts and exceeds the auto-merge file limit. Epic 6 closes after clean review, the required CI checks for the exact PR head, and verification of the landed build on `main`.
