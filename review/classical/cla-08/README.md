# CLA-08 · Public baths

Belfell gets a compact masonry bathhouse with two tiled wings, a sheltered portico, and an open courtyard. The courtyard gate faces a paved approach. The warm pool sits to one side of the walking lane. Steam rises from that pool as the sun goes down.

The placement uses the submitted terrain, town streets, and wet footprints. A bath needs room for a supported foundation and an approach, and it is eligible only in a larger town with enough head from its public water supply. The connection to the town supply is implied underground. The bath geometry and courtyard are a stylized interpretation informed by the sequence of rooms in the Wroxeter public baths. [English Heritage · Wroxeter Roman City](https://www.english-heritage.org.uk/visit/places/wroxeter-roman-city/history/description/)

The bathhouse mesh is editable in the [Classical Blender library](../../../Assets/Classical/classical.blend). It exports through the shared Classical pipeline.

Two fresh Blender exports matched byte for byte. The bathhouse adds 834 triangles and leaves the six earlier Classical export meshes unchanged. The fixture checks the submitted building, courtyard opening, road connection, pool, and steam against the same terrain used by the renderer.

## Matched views

CLA-07 is on the left and CLA-08 is on the right. Each pair uses the same saved weather, camera, and animation time.

| View | What to inspect |
|---|---|
| [Daylight](daylight.jpg) | Entrance, tiled roofs, sheltered portico, and open courtyard. |
| [Rain](rain.jpg) | The paved route from the street to the threshold. |
| [Dusk](dusk.jpg) | The warm pool and steam in the courtyard. |
| [Installed Timeline](timeline-dusk.jpg) | Native Mac capture of the saved dusk view. |

## Validation

- Belfell, seed 10, year 2750. All 363 roof probes passed. The submitted entrance was clear and dry in daylight and rain, with 0.59 m of head between the public basin and the bath pool. The dusk view submitted 12 steam puffs and matched the scrub replay pixel for pixel.
- Seed 10 at year 2750 repeated deterministically. The river mesh hash `afe944fa00b9d55a` and submitted terrain hash `51044ffe736664eb` matched the earlier Classical checks. River diagnostics passed with zero static placement footprint violations.
- The build, verification, and install scripts passed. The installed Timeline displayed all three saved views and passed its navigation check. Player rendered year 2010, and the installed saver presented 49 frames in a 1.5-second launch smoke test.

## Replay

```sh
build/bin/civheadless classicalbathcheck build/cla-08-fixture 10 2750
```

Open the saved Belfell dusk view in the installed Timeline from the repository root.

```sh
EVOLVING_DEV=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/classical/cla-08/views/dusk.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```
