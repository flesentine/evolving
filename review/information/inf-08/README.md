# INF-08 · Information Age vehicles

The comparisons use seed 7 at year 8610, 11:00. Each pair shows the same camera before (INF-07, cae6c32) and after parking.

[Neighbourhood](town.jpg) · [Hatchback](hatch.jpg) · [Taxi](taxi.jpg) · [Crossover](crossover.jpg) · [Pickup](pickup.jpg) · [Delivery van](courier.jpg) · [City shuttle](shuttle.jpg)

[Contact sheet](contact-sheet.jpg) · [Editable Blender collection](../../../Assets/Information/information.blend) · [Authoring script](../../../Scripts/author_information_vehicles.py)

Street order determines the search order. Only accepted spaces advance the vehicle sequence. Every bay needs dry ground along a real street and a free strip of roughly 6.4 by 2.8 metres. The wheels fit the draped paving. A site is skipped if either edge of any tyre misses the surface by more than 30 mm. Moving traffic and responses to signals belong to INF-09.

## Replay

From the repository root, substitute any saved view name for taxi.

```sh
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/information/inf-08/views/taxi.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"

EVOLVING_DEV=1 EVOLVING_INF08_CHECK=1 build/bin/civheadless riverreview \
  review/information/inf-08/views/taxi.json build/inf-08 --no-ids
```

## Checks

Two fresh exports matched byte for byte. The 442 existing runtime meshes retained their hashes. The headless check requires all six models, distinct occupied bays, paved vehicle bounds clear of streets, water and banks, and tyre contact measured from transformed mesh vertices.

At year 8610 all 1,210 parked vehicles passed. Release and development builds reported the same vehicle coordinates and directions, street features, towers, gardens and links.

| Seed | Vehicles | Maximum tyre error (mm) |
|---:|---:|---:|
| 1 | 113 | 28.20 |
| 2 | 133 | 28.41 |
| 3 | 92 | 20.76 |
| 4 | 98 | 24.20 |
| 5 | 119 | 24.67 |
| 6 | 117 | 28.80 |
| 7 | 110 | 27.03 |
| 8 | 109 | 29.90 |
| 9 | 107 | 26.27 |
| 10 | 99 | 23.12 |
| 11 | 113 | 28.89 |

Seed 7 also passed development checks in years 9300 and 9990 with 112 vehicles each. Release checks passed for year 8610 determinism, the Harimfell café, Modern shops, the 15 Modern vehicles and the Modern transition. All seven matched pairs used identical saved view files. The close views show the taxi roof sign, crossover rails, pickup bed, van cargo box, shuttle windows and hatchback roof. The overhead view shows the pickup clear of the junction.

Build, verify and install passed. The installed saver, Companion, Timeline and Player matched the build. Player and Timeline started Metal on the M3 Pro and the Timeline navigation test passed.

## Installed Timeline

The seven installed windows showed the same vehicle types, bay positions and surroundings as the right-hand comparison frames. The app uses its own window aspect ratio and includes playback controls.

[Neighbourhood](installed-town.jpg) · [Hatchback](installed-hatch.jpg) · [Taxi](installed-taxi.jpg) · [Crossover](installed-crossover.jpg) · [Pickup](installed-pickup.jpg) · [Delivery van](installed-courier.jpg) · [City shuttle](installed-shuttle.jpg)
