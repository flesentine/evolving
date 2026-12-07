# REN-09 · Clothing and work loops

Seed 1, year 5750. The comparison images use the same camera, hour, weather and animation time. REN-08 appears on the left.

| View | Action |
|---|---|
| [Print workshop](printing.jpg) | A printer pulls a sheet from the press bed and lifts it to check the impression. |
| [Cloth counter](measuring.jpg) | A worker draws cloth along a yardstick with the work facing the street. |
| [Galebridge quay](carrying.jpg) | A dockhand carries a strapped bale along a dry stretch of paving clear of the ox cart. |

Installed Timeline captures are available for the [printer](installed-printing.jpg), [cloth worker](installed-measuring.jpg) and [dockhand](installed-carrying.jpg).

The apron, doublet and their colours are stylized interpretations. The two outfits are in the editable [Renaissance Blender library](../../../Assets/Renaissance/renaissance.blend) and the [outfit contact sheet](outfits.jpg).

Two exports produced byte-identical outfit meshes. The renderer reproduced both tested poses for each action after direct open and scrub. The cargo route stayed on submitted dry paving and cleared the cart, static cargo, river and banks. The seed 1 year 5750 city, terrain and river hashes matched REN-08.

Build, verification and installation passed. The installed saver presented 48 frames in its 1.5-second smoke test. The installed Player rendered year 5010. The installed Timeline passed its navigation check and played all three saved work views at 1×. The close cloth view also shows the existing ambient pedestrians are substantially larger than the new workers.

To open the saved print workshop in the installed Timeline with animation playing, run this from the repository root. Use `measuring.json` or `carrying.json` for the other views.

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/renaissance/ren-09/views/printing.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

To reproduce the pose and placement checks, run the headless renderer from the repository root.

```sh
build/bin/civheadless renaissancepeoplecheck build/ren-09-check 1 5750
```
