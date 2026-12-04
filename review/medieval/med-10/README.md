# MED-10 · Medieval clothing and work loops

Aproned market workers handle a clay pitcher beside stock hampers. Workers in belted wool tunics sweep outside the barns. A carrier in a shoulder cowl and cap takes a slatted crate along a fitted dry lane. The carrier tries the quay route first and uses an eligible barn headland when the quay offers no clear work segment. The saved case shows the headland.

The apron, wool tunic, cowl and twig broom are editable objects in the [Medieval Blender library](../../../Assets/Medieval/medieval.blend). The shapes and colours are stylized.

## Matched views

Seed 1, year 4250. Each strip shows MED-09, the same camera and time in MED-10, and a second pose. The installed column shows the same routine running live in the Timeline window.

| Routine | Matched render | Installed Timeline |
|---|---|---|
| Market sorting | [Comparison](sorting.jpg) | [Window capture](installed/sorting.jpg) |
| Barn sweeping | [Comparison](sweeping.jpg) | [Window capture](installed/sweeping.jpg) |
| Crate carrying | [Comparison](carrying.jpg) | [Window capture](installed/carrying.jpg) |

From the repository root, load a saved camera and advance the work animation in the installed Timeline:

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/medieval/med-10/views/sweeping.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Validation

- `./Scripts/verify.sh` built and checked the saver, world upgrades and transfer, native lifecycle, and three era renders.
- `build/bin/civheadless medievalpeople build/med-10-views` verified 35 routines at year 4250. It checked exact submitted transforms after direct-open and scrub, dry worker footprints, 81 sampled poses per worker, foot support, prop motion, and closed loops.
- `medievalprops`, `medievalquay`, and `medievalfarms` passed at years 3510, 4250, and 4990. Seed 1 determinism output matched MED-09 byte for byte at years 4250 and 5010, including submitted terrain and river hashes.
- The separate Blender export reproduced all 18 Medieval meshes byte for byte.
- `./Scripts/install.sh` installed the saver, Player, and Timeline. Player rendered a frame, native Timeline navigation passed, and all three routines were captured during playback in the installed Timeline. The installed saver presented 48 frames in 1.5 seconds.
