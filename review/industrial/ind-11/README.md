# IND-11 · Industrial smoke and steam

The textile mill and iron foundry emit darker smoke from their chimney caps. The shunter leaves a short trail of pale steam. Each puff starts at the funnel's position at emission time, so returning to a saved time reconstructs the same trail without relying on previous frames. Rain reduces lift and opacity and increases drift. Each source contributes up to 16 instances to the existing smoke draw.

## Matched native renders

IND-10 is on the left and IND-11 on the right. The mill and foundry use seed 3 at year 6800 and animation time 4 s. The freight train uses seed 1 at year 6210 and time 6 s. Each pair uses the same 1440 × 900 camera, time, season and precipitation.

| Subject | Day | Dusk | Rain |
|---|---|---|---|
| Foundry | [Day](foundry-day.jpg) | [Dusk](foundry-dusk.jpg) | [Rain](foundry-rain.jpg) |
| Mill | [Day](mill-day.jpg) | [Dusk](mill-dusk.jpg) | [Rain](mill-rain.jpg) |
| Locomotive | [Day](train-day.jpg) | [Dusk](train-dusk.jpg) | [Rain](train-rain.jpg) |

The smoke is faint against the pale wall behind the mill in rain. An apparently detached dark roof piece behind the mill and box-shaped objects beside the foundry are visible in both versions. Their placement needs separate investigation.

## Replay

From the repository root, run the installed Timeline with a [saved camera](views). Remove EVOLVING_PLAY_REVIEW=1 to freeze the recorded pose. Live playback lets the train move through and out of the fixed camera.

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/industrial/ind-11/views/train-day.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

The diagnostic expects the full plumes to be outside the near-camera exclusion zone, as they are in these nine views.

```sh
for view in review/industrial/ind-11/views/*.json; do
  EVOLVING_IND11_CHECK=1 build/bin/civheadless riverreview "$view" "build/ind-11/$(basename "$view" .json)" || exit 1
done
```

The check reads back the submitted smoke batch, measures the factory top faces from the uploaded meshes and compares the current funnel to the submitted engine transform. It recovers puff ages from the rendered diameters and checks spacing, opacity and positions within 2 mm of the expected trajectory. All nine captures passed with 32 puffs each. Repeat PNGs of the daytime foundry and rainy locomotive matched byte for byte.

## Installed checks

[Foundry in daylight](installed-foundry-day.jpg) · [Mill at dusk](installed-mill-dusk.jpg) · [Locomotive in rain](installed-train-rain.jpg) · [12 live samples in reading order](live-train-day.jpg)

The live sequence shows the train reversing into the frame. Steam initially trails to the right and rises closer to the funnel as the engine slows. The installed navigation check passed.

Scripts/verify.sh rebuilt the apps and saver through Scripts/build.sh and passed. All nine standard-build PNGs matched the preview renders byte for byte. IND-05, IND-06 and IND-07 passed on the reference views. Scripts/install.sh installed the apps and saver. The installed saver presented 51 frames in a 1.5-second smoke test. Sustained performance remains part of IND-14.
