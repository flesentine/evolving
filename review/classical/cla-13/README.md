# CLA-13 · Bronze and Medieval continuity

Beladale keeps its two reviewed Bronze homes at the same coordinates as the town enters the Classical era.

A short curtain-wall fragment can survive into the Medieval era. Each piece comes from the ordinary year-3499 Classical gate placement and retains its exact transform, colour, and material. The renderer checks its foundation against the submitted terrain and the current Medieval road layout, then clears its immediate footprint from streets and building plots. Nearby civic buildings and road furniture are reserved during fitting. The Medieval settlement centre and simulation history stay where they were.

The year-3499 prepass shares the existing terrain and renderer. It stops after placing the gates, caches the result by seed, and runs before building the requested Medieval scene. The retained structure is derived from the seed and year rather than saved as an additional piece of simulation state.

## Matched comparisons

| View | What it shows |
|---|---|
| [Beladale, 1990 → 2010](beladale.jpg) | Two late Bronze homes still occupy the same plots in the Classical town. |
| [Corewatch, 3490 → 3510](transition.jpg) | The same two capped curtain-wall spans stand at the old gate site. |
| [Corewatch, 3499 → 3510](boundary.jpg) | The exact source layout at the Classical boundary. |
| [Corewatch, year 3510 before and after](medieval.jpg) | The fragment's effect on the same Medieval scene and camera. |
| Installed Timeline | [Beladale 2010](timeline-2010.jpg), [Corewatch 3490](timeline-3490.jpg), and [Corewatch 3510](timeline-3510.jpg). |

The low-angle Medieval view at Beladale has an elevated street trim in the foreground. The same trim appears in CLA-12. The matched Corewatch views give a clear sightline to the retained masonry.

## Validation

Corewatch (seed 1), Beladale (seed 8), and Karimwatch (seed 10) each retained four exact wall and coping pieces from year 3499. All four pieces were present in each town's year-3490 view. The settlement centres, the remaining Medieval building transforms, and the submitted pieces matched the continuity and scrub checks. The seed-8 river and submitted terrain hashes matched CLA-12 at year 3510. The Bronze inheritance suite confirmed both Beladale roundhouses against the submitted year-1999 layout.

Build, verification, and install passed. The installed Timeline displayed the three saved scenes and passed its navigation check. Player and the saver passed their launch smoke tests.

## Replay

```sh
build/bin/civheadless classicaltransitioncheck build/cla-13-corewatch 1
build/bin/civheadless bronzetransitioncheck build/cla-13-beladale
```

Open the Medieval view in the installed Timeline from the repository root.

```sh
EVOLVING_DEV=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/classical/cla-13/views/year-3510.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```
