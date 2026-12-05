# MED-05 · Parish church and churchyard

The Medieval parish has a square west tower, a tiled nave, a recessed doorway, and a small churchyard. The renderer tries the existing historic and civic sites first, then searches nearby ground in a fixed order. It places the parish before fitting the housing lots and keeps its approach and gate opening clear. A site needs a supported church, at least three grounded grave markers, and a dry walking route to a submitted street or road.

The [editable Blender library](../../../Assets/Medieval/medieval.blend) includes the church mesh. The shared Medieval exporter produces the runtime asset alongside the existing buildings.

## Matched views

The MED-04 build is on the left. Both sides use the same saved camera, seed, year, daylight, and animation time.

| View | What to inspect |
|---|---|
| [Street](street.jpg) | Tower, recessed entrance, and public approach |
| [Churchyard](yard.jpg) | Ground contact of the grave markers and gate walls |
| [Overhead](overhead.jpg) | The route from street through the gate to the doorway |

## Replay in Timeline

Open **Evolving Timeline** from `~/Applications` and select Medieval. From the repository root, this command opens the exact street comparison camera:

```sh
EVOLVING_DEV=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/medieval/med-05/views/street.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Reproduce the checks

```sh
./Scripts/verify.sh
build/bin/civheadless medievalparish build/med-05-views
build/bin/civheadless medievalspaces build/med-05-street-regression
build/bin/civheadless medievalhouses build/med-05-house-regression
build/bin/civheadless classicaltransitioncheck build/med-05-wall-regression 8
```

## Validation

| Seed 1 year | Submitted churches | Grounded grave markers |
|---|---:|---:|
| 3510 | 17 | 188 |
| 4250 | 19 | 225 |
| 4990 | 18 | 213 |

All sampled foundation points were supported. Entrance and gate clearance passed on the submitted meshes, including three walking traces across each approach. The parish layouts replayed at the same transforms. Medieval house placement and street access passed their regressions, as did the inherited Classical wall at Beladale. Seed 1 river and terrain mesh hashes matched MED-04 at years 3510 and 5010. A fresh Blender export matched all six runtime Medieval assets byte for byte.

Build, verify and install passed. Player launched, Timeline navigation passed, and the installed saver presented 47 frames in its 1.5-second smoke test. The installed Timeline screenshots show the finished [street](timeline-street.jpg), [churchyard](timeline-yard.jpg), and [overhead](timeline-overhead.jpg) views.
