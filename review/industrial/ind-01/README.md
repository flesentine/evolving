# IND-01 · Zorenfell mill street

Seed 1, year 6210. The prototype adds two brick workers’ homes under a shared slate roof, an open workshop bay and a worker beside the entrance. The inherited Renaissance watermill anchors the scene, about 38 m from the frontage. In the reference scene, nearby streets follow the submitted terrain so the workshop path can meet the street at grade. Placement checks the submitted terrain, street, rail and wet footprints. The worker is staged for this view. Moving work routines belong to IND-09.

The baseline is the landed Renaissance release at `c756c0f`. Each comparison uses the same saved camera, season, weather and animation time, with the baseline on the left.

| View | Comparison | Saved record |
|---|---|---|
| Original mill camera | [Mill](mill.jpg) | [JSON](views/mill.json) |
| Workshop and terrace doors | [Street](street.jpg) | [JSON](views/street.json) |
| Workshop and mill in context | [Overhead](overhead.jpg) | [JSON](views/overhead.json) |
| Zorenfell and its island | [Island](island.jpg) | [JSON](views/island.json) |

Open the installed Timeline from the repository root.

```sh
EVOLVING_DEV=1 EVOLVING_IND01=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/industrial/ind-01/views/street.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

The editable prototype is in [industrial.blend](../../../Assets/Industrial/industrial.blend). The scoped export and contact sheet are in [IND-02](../ind-02/README.md).

## Validation

- Each native comparison verified the submitted frontage, worker, grounded foundations, connected approach and inherited mill.
- Ordinary year-6210 determinism output matched the baseline, including hashes for geometry, water and submitted terrain.
- The Renaissance transition check verified exact mill transforms, including the animated wheel, from year 6199 to 6210 through direct open and scrubbing. Its ordinary year-6210 direct-open screenshot matched the baseline byte for byte.
- Build, verification and installation passed. The installed saver presented 60 frames in 1.5 seconds. Timeline navigation passed and the installed Timeline rendered the saved workshop view. [Installed Timeline screenshot](installed-timeline.jpg)
