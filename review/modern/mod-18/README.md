# MOD-18 · Shopping, cycling and reading

Seed 9, year 7800, 14:00. Each image pairs the MOD-17 build on the left with MOD-18 on the right. Both use the same saved camera, weather and animation time.

| Activity | Neighbourhood | Detail |
|---|---|---|
| Cyclist on a 16-second circuit | [Park](ride-wide.jpg) | [Pedals and wheels](ride.jpg) |
| Shopper leaving the bakery with a bag | [Street](shop-wide.jpg) | [Shopfront](shop.jpg) |
| Seated reader turning a page | [Square](read-wide.jpg) | [Bench](read.jpg) |

The cycle path is a dedicated recreation loop on dry land. It does not connect to the town road network. Readers use up to twelve existing benches. Shoppers use existing shop approaches and carry a bag on the outward leg. These are visual routines and leave the population and economy unchanged.

## Replay on the Mac

Run from the project root. Use the wide camera for a whole lap, or substitute `read.json` or `shop.json`. Omit `EVOLVING_PLAY_REVIEW=1` to freeze the saved pose.

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 EVOLVING_REVIEW_VIEW="$PWD/review/modern/mod-18/views/ride-wide.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Geometry and replay check

```sh
EVOLVING_DEV=1 EVOLVING_MOD18_CHECK=1 build/bin/civheadless riverreview \
  review/modern/mod-18/views/ride.json build/mod-18 --no-ids
```

The check compares cyclist and reader instance transforms and colours with replay, tests seat contact within 5 mm, and samples both tyres at 257 points over a lap against submitted paving within 1 cm and against river water. It checks that each shopper carries the five-part bag in only one direction.

## Installed Timeline

[Cycle](installed-ride.jpg) · [Shopping](installed-shop.jpg) · [Reading](installed-read.jpg)

The six release PNGs matched the tested development renders byte for byte. Build, verification, installation and the installed Timeline navigation check passed. At year 7800 seeds 1–11 produced 1–6 shoppers, 9–12 readers and one cyclist each. Seed 9 showed these activities at 7400 and 8599 and omitted them at 7399 and 8600.

[Three frames from normal-speed Timeline playback](lap.jpg) show the rider moving around the circuit.
