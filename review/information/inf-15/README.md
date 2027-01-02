# INF-15 · Community wind and solar

The Information Age can place one 18 m hub-height turbine and two tilted racks of 18 solar modules each. The installation is visual. The rotor runs at 12 rpm independently of weather. It does not change the simulation economy or power supply.

## Run in the installed Timeline

From the repository root, open seed 5 at year 8610 with animation running.

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 \
EVOLVING_REVIEW_VIEW="$PWD/review/information/inf-15/views/site.json" \
"$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

Substitute rotor.json to watch the blades close up. Omit EVOLVING_PLAY_REVIEW to freeze the saved frame.

## Matched gallery

Each comparison uses the same saved view for INF-14 (0346d5d) on the left and INF-15 on the right.

[Full site](site.jpg) · [Solar rack](solar.jpg) · [Rotor](rotor.jpg) · [Dusk](dusk.jpg) · [District](district.jpg)

## Placement and replay

The planner searches around settlements in ID order at distances of 135, 190 and 245 m. The reserved site measures 16 × 14 m. Each foundation samples ground at half-metre intervals. A site is rejected if a pad would be wet, require a metre or more of concrete depth, or conflict with reserved ground or the airfield corridor. Livestock avoid the site.

The layout is re-evaluated with the town. There is no permanent land reservation. In the development checks, seed 5 had a different site at year 9300 and returned to the year-8610 location at year 9990.

## Check the submitted geometry

```sh
EVOLVING_DEV=1 EVOLVING_INF15_CHECK=1 build/bin/civheadless riverreview \
  review/information/inf-15/views/site.json build/inf-15 --no-ids
```

The check reads the submitted power batch and compares its transforms and colours with replay. It checks the three foundations against rendered terrain, checks tower and rack posts, counts the panels on each rack and rejects a deliberately occupied plot. It samples 121 poses over a full five-second rotation for span, spacing, movement and ground clearance. Islands with an airport also get 1,201 flight-path samples. Use EVOLVING_INF15_CHECK=matrix for runs that allow missing sites.

To repeat the required-presence test at year 8610 across seeds 1–11, run from the repository root after building.

```sh
set -eu
out=$(mktemp -d)
for seed in 1 2 3 4 5 6 7 8 9 10 11; do
  sed "s/\"seed\": 5/\"seed\": $seed/" review/information/inf-15/views/site.json > "$out/$seed.json"
  EVOLVING_DEV=1 EVOLVING_INF15_CHECK=1 build/bin/civheadless riverreview \
    "$out/$seed.json" "$out/seed-$seed" --no-ids
done
```

The camera is fixed to the seed 5 installation. Other seeds exercise geometry checks independently of the visible camera area.

## Installed Timeline

[Site](installed-site.jpg) · [Solar racks](installed-solar.jpg) · [Rotor](installed-rotor.jpg) · [Dusk](installed-dusk.jpg) · [District](installed-district.jpg)

Live playback at the rotor camera shows the blade positions changing across three captures. [Start](installed-start.jpg) · [Middle](installed-middle.jpg) · [End](installed-end.jpg)

Build, verification and installation passed. The installed bundles matched the build. Timeline and Player launched on the Mac. Release checks reproduced all 11 development sites, with 110 parts, 36 panels, three pads and 121 rotor poses checked per seed. INF-03 through INF-14 and the MOD-15 power-line regression passed. Seed 5 at year 8610 repeated deterministically and retained the INF-14 river and terrain hashes.
