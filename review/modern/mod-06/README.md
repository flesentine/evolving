# MOD-06 · Modern neighbourhoods

Seed 7, year 7410, 14:00, dry weather, animation time 4. MOD-05 appears on the left and MOD-06 on the right at the same saved camera. The walk-up uses the original MOD-05 review views.

| Site | Street | Overhead | Installed Timeline |
|---|---|---|---|
| Driveway | [Entrance](drive.jpg) | [Block](drive-overhead.jpg) | [Window](installed-drive.jpg) |
| Pocket park | [Bench and paths](park.jpg) | [Block](park-overhead.jpg) | [Window](installed-park.jpg) |
| Kerbside parking | [Bay](bay.jpg) | [Block](bay-overhead.jpg) | [Window](installed-bay.jpg) |
| MOD-05 walk-up | [Original problem view](walkup.jpg) | [Block](walkup-overhead.jpg) | [Window](installed-walkup.jpg) |

## Replay

Choose a file from [views](views) and run from the repository root. Leave the MOD-01 prototype flag off.

```sh
view="$PWD/review/modern/mod-06/views/walkup-overhead.json"
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$view" "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
EVOLVING_DEV=1 EVOLVING_MOD03_CHECK=1 EVOLVING_MOD04_CHECK=1 EVOLVING_MOD05_CHECK=1 EVOLVING_MOD06_CHECK=1 build/bin/civheadless riverreview "$view" build/mod-06 --no-ids
build/bin/civheadless industrialtransition build/mod-06-transition 7
```

## Acceptance scope

Modern local streets follow the rendered terrain with the existing 4 cm surface relief. The renderer clips them around buildings. Each selected MOD-03 through MOD-05 frontage needs a dry link from every garden gate or paved entrance to the actual street. The check samples the centre and both sides of each link after submission. Where the new frontage cannot fit, the original building remains. Legacy buildings have no authored gates and are outside the entrance count.

Wider approaches serve detached houses and bungalows where space permits. Paved strips follow occupied kerbs. Parking and small parks require dry, gently sloping ground beside a submitted street. Parking bays are empty until the vehicle pass. This check verifies local access, not island-wide vehicle routing or uninterrupted pavements on every street.

## Results

All eight camera pairs matched. The seed 7 check counted 89 connected entrances, including 14 wider driveways, plus 20 parks and 19 parking bays. Maximum street vertex deviation from the 4 cm relief was 0.06 mm. Changing the street surface and access requirements intentionally changed the fitted building mix to 24 homes, 13 shop pairs and 25 apartment or office blocks. Legacy structures and oversized background actors can still be seen in the gallery.

Build, verification, installation, installed saver check, Player launch and Timeline navigation passed. The Industrial mill transition retained its access across the three replay paths. Seed 7 at year 7410 repeated the MOD-05 river mesh hash c2f7e47d976b0fdb and terrain hash afae9fd6a5fe4625. The full seed matrix and sustained performance check remain MOD-22 work.

## Seed 1 pavement regression

[Overhead render](seed-1-pavement.jpg) · [Saved camera](views/seed-1-pavement.json)

At year 7800 the former check reported missing or wet pavement at (0.17131428, −0.008156839) world units. The dry triangle measured 0.00000178 m². Its rounded Float centroid fell outside the triangle. MOD-06 now matches each planned face against the submitted vertex and index buffers, counting repeated faces separately. It still rejects inverted, degenerate or wet faces. The fixture checks a 1 mm displacement, reversed winding and a missing copy.

The corrected headless check passed seeds 1–11 at year 7800 with 14,025 matched dry footway faces. Seed 1 had 960 faces and 61 connected entrances. MOD-07 and MOD-08 also passed on seed 1. The original seed 7, year 7410 check passed with 89 connected entrances. The unmodified and corrected headless tools produced byte-identical PNGs for the overhead view. No app or rendering changes were needed.

```sh
EVOLVING_DEV=1 EVOLVING_MOD06_CHECK=1 EVOLVING_MOD07_CHECK=1 EVOLVING_MOD08_CHECK=1 \
  build/bin/civheadless riverreview review/modern/mod-06/views/seed-1-pavement.json build/mod-06-seed-1 --no-ids
```
