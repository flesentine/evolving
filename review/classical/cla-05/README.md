# CLA-05 · Gates, walls, and approaches

The Classical renderer fits a gatehouse and two short curtain walls to an existing inter-settlement approach. It aligns the arch with the road and checks the road surface through the opening. Each wall section takes its footing and cap height from the submitted terrain. A town can have one gate where both towers and at least two connected wall sections on each side fit on dry ground. A town with no suitable approach stays open.

The wall is a local fortification at the approach. Its footprint clears the rendered roads, local paving, fields, structures, river banks, and wet ground. Removing the old wall footprint frees some house plots and changes a few local placements.

The connection between the gate and the inter-town road follows the Silchester reference. The gatehouse proportions are a stylized interpretation for Evolving. [English Heritage · History of Silchester](https://www.english-heritage.org.uk/visit/places/silchester-roman-city-walls-and-amphitheatre/history/)

## Matched views

CLA-04 is on the left and CLA-05 is on the right. Both sides use the same seed, year, camera, light, and animation time.

| View | What to inspect |
|---|---|
| [Approach](approach.jpg) | The paved lane through the masonry arch. |
| [Overhead](overhead.jpg) | The orientation of the gate and the two wall wings. |

The [approach](timeline-approach.jpg) and [overhead view](timeline-overhead.jpg) were also captured from the installed Timeline window.

The original overhead comparison shows the gap beyond Norimton’s gate. The [follow-up comparison](norimton-connection.jpg) shows the same camera before and after an 11 m paved link joins the elevated road to the town grid. The lane turns past the nearby houses, and its shoulders taper into the terrain.

## Replay

Run the submitted geometry check from the repository root.

```sh
build/bin/civheadless classicalgatecheck build/cla-05-fixture
```

Open the installed Timeline at the saved approach view.

```sh
EVOLVING_DEV=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/classical/cla-05/views/approach.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Validation

The fixture checks submitted gate instances and arch vertices against road height, and checks tower and wall footprints against submitted roads, paving, banks, and water. The road through the opening has at least 3.3 m of verified headroom. Norimton passes on the rendered terrain. The same opening and road are rejected when the controlled test adds a steep grade beneath the tower footprints.

| Year | Submitted gates | Population-eligible towns without a fitting gate |
|---|---:|---:|
| 2010 | 0 | 2 |
| 2750 | 1 | 5 |
| 3490 | 2 | 10 |

All three years produced exact gate transforms when opened directly and when reached by scrubbing. The Classical forum and house checks passed. Bronze inheritance passed for seeds 1, 8, and 10. At seed 8 and year 2750, the river mesh hash `4cdf3cfb2a9447a3` and submitted terrain hash `5159965847ff5c8d` matched CLA-04, with zero static placement violations.

Build, verify, and install passed. The installed saver presented 46 frames in a 1.5-second smoke test. Player rendered year 2010. Timeline navigation passed, and the installed Timeline rendered both saved Norimton views at year 2750.

## Norimton connection follow-up

At seed 8 and year 2750, the gate fixture verifies the road from the arch to the link and tests the centre and both sides of the link against the uploaded road, connector, and street surfaces. It confirms the gap when the connector is excluded, and checks the placed route after direct-open and scrub. The existing housing, forum, and river placement checks passed. The river and submitted terrain hashes matched the original CLA-05 build.

Build, verify, and install passed again. Player, the installed saver, and both saved Timeline views rendered. The [installed overhead capture](timeline-norimton-connection.jpg) shows the connected route.
