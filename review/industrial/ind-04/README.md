# IND-04 · Streets, yards, and crossings

Normal Industrial streets use the submitted terrain triangles, including where streets cross. The local network clips against banks, existing roads, rail, and buildings. The island roads and bridge geometry still use their existing renderer.

Housing placement checks for a continuous dry approach from each door landing to a rendered street. The terrace pair needs both approaches. The inherited watermill yard uses the same approach fitter and keeps its original mill geometry.

The saved cameras are carried forward from IND-03 for matched comparison. The diagnostic can be run from the repository root after building.

```sh
EVOLVING_IND04_CHECK=1 build/bin/civheadless riverreview \
  review/industrial/ind-04/views/mill-context.json \
  build/industrial-access-review
```

## Matched comparisons

IND-03 appears on the left, and IND-04 appears on the right. The camera, seed, year, weather, and animation time match.

[Terrace comparison](brick-terrace-street.jpg) · [Shop comparison](street-shop-street.jpg) · [Villa comparison](garden-villa-street.jpg) · [Mill context](mill-context.jpg) · [Mill-yard connection from overhead](mill-overhead.jpg)

## Native renderer checks

- Seed 1, year 6210 passed the submitted paving check. The diagnostic verified 153 connected door landings and the inherited mill-yard link. The terrain-following streets and approach meshes cleared the wet footprint.
- Direct open, scrub and jump matched for Industrial building transforms and approach endpoints. The retained mill kept its exact Renaissance transform.
- The bridge check verified 16 spans, 32 dry abutments and 449 vehicle-lane positions over water. Minimum deck clearance was 2.600 m, with zero uncovered wet strips or structure errors.

## Installed verification

Build, verification, and installation passed. The installed saver presented 49 frames in 1.5 seconds. Player rendered year 6772, and Timeline navigation passed. Both saved Timeline views rendered at year 6210. A short dry verge separates some terrace steps from the paving. [Installed terrace view](installed-terrace.jpg) · [Installed mill-yard view](installed-mill.jpg)

To open the saved mill-yard view from the repository root, run:

```sh
EVOLVING_DEV=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/industrial/ind-04/views/mill-overhead.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```
