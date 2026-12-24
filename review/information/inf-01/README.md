# INF-01 · Harimfell café corner

Open the installed Timeline from the repository root. Use the ordinary view first, then change `ordinary.json` to `street.json` to see the tables and shopfront.

```sh
EVOLVING_DEV=1 EVOLVING_INF01=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/information/inf-01/views/ordinary.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

The preview requires both flags, seed 7 and year 8610. The west corner is about 30 m from the settlement centre. Look for the striped café awning, timber screens, two residential floors with wraparound balconies, rooftop planting and solar panels. The two patrons are posed for this study. Their routines and general placement across the island are future work.

## Matched views

The left image uses the merged Modern release at `905881b4dfeec404d4b98a785fd3d423d1ab1b1a`. The right image uses the preview. Each pair uses the same 1440 × 900 saved view, clear weather and animation time of four seconds. The first four views use hour 10 and season 0.18. The last preserves the [MOD-21 water tower camera](../../modern/mod-21/views/inherited.json), hour 14 and season 0.67.

| View | Comparison | Saved camera |
|---|---|---|
| Ordinary | [Street corner](ordinary.jpg) | [JSON](views/ordinary.json) |
| Close | [Café and apartments](street.jpg) | [JSON](views/street.json) |
| Overhead | [Block and streets](overhead.jpg) | [JSON](views/overhead.json) |
| Island | [Whole island](island.jpg) | [JSON](views/island.json) |
| Continuity | [Inherited water tower](continuity.jpg) | [JSON](views/continuity.json) |

## Replay and scope

```sh
EVOLVING_DEV=1 EVOLVING_INF01=1 build/bin/civheadless riverreview \
  review/information/inf-01/views/street.json /tmp/inf-01-street --no-ids
```

The reference uses existing instanced shapes. It replaces up to four overlapping generic buildings on one 8.4 m square parcel, fits nearby streets to terrain and uses a 1.75 m adult reference scale for the preview crowd. The replay checks submitted parts, foundation support, clearance from buildings and water, contact with both streets and retention of the Modern water tower. Street gaps and oversized neighbouring plots elsewhere in the existing grid remain visible. The simulation, saved-view schema and river geometry are unchanged.

## Installed checks

Inspected the installed Timeline at [ordinary zoom](installed-ordinary.jpg), [street level](installed-street.jpg) and [overhead](installed-overhead.jpg). The café remains visible at ordinary zoom, the close view shows both patrons and the overhead view shows the corner and roof panels. The installed navigation check passed.

- `./Scripts/verify.sh` ran the release build, compatibility, bundle, lifecycle and era renders. The saver presented 49 frames in the 1.5 s smoke check. This is not a sustained performance measurement.
- `./Scripts/install.sh` completed. The installed saver, Player, Timeline and Companion matched the built bundles recursively.
- All five pairs had identical saved camera records and passed the 244-part reference checks. The seed 7 MOD-21 transition check passed for years 8590, 8599 and 8610, including direct entry, scrubbing and blocked placement.
- Repeating the street render produced byte-identical PNGs within each configuration. Comparing the preview-disabled build with the original Modern binary showed 32 of 1,296,000 pixels differed by at most 2 levels per RGB channel. No visible change was apparent. The cause of that small cross-build difference is unresolved.
