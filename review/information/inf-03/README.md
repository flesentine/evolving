# INF-03 · Information Age homes

Ordinary residential plots in seed 7 at year 8610, hour 10, clear weather and animation time 4 seconds. Each pair uses the same saved camera, with INF-02 at `0ecdb6f` on the left and INF-03 on the right. The opt-in Harimfell café remains a separate reference scene.

| Housing form | Street comparison | Roof comparison | Installed Timeline | Buildings | Entrances |
|---|---|---|---|---:|---:|
| Single-storey solar bungalow | [Street](solar.jpg) | [Roof](solar-overhead.jpg) | [Timeline](installed-solar.jpg) | 18 | 18 |
| Paired brick townhouses | [Street](pair.jpg) | [Roof](pair-overhead.jpg) | [Timeline](installed-pair.jpg) | 17 | 34 |
| Stepped garden duplex | [Street](garden.jpg) | [Roof](garden-overhead.jpg) | [Timeline](installed-garden.jpg) | 13 | 13 |
| Four-storey balcony flats | [Street](flats.jpg) | [Roof](flats-overhead.jpg) | [Timeline](installed-flats.jpg) | 14 | 14 |

## Replay

Use any camera from [views](views). Run from the repository root.

```sh
view="$PWD/review/information/inf-03/views/pair.json"
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$view" "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
EVOLVING_DEV=1 EVOLVING_INF03_CHECK=1 build/bin/civheadless riverreview "$view" build/inf-03 --no-ids
```

## Placement

Only ground-level residential plots enter the housing pass. The settlement ID, seed and cell choose the form. The existing frontage fitter tries the original plot and nearby block positions, checks the terrain and exclusions, then fits a path from each entrance to the submitted street. Information Age streets use terrain-following paving so the links meet the road. Previously reserved buildings and the inherited water tower take priority. Failed sites retain their original building. The housing pass leaves simulation history and era boundaries alone.

## Assets

[Contact sheet](contact-sheet.jpg) · [Editable Blender source](../../../Assets/Information/information.blend) · [Initial authoring script](../../../Scripts/author_information_houses.py)

Edit the four objects in the Information Age collection and use the [INF-02 export instructions](../inf-02/README.md). The authoring script refuses to replace existing objects. The exposed foundation in Blender extends 1.6 m below the floor before scaling. In Timeline the foundation sits in the slope. Two fresh exports matched byte for byte. The default export added four meshes and preserved all 423 existing mesh hashes, including the café.

## Submitted geometry checks

The development renderer checked roof coverage from indexed triangles, including the upper room on the garden duplex. It checked foundation support, building separation, field, rail and water clearance, and a continuous path from each gate to a submitted street. The same checks ran on seed 7 in years 9300 and 9990.

| Seed | Year | Solar | Paired | Garden | Flats | Connected entrances |
|---:|---:|---:|---:|---:|---:|---:|
| 1 | 8610 | 10 | 8 | 7 | 11 | 44 |
| 2 | 8610 | 23 | 19 | 18 | 17 | 96 |
| 3 | 8610 | 9 | 4 | 6 | 12 | 35 |
| 4 | 8610 | 19 | 5 | 12 | 9 | 50 |
| 5 | 8610 | 17 | 9 | 13 | 8 | 56 |
| 6 | 8610 | 15 | 18 | 14 | 12 | 77 |
| 7 | 8610 | 18 | 17 | 13 | 14 | 79 |
| 8 | 8610 | 11 | 10 | 17 | 11 | 59 |
| 9 | 8610 | 17 | 16 | 24 | 20 | 93 |
| 10 | 8610 | 9 | 13 | 13 | 14 | 62 |
| 11 | 8610 | 15 | 14 | 13 | 14 | 70 |
| 7 | 9300 | 17 | 16 | 13 | 12 | 74 |
| 7 | 9990 | 17 | 16 | 12 | 13 | 74 |

## Release and visual checks

- All eight release camera records matched the INF-02 baseline. At year 8610 the seed 7 release checks found 62 grounded buildings and 79 connected entrances. All four forms were visible in the installed Timeline without the café override.
- The four previous Modern housing counts matched the INF-02 binary. The café reference check passed. The inherited Harimfell water tower passed direct entry, scrubbing and blocked-site suppression across years 8590, 8599 and 8610.
- The release verifier ran the build and passed the compatibility, bundle, lifecycle and era checks. The saver presented 49 frames in the 1.5 s smoke check. The installed bundles matched the build. Player started on Metal and Timeline passed its navigation test.
- The seed 7 determinism check at year 8610 matched the INF-02 hashes for geometry (`1a5f65b4d1ca6c08`), river mesh (`c2f7e47d976b0fdb`) and submitted terrain (`afae9fd6a5fe4625`). Housing was checked separately against the actual submitted instances.
- The entrance checks end at the local street. Some streets beyond the plots still end abruptly. The existing large people and animals remain visible in the wider scenes. These are follow-up items for INF-06, INF-17 and INF-19.
