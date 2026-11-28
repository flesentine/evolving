# BRZ-09 Bronze Age pens and pasture

Small sheep groups favor suitable paddocks. Unpenned sheep can use dry
pasture. Cattle receive more space on gentler ground, and pigs stay by court
edges. The Bronze Age uses the existing three species meshes, with seeded
spacing, orientation and scale. The animals hold their poses in these sites.
BRZ-10 will add walking, feeding phases and gate crossings.

The planner checks the group envelope against submitted ground, water, banks,
crops, courts, household work areas and the paddock approaches. It reserves
the gate aisle and checks each planted hoof. A court gets a group only where
all members fit. The existing enclosure planner still suppresses paddocks
on unsuitable ground.

## Matched views

Each comparison uses seed 8 at year 1450, with BRZ-08 on the left and BRZ-09
on the right.

- [Sheep and the open gate](paddock-before-after.jpg)
- [Paddock overhead](paddock-overhead-before-after.jpg)
- [Cattle in pasture](pasture-before-after.jpg)
- [Pigs by the court](yard-edge-before-after.jpg)
- [All three sites in the installed Timeline](timeline-livestock.jpg)

## Explore in the installed Timeline

From the repository root, run this to visit the paddock at year 1450.

```sh
EVOLVING_DEV=1 EVOLVING_NEO01=0 \
  EVOLVING_NEO01_VIEW="$PWD/review/bronze/brz-09/views/paddock.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

Use `paddock-overhead.json`, `pasture.json` or `yard-edge.json` for the
other sites.

## Repeat the checks

```sh
./Scripts/verify.sh
build/bin/civheadless bronzeherdplacementcheck build/brz-09
build/bin/civheadless bronzeenclosurecheck build/brz-09-enclosures
build/bin/civheadless bronzeharvestcheck build/brz-09-harvest
build/bin/civheadless neolithicherds build/brz-09-neolithic
./Scripts/install.sh
```

The placement checker reads the uploaded instance transforms and enclosure
triangles. It checks hoof support and projects the rendered animal assets
against the gate, fixtures, banks, crops and paths. It also checks exact
rebuild and saved-frame replay, and the transition out of Bronze.

| Seed | Year | Animals | Stocked paddocks | Pasture groups | Yard-edge groups |
|---:|---:|---:|---:|---:|---:|
| 8 | 810 | 48 | 1 | 11 | 6 |
| 8 | 1450 | 64 | 3 | 13 | 8 |
| 8 | 1990 | 64 | 3 | 13 | 8 |
| 1 | 1450 | 64 | 2 | 14 | 8 |
| 10 | 1450 | 64 | 1 | 15 | 8 |

The enclosure regression checked 12 paddocks. Its flat upland fixture
produced a paddock, and the flooded, steep, and crop-blocked fixtures
suppressed it. Ten of the twelve submitted paddocks could house a sheep
group with the full gate aisle and approach left clear.

The Bronze harvest and Neolithic herd regressions passed. City, river and
submitted terrain hashes matched BRZ-08 at seed 8/year 1450 and seed 1/year
2336. Build, verify and install passed. The installed saver and Player
rendered year 1450, and the installed Timeline navigation and all three
habitat views passed.

A short native saver probe used seed 8, year 1450, and a 2560 × 1600
drawable on the same Mac. One twelve-second run per build measured
20.71 Metal presentations per second on BRZ-08 and 30.01 on BRZ-09.
First presentation took 7.71 s and 7.28 s, respectively. The longer
release comparison remains in BRZ-13.
