# MOD-20 · Street lighting, weather and coastal water

Each comparison shows MOD-19 on the left and MOD-20 on the right. Each pair shares an exact camera, seed, time and weather.

| Review site | Matched views |
|---|---|
| MOD-07 crossing, seed 7, year 7410 | [Day](day.jpg) · [Dusk](dusk.jpg) · [Midnight](night.jpg) · [Rain](rain.jpg) · [Snow](snow.jpg) |
| MOD-12 harbour, seed 10, year 7800 | [Clear](harbour.jpg) · [Storm](storm.jpg) |

Street lamps illuminate ground and paving. The wet reflection follows the viewing direction and fades with the light. Snow retains diffuse light without a liquid sheen. This is local shading without shadow maps per lamp. Buildings can block the view of a lamp without blocking its light.

The sea uses submitted terrain depth to limit moving crests to shallows. The harbour already has an angular land edge in MOD-19. The terrain generator switches from elevations at or below 0.5 m to a seabed roughly 30 m down at the coast (Sources/CivCore/WorldGen.swift). Smoothing that edge would need separate terrain, river and port validation. MOD-20 changes no shoreline vertices, water levels or river meshes.

## Replay

From the project root, replace rain.json with any of the other six view names to compare scenes. Add EVOLVING_PLAY_REVIEW=1 to animate a saved view.

```sh
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/modern/mod-20/views/rain.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"

EVOLVING_DEV=1 EVOLVING_MOD20_CHECK=1 build/bin/civheadless riverreview \
  review/modern/mod-20/views/rain.json build/mod-20 --no-ids
```

## Checks

The headless check compares the occupied GPU light cells against the submitted emissive box positions. Seeds 1–11 at year 7800 passed with 151–189 lamps each. Seed 7 had 148 at year 7400 and 160 at 8599. The grid was absent at 7399 and 8600 (use EVOLVING_MOD20_CHECK=empty).

In the development renders, the daylight crossing matched MOD-19 pixel for pixel. The 12 × 12 patch centred at (857, 677) in the 1440 × 900 PNGs averaged 184.13 in rain versus 112.95 in snow across the RGB channels. Both baseline weather views measured 68.68 at that patch.

## Installed Timeline and release replay

[Midnight](installed-night.jpg) · [Rain](installed-rain.jpg) · [Harbour storm](installed-storm.jpg)

The installed Timeline executable matched the verified build byte for byte. The native navigation check passed. The three installed windows showed the crossing light, wet-road reflection and harbour shallows. The angular coast remains visible in the storm view.

All seven release replays passed the submitted-light check, with 142 lamps at the crossing seed and 171 at the harbour seed. After resizing each release PNG to 960 × 600 and comparing it to the right half of the corresponding JPEG, structural similarity (SSIM) ranged from 0.9870 to 0.9930. This measures visual agreement with the compressed gallery.
