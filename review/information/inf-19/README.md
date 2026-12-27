# INF-19 · Garden life

Information Age readers use the oak benches already placed in planted squares. Their shoes meet the rendered paving and the page turns every six seconds. Rock pigeons walk ten short steps, peck twice and turn on the paved strip across from the bench. A complete return trip takes twelve seconds.

Garden coordinates and the world seed control occupancy and animation phase. Up to 16 eligible squares receive a reader, a pigeon or both. The central pedestrian lane stays open. Grazing animals now avoid the planted squares. These activities are visual and leave population and simulation history unchanged.

## Inspect the installed Timeline

From the repository root, open seed 5 at year 8610. Use reader.json to watch the page turn, or remove EVOLVING_PLAY_REVIEW to freeze a saved frame.

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 \
EVOLVING_REVIEW_VIEW="$PWD/review/information/inf-19/views/forage.json" \
"$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

| View | Matched INF-18 and INF-19 | Installed Timeline |
|---|---|---|
| Planted square | [Comparison](garden.jpg) | [Garden](installed-garden.jpg) |
| Bench | [Comparison](reader.jpg) | [Reader](installed-reader.jpg) |
| Cross path | [Comparison](pigeon.jpg) | [Pigeon](installed-pigeon.jpg) |

## Repeat the geometry checks

```sh
set -eu
out=$(mktemp -d)
for seed in 1 2 3 4 5 6 7 8 9 10 11; do
  sed "s/\"seed\": 7/\"seed\": $seed/" review/information/inf-05/views/skyline.json > "$out/$seed.json"
  EVOLVING_DEV=1 EVOLVING_INF19_CHECK=1 build/bin/civheadless riverreview \
    "$out/$seed.json" "$out/seed-$seed" --no-ids
done
```

The saved-frame check compares submitted instance transforms and colours to replay. It checks the bench top, shoe support, livestock exclusion and pigeon foot contact against submitted geometry. The cycle check generates 193 poses per pigeon over twelve seconds and tests lane clearance, dry paving, foot support and the beak height at a peck in each direction. The reader check compares page positions on opposite sides of the spine.

## Installed playback

[Before the turn](installed-start.jpg) · [Turning](installed-middle.jpg) · [Walking back](installed-end.jpg) · [Saved peck pose](installed-peck.jpg)

The first three frames are from live Timeline playback. The last uses peck.json at the lowest point of the first peck. The installed bundles matched the build and Player launched with Metal.

## Results

The year-8610 release run reproduced development placements across 11 seeds, covering 113 readers, 118 pigeons and 22,774 generated pigeon poses. INF-01 and INF-03 through INF-18 passed. Earlier recorded placement coordinates and the seed 5 river and terrain hashes matched INF-18.

Separate seed 5 opens confirmed garden activity at 8600, 9300 and 9999 and no Information Age garden instances at 8599 and 10000. The seed 9 Modern leisure regression passed at 7800. Build, verification, installation and native Timeline navigation passed.
