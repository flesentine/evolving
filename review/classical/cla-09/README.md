# CLA-09 · Market and workshop props

Shopkeepers have a small striped folding stall with red pottery and a two-pan balance. Dockside cargo includes two-handled transport jars in timber stands and woven hand baskets. The stall, scale stand, and cargo supports are stylized interpretations. The amphora silhouette and the use of balances in trade draw on the British Museum’s Roman Britain materials. [British Museum · Roman Britain](https://www.britishmuseum.org/sites/default/files/2019-09/Visit_Roman_Britain_KS2b.pdf#page=6) · [British Museum · Roman balance weight](https://www.britishmuseum.org/sites/default/files/2020-08/R2-Collecting-the-World_LPG.pdf#page=55)

The [editable Classical Blender library](../../../Assets/Classical/classical.blend) has a Market Props collection. The five pieces export through the same Classical-only `.civmesh` pipeline. Two fresh exports matched byte for byte, and the seven earlier meshes matched the runtime copies.

Displays use real shop entrances and the submitted landing apron. Fitting reserves door and quay approaches, fits the base to the rendered surface, and skips positions without enough dry clearance. Tableware sits on the submitted counter. The old plain cargo boxes are replaced by these props at the landing.

## Matched views

CLA-08 is on the left and CLA-09 is on the right. The camera, weather, and animation time match in each pair.

| View | Detail |
|---|---|
| [Shop](shop.jpg) | Seed 10, year 2750. Pottery and a balance on the folding stall. |
| [Galebridge landing](landing.jpg) | Seed 1, year 2750. Transport jars and baskets along the apron sides. |
| [Installed shop](timeline-shop.jpg) · [Installed landing](timeline-landing.jpg) | Both saved views in the installed macOS Timeline. |

## Validation

The fixtures checked the scale and support of all nine submitted props in the shop world and ten in the landing world. The pottery and balance rest on actual tabletop triangles. The ground pieces contact the rendered terrain or apron and clear entrances, roads, the quay approach, and river footprints. Both fixtures matched scrub transforms and replayed pixel for pixel. The waterfront and bathhouse fixtures also passed. Seed 10 at year 2750 repeated deterministically with identical terrain and river mesh hashes to CLA-08.

Build, verification, and installation passed. The installed Timeline passed the navigation check and displayed both market views. Player rendered year 2010 and the installed saver presented 41 frames in the 1.5-second launch smoke test. Matched 60-second performance runs remain part of CLA-14.

## Replay

```sh
build/bin/civheadless classicalmarketcheck build/cla-09-shop 10 2750 shop
build/bin/civheadless classicalmarketcheck build/cla-09-landing 1 2750 landing
```

Open the saved shop view in the installed Timeline from the repository root.

```sh
EVOLVING_DEV=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/classical/cla-09/views/shop.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```
