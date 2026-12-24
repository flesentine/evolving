# MOD-15 · Electricity and pylons

A short local distribution line with four braced steel pylons, three suspended conductors and a transformer bank at each end. The line is visual. It does not simulate generation, demand or a town-wide power network.

## Explore in Timeline

From the project root, launch the installed Timeline with the saved seed 9 camera. Change transformer.json to line.json, overhead.json or dusk.json to try another angle.

```sh
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/modern/mod-15/views/transformer.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Matched views

Each pair shows the local MOD-14 build at left and MOD-15 at right. Seed 9, year 7800, same camera, weather and animation time. The pedestrian scale is tracked separately under MOD-17.

[Transformer](transformer.jpg) · [Town edge](line.jpg) · [Overhead](overhead.jpg) · [Dusk](dusk.jpg)

## Geometry and regression checks

```sh
EVOLVING_DEV=1 EVOLVING_MOD15_CHECK=1 build/bin/civheadless riverreview \
  review/modern/mod-15/views/transformer.json build/mod-15 --no-ids
```

The test reads the submitted instance buffer and verifies 8 terrain contacts, 12 insulator tops, 72 cable segments, joint gaps within 1 mm and sampled wire clearance of at least 6 m. The planner reserves one dry corridor per eligible island, checking existing structures, roads, trees, fields, water, banks and the low flight path.

- At year 7800, seeds 1–11 each submitted 190 parts. Minimum sampled clearance across the set was 10.01 m. Railway, airport and factory checks passed for all 11, plus port checks on 8 and 10.
- Seed 9 passed at years 7400 and 8599. For the same view at years 7399 and 8600, EVOLVING_MOD15_CHECK=empty confirmed no submitted line.

## Installed Timeline

[Transformer close-up](installed-transformer.jpg) · [Distribution line](installed-line.jpg)

The build, verification, installation and native navigation checks passed. The bundle smoke test presented 47 frames in 1.5 seconds. This is not a sustained performance measurement. Inspected both installed Timeline windows. All four release renderer PNGs matched the development renders byte for byte.
