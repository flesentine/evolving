# INF-16 · Public facilities

A neighbourhood clinic terminates one eligible Information Age street. A public library can occupy a second street end at least 40 m away. These are visual additions. They have no effect on health, education, population or simulation history.

The clinic has a teal medical sign, a low roof and a shaded entrance. The library has a book sign, brick walls and an upper reading room with timber fins. Both use the existing static instance and paving batches.

## Inspect in the installed Timeline

From the repository root, open seed 5 at year 8610. Use library.json or district.json for the other cameras.

```sh
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/information/inf-16/views/clinic.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

| View | Before and after | Installed Timeline |
|---|---|---|
| Clinic | [Matched pair](clinic.jpg) | [Entrance](installed-clinic.jpg) |
| Library | [Matched pair](library.jpg) | [Frontage](installed-library.jpg) |
| District | [Matched pair](district.jpg) | [Street connection](installed-district.jpg) |

## Repeat the geometry checks

```sh
EVOLVING_DEV=1 EVOLVING_INF16_CHECK=1 build/bin/civheadless riverreview \
  review/information/inf-16/views/clinic.json build/inf-16 --no-ids
```

The strict check requires both buildings. The matrix mode allows omissions. For each submitted building the check compares the static transforms and colours to the plan, probes 357 points on the foundation, checks the street connection across three lanes and measures the threshold at three points. It also checks livestock exclusion and repeats the fit with an occupied site to verify rejection. The walk is a visual route to a closed doorway. There is no indoor navigation.

```sh
set -eu
out=$(mktemp -d)
for seed in 1 2 3 4 5 6 7 8 9 10 11; do
  sed "s/\"seed\": 5/\"seed\": $seed/" review/information/inf-16/views/clinic.json > "$out/$seed.json"
  EVOLVING_DEV=1 EVOLVING_INF16_CHECK=matrix build/bin/civheadless riverreview \
    "$out/$seed.json" "$out/seed-$seed" --no-ids
done
```

## Results at year 8610

All 11 release seeds reproduced the development placements. Each had a clinic and all except seed 3 had a library. The recorded placement coordinates from INF-15 stayed unchanged. The seed 5 determinism run repeated the previous river mesh hash `1134cbd3a63cc7aa` and submitted terrain hash `2df1adc948a24336`.

Build, verification, installation and Timeline navigation passed. The installed bundles matched the build. Player and Timeline launched with Metal. The three pairs above use matching camera records from the INF-15 baseline and this release build. The oversized pedestrian visible in the district comparison predates these facilities and remains for INF-17.
