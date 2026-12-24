# MOD-07 · Street markings, crossings and lamps

The gallery uses seed 7 at year 7410. Each comparison shows MOD-06 on the left and MOD-07 on the right, with identical saved view records. The crossing and night views share the same camera, weather and animation time.

| Scene | Matched comparison | Installed Timeline |
|---|---|---|
| Apartment path to pocket park, 14:00 | [Crossing](crossing.jpg) | [Window](installed-crossing.jpg) |
| Same view at midnight | [Light](night.jpg) | [Window](installed-night.jpg) |
| Crossing and both footways from above | [Overhead](overhead.jpg) | [Window](installed-overhead.jpg) |
| Centre markings on a wider road | [Avenue](avenue.jpg) | [Window](installed-avenue.jpg) |

## Replay

From the repository root after installation, choose any [view](views). Leave the MOD-01 prototype flag off.

```sh
view="$PWD/review/modern/mod-07/views/crossing.json"
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$view" "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
EVOLVING_DEV=1 EVOLVING_MOD06_CHECK=1 EVOLVING_MOD07_CHECK=1 build/bin/civheadless riverreview "$view" build/mod-07 --no-ids
```

## Placement and validation

Crossings require existing pavement at both kerbs. The renderer checks three parallel walking lines across the road and leaves at least 26 m between crossing centres. Paint replaces pieces of the asphalt triangles, preserving the original grade. A regression fixture checks that a 1 cm gap of asphalt between two stripes survives clipping. Wider streets need room for a complete pair of dashes away from open junctions.

Lamp posts use the existing box batch and night emission. They are spaced at least 13 m apart, outside the carriageway and pedestrian areas. Illumination of surrounding surfaces and wet-road reflections remain MOD-20 work. Existing street ends and the road network are unchanged.

The headless check reads the final street, pavement and lamp buffers. It measures paint area and coverage, walks the crossings, checks lamp supports and verifies that the emissive heads were uploaded.

## Release-build checks

| Seed | Year | Crossings | Centre dashes | Lights | Geometry |
|---|---:|---:|---:|---:|---|
| 7 | 7410 | 5 | 14 | 107 | Pass |
| 1 | 7800 | 5 | 16 | 98 | Pass |
| 11 | 7800 | 6 | 20 | 109 | Pass |

All four matched cameras and the installed Timeline captures were reviewed. MOD-03 through MOD-06 passed on seed 7, including all 89 entrance links. The Industrial transition retained the mill and its access through direct open, scrub and jump. Determinism repeated the MOD-06 river mesh hash c2f7e47d976b0fdb and terrain hash afae9fd6a5fe4625. Build, verification, install, installed saver check, Player launch and Timeline navigation passed. Sustained performance and the full seed matrix remain MOD-22 work.
