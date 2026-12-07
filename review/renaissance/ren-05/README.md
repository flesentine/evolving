# REN-05 · Gates and approaches

Seed 3, year 6190. The left panels show REN-04, and the right panels show REN-05. Each pair uses the same camera, hour, weather, and animation time.

| View | What to inspect |
|---|---|
| [Pelidale gate](gate.jpg) | The road passes between the brick-toned towers beneath the stone arch. |
| [Pelidale overhead](overhead.jpg) | The wall wings end clear of roads and the short paved link joins the town street. |
| [Town-side approach](approach.jpg) | The new paving turns from the raised approach road into the street network. |
| [Durnosholm omitted site](omitted.jpg) | The road remains open where no gate fits. |

[Installed Timeline screenshot](installed-timeline.jpg)

The old angle-based wall circuits gave way to short, independently supported wall wings beside real approaches. The portal spans the carriageway and its shoulders. Foundations, steeper terrain, fields, buildings, roads, civic paving, river banks, and wet ground constrain placement. A town-side link is added where a walkable join fits.

| Fixture | Gates | Paved town links |
|---|---:|---:|
| Seed 1, year 5010 | 4 | 1 |
| Seed 8, year 5750 | 2 | 0 |
| Seed 3, year 6190 | 5 | 2 |

The geometry check reads the draw buffers for supported foundations, dry wall footprints, and three continuous lanes under the arch with at least 3.3 m of headroom. It checks the full road and paving connections for the emitted links, reproduces gate transforms after scrubbing, and rejects the same gate when its foundation grade is deliberately steepened. Seed 1 at year 6190 offered no qualifying gate in the separate placement probe.

Build, verification, and installation passed. The installed saver presented 50 frames in its 1.5-second smoke test. Player rendered year 5010. The installed Timeline rendered all four saved views and passed its navigation check. The REN-04 square and Classical gate regressions passed, and seed 3 terrain and river mesh hashes matched REN-04 at year 6190.

Reproduce the submitted geometry check or open the gate view from the repository root.

```sh
build/bin/civheadless renaissancegatecheck build/ren-05-check 3 6190

EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/renaissance/ren-05/views/gate.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```
