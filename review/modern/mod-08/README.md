# MOD-08 · Parked vehicles

The five models share the [editable Modern collection](../../../Assets/Modern/modern.blend) and the existing building atlas. The [authoring script](../../../Scripts/author_modern_vehicles.py) replaces only the five named meshes. Use the [Modern exporter](../mod-02/README.md) to keep manual Blender edits. The cars and commercial vehicles are original interpretations of mid-century road transport. The bus is a short local minibus sized for the existing parallel bays.

| Vehicle | Length | Triangles | Matched MOD-07 and MOD-08 views |
|---|---:|---:|---|
| Two-tone saloon | 4.29 m | 820 | [Street](saloon.jpg) |
| Estate with roof bars | 4.69 m | 844 | [Street](estate.jpg) |
| Local minibus | 5.43 m | 1,004 | [Street](minibus.jpg) |
| Box lorry | 5.23 m | 872 | [Street](lorry.jpg) |
| Bicycle with kickstand | 1.77 m | 452 | [Street](bicycle.jpg) |

## Replay

Each comparison uses the same [saved camera](views), seed 7, year 7410 and animation time on both sides. Choose a vehicle by its filename. From the repository root after installation, run

```sh
view="$PWD/review/modern/mod-08/views/saloon.json"
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$view" "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

To check the fleet in the headless renderer, use

```sh
EVOLVING_DEV=1 EVOLVING_MOD08_CHECK=1 EVOLVING_MOD07_CHECK=1 EVOLVING_MOD06_CHECK=1 \
  build/bin/civheadless riverreview "$view" build/mod-08-check --no-ids
```

The fixture requires all five models. It checks tyre points from the Metal vertex buffers against the submitted paving, verifies one vehicle per occupied bay and rejects footprints touching the carriageway, banks or water. Parking follows stable bay order and leaves some bays free. Moving traffic still uses the existing system. Lane movement and passenger service belong to MOD-09 and MOD-10.

## Results

[Original MOD-06 parking camera, before and after](neighbourhood.jpg)

Two Blender 5.2 exports produced identical bytes across 16 assets. All 11 existing meshes matched their previous runtime versions. The five vehicles use the existing instance and shadow paths. The final saloon PNG matched between the optimized preview and release binaries.

| Seed | Year | Occupied bays | Largest absolute tyre error | MOD-08 and MOD-07 |
|---|---:|---:|---:|---|
| 7 | 7410 | 15 | 6.5 mm | Pass |
| 1 | 7800 | 11 | 27.2 mm | Pass |
| 11 | 7800 | 16 | 8.4 mm | Pass |

The 30 mm test limit applies at the vertices across the tyre width. Axle centres must fit the slope within 25 mm for placement. The original seed 7 neighbourhood check passed with all 89 entrances. A separate MOD-06 check at seed 1, year 7800 reported missing or wet pavement at (0.17131428, −0.008156839) world units. The unmodified MOD-07 binary reproduced the identical failure. The [MOD-06 follow-up](../mod-06/README.md#seed-1-pavement-regression) confirmed a rounded centroid outside a dry, submitted face and fixed the check. Background pedestrian proportions remain MOD-17 work.

## Installed Timeline

[Saloon](installed-saloon.jpg) · [Minibus in playback](installed-minibus.jpg) · [Bicycle](installed-bicycle.jpg)

The minibus window was running at year 7414. The matched pairs above use year 7410. After the initial visual check, the bonnet and windows were changed to solid atlas swatches and the minibus doors moved between axles. The five final resources were refreshed and the saver re-signed before app packaging. Signatures and resource bytes were checked in all three bundles. Build, verification, installation and native navigation passed.
