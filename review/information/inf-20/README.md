# INF-20 · After dark and through the seasons

Open the installed Timeline from the repository root. The view starts at a seed 5 crossing in year 8610 at 21:00. Substitute any name from the gallery for rain. Remove EVOLVING_PLAY_REVIEW to hold the saved frame.

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 \
EVOLVING_REVIEW_VIEW="$PWD/review/information/inf-20/views/rain.json" \
"$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Gallery

Each comparison shows INF-19 (4b5b6d0) on the left and INF-20 on the right. The comparison script checked the saved camera, time, weather and viewport by comparing both renderers' view.json files before pairing the images.

| View | Matched native frames | Installed Timeline |
|---|---|---|
| Seed 5 crossing | [Day](day.jpg) · [Dusk](dusk.jpg) · [Night](night.jpg) | [Night](installed-night.jpg) |
| Same crossing at 21:00 | [Rain](rain.jpg) · [Snow](snow.jpg) | [Rain](installed-rain.jpg) · [Snow](installed-snow.jpg) |
| Seed 5 garden | [Summer](summer.jpg) · [Autumn](autumn.jpg) · [Winter](winter.jpg) | [Autumn](installed-autumn.jpg) |
| Seed 7 towers | [Evening](skyline.jpg) | [Evening](installed-skyline.jpg) |

The street fixtures use the existing Modern lamp design, fitted after Information Age street and building placement. Each bulb lights nearby surfaces through a grid lookup. The light pools approximate illumination without individual shadow maps. Rain adds a reflection on the road. Snow coverage follows current snowfall and leaves tracks on the road. It does not accumulate in the simulation.

The new room lighting targets the authored Information Age homes, shops and towers. A stable facade pattern selects warm and cool rooms. The occupancy threshold rises from 22% to 78% in the evening and falls again by midnight. The existing season value drives the garden colour, so the same intermediate value also appears on the return to summer.

## Repeat the lamp check

```sh
set -eu
out=$(mktemp -d)
for seed in 1 2 3 4 5 6 7 8 9 10 11; do
  sed "s/\"seed\": 7/\"seed\": $seed/" review/information/inf-20/views/skyline.json > "$out/$seed.json"
  EVOLVING_DEV=1 EVOLVING_INF20_CHECK=1 build/bin/civheadless riverreview "$out/$seed.json" "$out/$seed" --no-ids
done
```

Use EVOLVING_INF20_CHECK=empty outside the Information Age to check that its grid and fixture plan have been cleared. Other eras may supply their own lighting.

## Verification on Apple M3 Pro

- Scripts/verify.sh built the apps and passed the bundle, world upgrade, transfer, lifecycle and rendering checks. The bundle presented 48 frames in the 1.5-second smoke test. Sustained frame timing belongs to the final release check.
- Scripts/install.sh completed. The installed saver, Companion, Timeline and Player matched their build directories. Timeline navigation passed, Player initialized Metal and the five Timeline captures above were inspected alongside all nine comparisons.
- At year 8610 the INF-03 through INF-20 checks ran on seeds 1–11. Across those worlds 896 submitted lamps passed, with 69–94 per seed. Development and release counts and the first eight reported bulb positions per seed matched. Prior placement diagnostics for streets, homes, gardens, services and transport matched INF-19.
- Seed 5 passed at years 8600, 9300 and 9999 and omitted Information Age lighting at 8599 and 10000. The MOD-20 rain check passed with 142 lamps. The Harimfell café check passed.
- At year 8610 seed 5, repeated determinism hashes matched INF-19 for geometry (7341df08fbfe1de3), river mesh (1134cbd3a63cc7aa) and submitted terrain (2df1adc948a24336).
