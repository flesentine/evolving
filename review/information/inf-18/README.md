# INF-18 · Daily routines

Three existing adult outfits have short, repeating actions. The blue hoodie takes a phone call, the dark jacket lifts a takeaway cup and the backpack wearer checks a wristwatch. Children, shoppers carrying purchases and workers moving crates retain their existing poses. A route's seeded phase and the saved animation clock control each gesture. Walking speed, routes and simulation history are unchanged.

## Installed Timeline

Run from the project root to watch the call at normal speed. Substitute coffee.json or watch.json for the other views. Remove EVOLVING_PLAY_REVIEW to freeze the saved pose.

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 \
EVOLVING_REVIEW_VIEW="$PWD/review/information/inf-18/views/call.json" \
"$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

| Routine | INF-17 and INF-18 at the same time | Installed Timeline |
|---|---|---|
| Phone call | [Comparison](call.jpg) | [Call](installed-call.jpg) |
| Takeaway coffee | [Comparison](coffee.jpg) | [Sip](installed-coffee.jpg) |
| Wristwatch | [Comparison](watch.jpg) | [Watch](installed-watch.jpg) |

## Reproduce the checks

```sh
set -eu
out=$(mktemp -d)
for seed in 1 2 3 4 5 6 7 8 9 10 11; do
  sed "s/\"seed\": 7/\"seed\": $seed/" review/information/inf-05/views/skyline.json > "$out/$seed.json"
  EVOLVING_DEV=1 EVOLVING_INF18_CHECK=1 build/bin/civheadless riverreview \
    "$out/$seed.json" "$out/seed-$seed" --no-ids
done
```

The saved-frame test reads the submitted pedestrian batch and compares all transforms and colours to replay. It measures prop distance from the hand, dial orientation, arm length and joint continuity. It repeats those geometry checks on 49 generated poses per active routine over a full cycle and requires a change in hand height of more than 35 cm at reference scale. The phone loop lasts 12 seconds. Coffee and watch loops last 9 seconds.

## Results

All 11 release seeds reproduced the development results at year 8610. The matrix covered 110 phone users, 130 coffee drinkers and 133 watch wearers. Earlier recorded placement coordinates were unchanged. Seed 5 repeated the INF-17 river and submitted terrain hashes.

The installed bundles matched the build. Player exited before the first test's cleanup and passed a separate launch check. Timeline navigation passed. These live coffee frames show the cup carried low while walking and turning. The matched still above shows the raised cup.

[Start](installed-start.jpg) · [Middle](installed-middle.jpg) · [Turn](installed-end.jpg)
