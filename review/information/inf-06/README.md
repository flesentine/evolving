# INF-06 · Neighbourhood greens and walking routes

Each pair shows INF-05 on the left and INF-06 on the right, using the same seed 7, year 8610 camera and time.

[Blocks](blocks.jpg) · [Pocket green](square.jpg) · [Garden](garden.jpg) · [Park](park.jpg) · [Grove](grove.jpg) · [Pedestrian shortcut](path.jpg)

## Placement

The plan adapts public space to building density. It keeps settlement centres, existing buildings, frontage reservations and road geometry. A site with fewer than 16 building origins within 35 m can take a 10 × 9 m garden. The next pass fits 6 × 5 m greens on remaining sites, with entrances at least 24 m apart. Both sizes include planting, a seat and a 1.6 m access path. The layout uses the submitted terrain, clipped streets and wet footprints. Walking links cross suitable short breaks between street ends. An isolated road ending in open land can still stop there.

## Replay

From the project root, after building and installing, open one native view or run the combined geometry checks.

```sh
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/information/inf-06/views/square.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"

EVOLVING_DEV=1 EVOLVING_INF06_CHECK=1 EVOLVING_INF05_CHECK=1 EVOLVING_INF04_CHECK=1 EVOLVING_INF03_CHECK=1 \
  build/bin/civheadless riverreview review/information/inf-06/views/blocks.json build/inf-06 --no-ids
```

## Validation

The development build passed seeds 1–11 at year 8610 with all four frontage and neighbourhood checks enabled. Each row counts compact greens, larger gardens, trees and shortcuts respectively. The check matches indexed paving faces against submitted buffers, tests trunk origins against terrain, and checks access across the path width and against submitted structures.

| Seed | Greens | Gardens | Trees | Shortcuts |
|---:|---:|---:|---:|---:|
| 1 | 40 | 9 | 116 | 56 |
| 2 | 63 | 16 | 190 | 62 |
| 3 | 29 | 4 | 74 | 35 |
| 4 | 49 | 8 | 130 | 30 |
| 5 | 46 | 7 | 120 | 49 |
| 6 | 57 | 6 | 138 | 58 |
| 7 | 52 | 11 | 148 | 63 |
| 8 | 42 | 11 | 128 | 51 |
| 9 | 60 | 11 | 164 | 45 |
| 10 | 58 | 7 | 144 | 23 |
| 11 | 59 | 15 | 178 | 31 |

The release executable passed the same 11 seeds, matching the development coordinates for every garden, shortcut and tower. Seed 7 also passed neighbourhood checks in years 9300 and 9990. Build, verification, installation, year 8610 determinism, the reference café, Modern shops and the Modern transition checks passed.

All six pairs are native headless renders. The installed apps and saver matched the build. Player and Timeline initialized Metal, and Timeline passed navigation checks. Oversized pedestrians and animals are visible in the comparisons and remain separate work.

## Installed Timeline — Pass

The installed Timeline bundle matched the build for `68c0201`. All six captures at seed 7, year 8610 matched the reference layouts on visual inspection. The app adds controls and uses the window aspect ratio. The two sizes of planted space, seating, clear entrances and the paved shortcut were visible. The native navigation check passed.

[Blocks](installed-blocks.jpg) · [Pocket green](installed-square.jpg) · [Garden](installed-garden.jpg) · [Park](installed-park.jpg) · [Grove](installed-grove.jpg) · [Pedestrian shortcut](installed-path.jpg)
