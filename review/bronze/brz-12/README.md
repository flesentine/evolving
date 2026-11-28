# BRZ-12 Bronze homes in the Classical era

A living Classical settlement can keep up to two of its roundhouses from
the exact year-1999 Bronze layout. The renderer replays the Bronze road
footprint, tree reservations, and Neolithic inheritance to reconstruct
that layout even when Timeline opens directly at a Classical year.
It favors houses near the original settlement centre and checks that
they still have dry ground and clearance from roads, banks, and trees.
Each inherited home keeps its exact asset, transform, and material, with
a 35 cm clearance pad reserved before the next home is considered.

The Classical planner still generates its usual buildings and streets.
Temples, docks and aqueducts keep their existing sites. The renderer
removes conflicting ordinary placements and clips street triangles
where the reserved home pads intersect them. Inter-settlement roads
and settlement history keep their existing inputs.

## Comparisons

- [The same settlement at years 1990 and 2010](transition-1990-2010.jpg)
- [The year-2010 scene before and after BRZ-12](classical-before-after.jpg)

## Explore in the installed Timeline

From the repository root, this opens the saved Classical view. Open
`year-1990.json` to compare the same camera in late Bronze.

```sh
EVOLVING_DEV=1 EVOLVING_NEO01=0 \
  EVOLVING_NEO01_VIEW="$PWD/review/bronze/brz-12/views/year-2010.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

With the year-1990 view open, two presses of the right-arrow key move
Timeline to year 2010 at the same camera.

## Repeat the checks

```sh
./Scripts/verify.sh
build/bin/civheadless bronzetransitioncheck build/brz-12
build/bin/civheadless neolithictransition build/brz-12-neolithic
build/bin/civheadless bronzecommunalcheck build/brz-12-communal
./Scripts/install.sh
```

The transition check reads the submitted roundhouse instances at 1999
and 2010. It verifies exact retained transforms, the two-home cap, unchanged
settlement centres, terrain support, clearance against uploaded roads,
streets and fields, intact civic landmarks and aqueducts, and identical
homes on direct open and forward scrub.

Beladale, seed 8, keeps its settlement centre and two exact roundhouses
between the saved year-1990 and year-2010 scenes. The full checker verified
71 exact year-1999 homes in 37 living settlements across seeds 8, 1, and 10.
The Neolithic transition and late Bronze enclosure regressions passed.
City, river, and submitted terrain hashes matched BRZ-11 at seed 8/year
1990 and seed 1/year 2336.

Build, verify, and install passed. A native probe loaded the saver from the
installed Timeline bundle and used the Timeline scrub selector to render
2010 → 1990 → 2010. All 23 retained roundhouse transforms matched the direct
2010 launch exactly. The installed Timeline rendered both saved years, and
the installed Player and saver rendered year 2010. macOS rejected window
capture while the desktop was locked. The matched images above come from
the standard build's Metal renderer.
