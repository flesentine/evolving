# MED-01 · Corewatch reference street

The Classical release is on the left of each comparison. The Medieval reference build is on the right. Both sides use the same saved camera, weather, and animation time at Corewatch, seed 1, year 3510.

| View | What to inspect |
|---|---|
| [Street](street.jpg) | The shop-house reads at street scale. Cobble lanes follow the ground through the junction. |
| [Close](close.jpg) | Timber posts, an open counter shutter, a recessed doorway, and a worker on the paved forecourt. |
| [Overhead](overhead.jpg) | The forecourt connects to the lane and the roof covers the shop. |
| [Island](island.jpg) | The settlement sits in the same valley and drainage network. |
| [Inherited wall](continuity.jpg) | The original Classical wall fragment and the street behind it. |

Medieval town streets use the same terrain draping code as Classical streets, with the Medieval cobble material. This removes the elevated Medieval curb ribbons. The Corewatch prototype is deliberately small. It uses the renderer's existing primitives for its first pass. MED-02 covers the editable Blender asset pipeline.

## Replay on the Mac

From the repository root, open Close in the installed Timeline. Use `street.json`, `overhead.json`, or `island.json` for the other views.

```sh
EVOLVING_DEV=1 EVOLVING_MED01=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/medieval/med-01/views/close.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

The prototype appears in the opt-in Corewatch view. Terrain-following Medieval streets also render in ordinary Timeline use.

## Validation

- The native Metal comparison verified the uploaded roof and foundation instances. The approach had continuous coverage on submitted paving and stayed within 8 mm of the specified 4 cm surface relief.
- The Classical transition fixture confirmed all four inherited wall and coping pieces, dry clearances, and exact direct-open and scrub placement.
- Seed 1 determinism outputs at years 3510 and 5010 matched the Classical release, including submitted river and terrain hashes and the diagnostic building transforms.
- Build, verify, and install passed. Player launched, the installed saver drew 51 frames in its 1.5-second smoke test, and Timeline passed native navigation. Timeline displayed the saved [street](timeline-street.jpg), [close](timeline-close.jpg), [overhead](timeline-overhead.jpg), and [island](timeline-island.jpg) views.
