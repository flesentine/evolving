# MED-13 · Continuity across the Medieval era

The Renaissance can retain one exact landmark from the submitted year-4999 Medieval layout. A supported fortified manor has first priority. An eligible parish church can survive when the manor is absent or conflicts with a Renaissance road, civic work, tree, or wet footprint. If no landmark fits, the Renaissance builds normally.

The retained building keeps its original mesh, transform, and settlement. New plots, street ribbons, and field instances clear the reservation. The exterior street and paving come from the active era. The existing Classical wall inheritance into Medieval still uses its exact year-3499 source.

## Matched views

| View | Comparison |
|---|---|
| Pelorgate, seed 1 | [Years 4990, 4999, and 5010, left to right](medieval-to-renaissance.jpg) |
| Pelorgate, seed 1 | [Year 5010 in MED-12 and MED-13](renaissance-before-after.jpg) |
| Classical wall, seed 8 | [Years 3490, 3499, and 3510, left to right](classical-to-medieval.jpg) |

From the repository root, open the retained manor in the installed Timeline:

```sh
EVOLVING_DEV=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/medieval/med-13/views/year-5010.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Reproduce the checks

```sh
./Scripts/verify.sh
build/bin/civheadless medievaltransition build/med-13-views 1
build/bin/civheadless classicaltransitioncheck build/med-13-classical 8
```

## Validation

- Seed 1 retained Pelorgate’s fortified manor. Seed 8 retained Karimgate’s. Both matched the submitted year-4999 mesh and transform, kept their settlement centres, and replayed by direct-open and cross-era scrub.
- The Renaissance checks verified that street, crop, water, and neighboring building footprints clear the landmark. A blocked site rejected all candidates. Unaffected Renaissance building transforms matched the ordinary city layout.
- Seed 8 kept four exact Classical wall and coping pieces at Beladale. The submitted source was confirmed at years 3490 and 3499, and the same pieces were verified at year 3510.
- Seed 1 determinism output matched MED-12 at years 3490, 3510, 4999, and 5010, including submitted terrain and river mesh hashes.
- Build, verify, and install passed. Player rendered year 5010, Timeline navigation passed, and the installed Timeline rendered all four boundary views. The display was locked during window capture, so the gallery uses native-renderer stills. The installed saver presented 48 frames in its 1.5-second smoke test.
