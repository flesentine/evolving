# INF-17 · Information Age pedestrians

The ordinary Information Age used a 4.4 m base scale for adult walkers and workers. The development-only INF-01 café already had its own compact figures. That staged scene remains separate.

The new figures use the Modern articulated walk with a contemporary palette, contrasting trainer soles, drawcord hoodies, jackets, backpacks and reflective workwear. Adults measure 1.63–1.81 m and children 1.28 m. Walkers use garden paths, civic approaches, suitable entrance links and selected work routes. The visual count depends on available routes and leaves simulated population unchanged.

## Inspect in Timeline

From the repository root, open the installed Timeline on seed 5 at year 8610. Omit EVOLVING_PLAY_REVIEW to freeze the matched frame. Substitute library.json or street.json for the closer views.

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 \
EVOLVING_REVIEW_VIEW="$PWD/review/information/inf-17/views/district.json" \
"$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

| Camera | Matched INF-16 and INF-17 | Installed Timeline |
|---|---|---|
| District | [Street and garden](district.jpg) | [District](installed-district.jpg) |
| Library | [Doorway scale](library.jpg) | [Approach](installed-library.jpg) |
| Street | [Hoodie and trainers](street.jpg) | [Close-up](installed-street.jpg) |

The first two cameras repeat the INF-16 views. The close-up follows a new garden route. The same patch of ground can be empty in the baseline because the old walkers followed a different grid.

## Repeat the checks

```sh
set -eu
out=$(mktemp -d)
for seed in 1 2 3 4 5 6 7 8 9 10 11; do
  sed "s/\"seed\": 7/\"seed\": $seed/" review/information/inf-05/views/skyline.json > "$out/$seed.json"
  EVOLVING_DEV=1 EVOLVING_INF17_CHECK=1 build/bin/civheadless riverreview \
    "$out/$seed.json" "$out/seed-$seed" --no-ids
done
```

The check compares uploaded colours and transforms to replay, rejects duplicate legacy bodies, tests crown heights and wet ground, and requires at least one supporting sole within 1 mm of its surface. It checks the captured pose. Use EVOLVING_INF17_CHECK=empty outside the era to check for stale instances.

## Results

At year 8610 the 11 release seeds matched development. The checks covered 856 figures, with 47–102 per island and all seven styles in each frame. The INF-01 reference and INF-03 through INF-16 regressions passed. Recorded placement coordinates matched INF-16. Seed 5 repeated the INF-16 river and submitted terrain hashes.

Separate seed 5 opens checked Modern walkers at 8599, Information Age walkers at 8600, 9300 and 9999, and neither batch at 10000. Build, verification, installation and native Timeline navigation passed. Player and Timeline launched on Metal, and the installed bundles matched the build.
