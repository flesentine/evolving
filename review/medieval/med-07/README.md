# MED-07 · Crofts, strip fields, and barns

Medieval town lanes now serve grouped holdings. A thatched threshing barn and a small croft sit by a shared headland, with three or four long crop strips alongside them. The paved approach and headland are fitted together on the rendered terrain. Sites without a submitted approach or enough safe ground are skipped.

The [editable Medieval Blender library](../../../Assets/Medieval/medieval.blend) contains the barn. Its .civmesh asset uses the existing building atlas and material.

## Matched views

The MED-06 build is on the left in each pair. Both sides use the same save, camera, weather, and animation time.

| View | What to inspect |
|---|---|
| [Road approach](approach.jpg) | A clear path off the lane reaches the threshing doorway |
| [Strip fields](strips.jpg) | Parallel strips and the small croft open onto the same headland |
| [Overhead](overhead.jpg) | The barn, croft, strips, and route fit together on dry ground |

## Replay and verify

Open **Evolving Timeline** from `~/Applications` and select Medieval. To open the exact field view from the repository root:

```sh
EVOLVING_DEV=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/medieval/med-07/views/strips.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

```sh
./Scripts/verify.sh
build/bin/civheadless medievalfarms build/med-07-views
```

## Results

| Seed 1 year | Barns and crofts | Strip fields | Dry field triangles |
|---:|---:|---:|---:|
| 3510 | 10 | 36 | 2,355 |
| 4250 | 11 | 42 | 2,842 |
| 4990 | 9 | 33 | 2,154 |

Submitted ground and the barn foundations agreed. Three tracks across each approach and headland passed continuous grade checks. The parcel entrances met the headland, and the exact layout replayed at the same year. Removing the submitted lane mask from the same scene produced no holdings. Generic isolated Medieval crops give way to the dedicated strips. The terrain-draped town lanes provide the joins. The raised island roads retain their existing geometry.

All eight Medieval assets exported byte for byte on repeat. Seed 1 terrain and river hashes matched MED-06 at years 3510 and 5010. The Renaissance year-5010 determinism output also matched. The Medieval houses, streets, parishes, gates and inherited Classical wall passed their regression checks.

Build, verify and install passed. Player launched, Timeline passed the input check and rendered three review positions, and the installed saver presented 49 frames in the 1.5-second smoke test. The display was locked during window capture. The gallery uses native-renderer stills. The matched barn approach uses morning light to show the timber doors.
