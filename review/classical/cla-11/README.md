# CLA-11 · Animals and cart traffic

Classical towns use the existing sheep and cattle meshes. Each animal has a short walk-and-graze loop on dry ground at the town edge. Its route clears crops, streets, banks, and other animals, and the gait reuses the submitted terrain for hoof support.

The two-wheel timber cart uses the existing cattle mesh for its walking ox. It pulls toward the storehouse, pauses at the unloading spot, and backs along the same route. The planner checks the axle and hoof support against the paving and reserves clearance for cargo, workers, and the storehouse. This pass uses dry landing-to-store traffic and leaves wet crossings and gate traffic outside the cart routes.

## Matched views

CLA-10 is on the left and CLA-11 is on the right. Both sides use the same camera, weather, and animation time.

| View | Comparison |
|---|---|
| Galebridge cart, seed 1, year 2750 | [Before and after](cart.jpg) |
| Cattle grazing, seed 10, year 2750 | [Before and after](cattle.jpg) |
| Sheep grazing, seed 10, year 2750 | [Before and after](sheep.jpg) |

The [start and end of the loading turn](cart-turn.jpg) use the same camera at two animation times. The installed Timeline captures show the [cart](timeline-cart.jpg), [cattle](timeline-cattle.jpg), and [sheep](timeline-sheep.jpg).

## Validation

The two fixtures checked 60 dry sheep and cattle routes at 161 poses per animal. Galebridge's cart passed 85 support and clearance poses. Blocking the apron suppressed the cart, and the seed-10 world submitted zero carts because it lacked a port. The submitted cattle, sheep, and cart transforms matched exactly after scrubbing. Galebridge's waterfront and carrier fixtures still passed. The seed-10 terrain and river mesh hashes matched CLA-10.

Build, verification, and install passed. The installed Timeline displayed both grazing species and the moving cart, with its navigation check passing. Player launched and rendered year 2010. The installed saver presented 46 frames in a 1.5-second launch test.

## Replay

```sh
build/bin/civheadless classicaltrafficcheck build/cla-11-galebridge 1 2750
build/bin/civheadless classicaltrafficcheck build/cla-11-belfell 10 2750
```

Open the cart in the installed Timeline from the repository root.

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/classical/cla-11/views/cart.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```
