# MED-04 · Market streets, yards, and lanes

Wider cobbled shoulders give pedestrians room beside the Medieval market street. Gravel footways link doors and stone steps to the street. Small packed-earth yards behind eligible homes have their own connections to the lane network. Existing landmarks, settlement centres, and the island roads set the layout.

The renderer fits each surface on the submitted terrain. It checks three traces across each walking route, keeps the footprint clear of walls, foundations, fields, and waterways, and skips a layout when those checks fail.

## Matched gallery

The MED-03 build is on the left. Both sides use the same saved view, weather, and animation time.

| View | Street | Overhead |
|---|---|---|
| Market shoulder | [Street](market-street.jpg) | [Overhead](market-overhead.jpg) |
| Door and lane | [Street](entrance-street.jpg) | [Overhead](entrance-overhead.jpg) |
| Rear yard | [Street](yard-street.jpg) | [Overhead](yard-overhead.jpg) |

[MED-03 town camera replayed on both builds](med03-town.jpg)

## Replay and test

Open **Evolving Timeline** from `~/Applications` and select Medieval. To load the exact street view from the repository root, run:

```sh
EVOLVING_DEV=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/medieval/med-04/views/entrance-street.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

```sh
./Scripts/verify.sh
build/bin/civheadless medievalspaces build/med-04-views
build/bin/civheadless medievalhouses build/med-04-house-regression
build/bin/civheadless classicaltransitioncheck build/med-04-wall-regression 8
```

## Validation

| Seed 1 year | Market shoulders | Entrance links | Rear yards | Submitted faces |
|---|---:|---:|---:|---:|
| 3510 | 27 | 33 | 17 | 2,835 |
| 4250 | 30 | 45 | 22 | 3,509 |
| 4990 | 35 | 62 | 30 | 4,310 |

The three sampled tracks passed at each join, including the short sections that run from the doorsteps through the eaves. The submitted triangles matched terrain height plus the specified 4 cm surface relief to within 8 mm and cleared water, banks, and fields. Replaying the years reproduced the route and paving geometry exactly. The house and retained Classical wall regressions passed. Submitted river and terrain hashes matched MED-03 for seed 1 at years 3510 and 5010.

Build, verify, and install passed. Player launched, Timeline navigation passed, and the installed Timeline rendered all three saved street views on Metal. The Mac display was locked during window capture. The matched gallery uses native-renderer stills. The installed saver presented 48 frames in its 1.5-second smoke test.
