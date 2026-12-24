# MOD-01 · Coranwick's first motor-age street

Seed 7, year 7410, hour 14, animation time 4 seconds. Open the installed Timeline from the repository root with the street camera.

```sh
EVOLVING_DEV=1 EVOLVING_MOD01=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/modern/mod-01/views/street.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

The opt-in prototype is limited to this seed and year. It pairs a brick and render house with a tiled roof and bay window with a flat-roofed grocer. Look for the striped canopy, parked saloon, lamp and shopkeeper. The worker is staged. The lamp is a daytime model. Regular housing, traffic and night lighting belong to later tickets.

The new frontage is about 80 m from the inherited textile mill. The [original camera](../../industrial/ind-13/views/year-7410.json) remains centered on the mill. In the overhead pair, the new frontage is on the left and the mill is beside the river on the right. Local roads use the existing terrain-following street builder in this reference scene so the driveway and footpath meet the kerb. The wider town still uses the existing building and activity systems.

## Matched views

The left side shows the merged Industrial release at `05ae6cce61aa86ab2be7fbc1b8a1116c04a05ddd`. The right side shows MOD-01. Both use the same saved camera and weather.

| Scale | Comparison | Camera |
|---|---|---|
| Ordinary Timeline zoom | [Street context](ordinary.jpg) | [JSON](views/ordinary.json) |
| Close | [House, shop and car](street.jpg) | [JSON](views/street.json) |
| Overhead | [District and mill](overhead.jpg) | [JSON](views/overhead.json) |
| Island | [Whole island](island.jpg) | [JSON](views/island.json) |
| Industrial transition | [Original mill view](continuity.jpg) | [JSON](views/continuity.json) |

## Reproduction

The [Blender authoring recipe](../../../Scripts/author_modern_reference.py) writes one [runtime mesh](../../../Assets/Buildings/variants/modern-reference-high-street.civmesh) through the shared writer. The standard build consumes the exported mesh. The editable collection and standalone export workflow belong to MOD-02.

```sh
EVOLVING_DEV=1 EVOLVING_MOD01=1 build/bin/civheadless riverreview \
  review/modern/mod-01/views/street.json build/mod-01 --no-ids
```

## Installed validation

[Ordinary zoom](installed-ordinary.jpg) · [Shopfront](installed-street.jpg) · [Overhead](installed-overhead.jpg)

The standard build through Scripts/verify.sh passed, followed by Scripts/install.sh. Player launched with Metal. The installed saver presented 44 frames in a 1.5-second smoke check. Timeline navigation passed and all three installed captures were inspected. The existing background walkers appear oversized beside the staged shopkeeper in the street view. Check scale in MOD-17.

The five matched captures verified submitted frontage, shopkeeper and inherited mill instances, terrain support, wet and bank clearance, and connectivity across the pavement and driveway. The repeated street PNG matched byte for byte. With the flag off, the original mill view and seed 7 year 7410 determinism output matched the merged baseline exactly. Geometry hash `512cf67018f15e54`, river mesh `c2f7e47d976b0fdb`, submitted terrain `afae9fd6a5fe4625`.
