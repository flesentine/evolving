# CLA-01 · Beladale shop-house

The first Classical prototype is a single-storey plaster shop with a terracotta roof and an open, shaded porch. A worker handles a jar beside a low market table. The shop faces an existing paved lane near Beladale at seed 8, year 2010. The placement uses the submitted street, terrain and bank meshes, keeps the shop clear of the wet footprint, and preserves the existing buildings. The opt-in review will serve as a reference for the production building family in CLA-03.

The shop and worker were authored in Blender in metres and exported through the shared `.civmesh` writer. The runtime meshes share Evolving's building atlas. Roman-British shop-houses and market frontage informed the design. [Wroxeter Roman City](https://www.english-heritage.org.uk/visit/places/wroxeter-roman-city/history/description/)

## Gallery

The merged Bronze release is on the left and CLA-01 is on the right. Each pair uses the same camera, hour, weather, animation time and viewport.

| View | Comparison | Saved view |
|---|---|---|
| Beladale continuity | [Before and after](continuity.jpg) | [JSON](views/continuity.json) |
| Ordinary street zoom | [Before and after](street.jpg) | [JSON](views/street.json) |
| Shopfront close-up | [Before and after](close.jpg) | [JSON](views/close.json) |
| Overhead | [Before and after](overhead.jpg) | [JSON](views/overhead.json) |
| Island | [Before and after](island.jpg) | [JSON](views/island.json) |

The reused continuity camera shows the inherited roundhouses. The street and close cameras were moved to the river side after inspecting the first renders. Those views show the porch and the items on the counter. Existing paving heights and aqueduct geometry are visible around the prototype. The relevant infrastructure tickets are CLA-04 and CLA-06.

## Open the reference in the installed Timeline

Run this command from the checkout root. Replace `close.json` with `street.json` for ordinary zoom.

```sh
EVOLVING_DEV=1 EVOLVING_CLA01=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/classical/cla-01/views/close.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

Replay the same camera with the headless renderer. Omit `--classical-reference` for the ordinary town view.

```sh
build/bin/civheadless riverreview review/classical/cla-01/views/close.json \
  build/cla-01-close --classical-reference --no-ids
```

Run the placement fixture to check deterministic submissions, dry foundation clearance, preservation of existing buildings, and matched diagnostic cameras.

```sh
build/bin/civheadless classicalreference review/bronze/brz-12/views/year-2010.json build/cla-01-fixture
```

## Mac verification

The merged Bronze baseline `fc76e2c` built and presented frames on the Mac. All five default-mode frames from CLA-01 matched the baseline PNGs byte for byte. The placement fixture verified the submitted shop and worker and checked that all existing building transforms were preserved.

`./Scripts/verify.sh` ran the standard build, native saver, lifecycle, and era renders. `./Scripts/install.sh` installed the verified saver, Player, and Timeline. The installed Player rendered year 2010 and Timeline passed navigation checks. These captures come from the actual installed Timeline.

- [Installed street view](installed-street.jpg)
- [Installed close view](installed-close.jpg)
