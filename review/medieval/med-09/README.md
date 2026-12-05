# MED-09 · Medieval trade and household props

Timber barrels and slatted crates sit near market and barn approaches. Produce hampers and clay pitchers collect beside house entrances. The placement checks the rendered ground, frontage, fields, water, and the path masks. At the quay, the authored crate occupies the same supported space as the previous cargo box, leaving the route between the landing and the store clear.

Four editable meshes live in the [Medieval Blender library](../../../Assets/Medieval/medieval.blend), with the existing building atlas and Medieval export command.

## Matched views

The MED-08 build is on the left. The camera, seed, year, hour, and animation time match in both panels.

| View | Detail |
|---|---|
| [Market](market.jpg) | Trade goods beside the market paving |
| [Household](household.jpg) | Pitcher and hamper outside an entrance |
| [Barn](barn.jpg) | Storage goods off the working path |
| [Quay](quay.jpg) | An authored crate in the existing cargo space |

## Replay and verify

Open **Evolving Timeline** from `~/Applications` and select Medieval. To load the exact market camera from the repository root:

```sh
EVOLVING_DEV=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/medieval/med-09/views/market.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

```sh
./Scripts/verify.sh
build/bin/civheadless medievalprops build/med-09-views
```

## Validation

| Seed 1 year | Market | Household | Barn | Quay |
|---:|---:|---:|---:|---:|
| 3510 | 61 | 89 | 20 | 1 |
| 4250 | 65 | 103 | 22 | 1 |
| 4990 | 67 | 122 | 16 | 1 |

All submitted props passed ground support, unobstructed routes, dry clearance, and exact layout replay checks. The quay, farms, gates, parishes, streets, houses, and Classical continuity regressions passed. The 14 Medieval assets exported byte for byte on repeat. Seed 1 river and terrain hashes matched MED-08 at years 4250 and 5010.

Build, verify and install passed. Player launched, Timeline navigation passed, and the installed Timeline rendered the saved prop positions. The display was locked during window capture, so the gallery uses native-renderer stills. The installed saver presented 53 frames in its 1.5-second smoke test.
