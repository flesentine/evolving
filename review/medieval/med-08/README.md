# MED-08 · Working Medieval quay

An eligible coastal town can have a timber landing, a dry cargo apron, and a timber storehouse on a stone skirt. Six piles reach the seabed and a short line ties a shallow-draft coaster to the landing. Crates sit off the walking routes. The same surveyed port geometry connects the berth, storehouse doorway, and town paving. This replaces the decorative Medieval piers.

The coastal survey tests shelter, seabed depth, a low shore shelf, and distance from river mouths. The [editable Blender library](../../../Assets/Medieval/medieval.blend) includes the store and coaster.

## Matched views

The MED-07 build appears on the left.

| View | What to inspect |
|---|---|
| [Landing](landing.jpg) | Coaster, pile-supported deck, cargo apron, and storehouse |
| [Overhead](overhead.jpg) | A dry route from the shore to the town streets |
| [Exposed shore](exposed.jpg) | An unsuitable site in the same world |

## Replay and verify

Open **Evolving Timeline** from `~/Applications` and select Medieval. To open the exact saved quay camera from the repository root:

```sh
EVOLVING_DEV=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/medieval/med-08/views/landing.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

```sh
./Scripts/verify.sh
build/bin/civheadless medievalquay build/med-08-views
build/bin/civheadless classicalwaterfrontcheck build/med-08-classical-regression 1 2750
```

## Results

- Galebridge passed at seed 1 and years 3510, 4250, and 4990. The check inspected the uploaded deck, six seabed-supported piles, the dry storehouse foundation, and the hull and berth within the submitted ocean. Three tracks along the cargo route connected the town, apron, deck, and store. Cargo remained clear of the walking lanes. Direct-open and scrub produced identical placement.
- The same island supplied a rejected exposed shore. All ten Medieval assets matched on repeat export. The Classical Galebridge harbor, gates, retained wall, and prior Medieval regressions passed. River and terrain hashes matched MED-07 at years 2750, 4250, and 5010 for seed 1. The Classical and Renaissance determinism logs also matched.
- Build, verify, and install passed. Player launched, Timeline navigation passed, and the installed Timeline rendered all three review views on Metal. The display was locked during window capture, so the gallery contains matched native-renderer stills. The installed saver presented 52 frames in its 1.5-second smoke test.
