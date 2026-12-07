# REN-08 · Print and trade props

Seed 1, year 5750. The left panels show REN-07 and the right panels show REN-08 at the same camera, hour, weather, and animation time.

| View | What to inspect |
|---|---|
| [Print workshop](workshop.jpg) | A compartmented type case and tied paper beside the existing press, with room to pass through the bay. |
| [Galebridge quay](quay.jpg) | A banded cask and a strapped bale sit along the apron edge, leaving the dock, store, and cart lanes clear. |

[Installed Timeline screenshot](installed-timeline.jpg)

The four meshes live in the editable [Renaissance Blender library](../../../Assets/Renaissance/renaissance.blend). Two exports through the Renaissance collection writer produced identical runtime files, and the existing Renaissance meshes matched their prior files. The quay bases follow the submitted paving grade.

The native check verified 19 type cases, 19 paper stacks, one cask, and one bale. It checked the uploaded meshes against the submitted floors, workshop entrances, and cart corridor and reproduced their transforms exactly after scrubbing. The harbour and traffic regressions passed. The seed 1 terrain and river mesh hashes matched REN-07 at year 5750.

Build, verification, and installation passed. The installed saver presented 47 frames in its 1.5-second smoke test. Player rendered year 5010, and the installed Timeline rendered both saved views and passed its navigation check.

From the repository root, reproduce the mesh and placement checks or open the saved workshop view.

```sh
build/bin/civheadless renaissancepropscheck build/ren-08-check 1 5750

EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/renaissance/ren-08/views/workshop.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```
