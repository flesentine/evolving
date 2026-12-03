# CLA-06 · Aqueduct and town water

Eligible Classical towns can receive water at a small masonry basin. The intake takes its head from the rendered inland river surface. The conduit descends from the covered intake toward town, using shallow masonry or a cut on the contour. It uses an arcade only when a gap calls for one and the span can clear any paving below. A town without a feasible intake, route, and basin gets no aqueduct.

The feeder and parts of the contour run are below ground. The bank view shows the intake hatch. The overhead and basin views show the exposed trough near town. Removing the old aqueduct frees some nearby housing plots. Ambient pedestrians reserve the basin and masonry footprints.

The contour routing draws on the Dorchester aqueduct reference. The intake and basin are stylized for Evolving. [Historic England · Bradford Peverell aqueduct](https://historicengland.org.uk/listing/the-list/list-entry/1002730)

## Matched views

The baseline is on the left. The new build is on the right. Both halves use the same review record.

| View | What to inspect |
|---|---|
| [Basin](basin.jpg) | The last reach of the channel and the lower receiving pool. |
| [Intake](intake.jpg) | The head box on the bank and where the conduit leaves it. |
| [Route](route.jpg) | The relationship between the contour, town and river. |

## Replay

```sh
build/bin/civheadless classicalaqueductcheck build/cla-06-fixture
```

Open the saved basin view in the installed Timeline from the repository root.

```sh
EVOLVING_DEV=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/classical/cla-06/views/basin.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Validation

- Seed 10, year 2750 produced two supplies. The submitted mesh had 43 downhill, welded spans with grounded supports and delivered into a lower basin. Direct-open and scrub matched exactly. The matched gallery shows Belfell.
- The inspected town routes cleared the roads without a road arcade. A controlled inclined-road fixture accepted 2.85 m of clearance and rejected 2.75 m. The road maximum comes from the intersection with the submitted paving triangles.
- Seed 8 at year 2010 suppressed the aqueduct when a usable source-to-basin route could not be found. Across 25 sampled animation times, 4,157 submitted pedestrian positions cleared the waterworks.
- House, forum, gate, Norimton approach, and Bronze continuity regressions passed. At seed 10 and year 2750, the submitted terrain hash `51044ffe736664eb` and river mesh hash `afe944fa00b9d55a` matched the previous revision. Static river placement violations were zero.
- Build, verify, and install passed. The installed saver presented 48 frames in a 1.5-second smoke test, Player rendered year 2010, and the installed Timeline rendered both saved Belfell views at year 2750. The display was locked during the final Timeline replay, so the gallery uses frames from the production Metal renderer captured offscreen.
- Two alternating scene-build runs at seed 10 and year 2750 averaged 11.35 s for the previous build and 11.44 s for this build. This measures scene construction and update. Sustained display timing remains part of CLA-14.
