# MOD-21 · A water tower at Harimfell

The Modern skyline gains a blue and cream municipal water tower. The tower has a concrete pad, steel cross-bracing, an external ladder and a railed inspection deck. It is a visual landmark. It does not change the simulation's water supply, settlement positions, population or saved views.

## Gallery

All pairs use seed 7, the same camera within each pair, hour 14 and animation time 4 seconds.

| Comparison | What to look for |
|---|---|
| [Coranwick, 7390 and 7410](mill.jpg) | The brick textile mill and its entrance survive the change from Industrial to Modern. |
| [Harimfell, 8590 and 8610](transition.jpg) | The towers of the Information era grow around the same municipal tank. |
| [Final Modern year and 8610](boundary.jpg) | The year-8599 structure is the source for inheritance. |
| [Close](detail.jpg) · [Overhead](overhead.jpg) · [Inherited](inherited.jpg) | MOD-20 at left and MOD-21 at right, matching year and camera. |

## Placement and checks

The renderer searches in settlement ID order, tries fixed distances and bearings and places at most one tower. It prefers higher ground outside the planned town envelope and reserves the tower before factories, power corridors, recreation and harvest plots. It needs a dry 14 m square with less than 0.95 m of relief across the foundation samples. The placement excludes buildings, trees, roads, fields, banks, water and reserved infrastructure. The Modern planner also checks low flight paths. The Information era keeps the final Modern tower only when its town survives and its footprint remains clear. It does not relocate a blocked tower.

The transition check compares the transforms, colours and materials read from the two instance batches. It also checks settlement identity, 48 footing samples, dry clearance, a deliberately blocked site, direct opening and scrubbing. The Industrial check counts parked vehicle meshes separately from buildings and still compares both on replay.

## Replay on the Mac

Run from the project root. Substitute inherited.json for the Information era, or year-7410.json for the mill.

```sh
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/modern/mod-21/views/detail.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"

build/bin/civheadless moderntransition build/check-tower 7
build/bin/civheadless industrialtransition build/check-mill 7
```

## Validation

The development build passed all 11 seeds at 8590, 8599 and 8610. Each tower has 97 submitted parts. Early versions moved the Uladale tower between 8590 and 8599. The final reservation order and elevation preference passed the same seed 2 regression. Tests cover the three sampled years, not every intervening year.

The seed 7 mill check passed for the 7399 structure, town centre, access and blocked-site fixture, including direct entry, scrub and jump to 7410. The earlier check failed even on the MOD-20 binary because parked vehicles were included in its structure count.

The 8610 view also shows large background pedestrians. Information-era character scale is outside this landmark change.

## Installed Timeline

[Coranwick mill, 7410](installed-year-7410.jpg) · [Harimfell tower, 8599](installed-detail.jpg) · [Inherited tower, 8610](installed-inherited.jpg)

Build, verification, installation and native Timeline navigation passed. The installed Timeline binary matched the release build. The release transition check passed on seeds 2 and 7. The close and inherited PNGs from the release renderer matched the development originals byte for byte.
