# INF-11 · Public waterfront

A dry coastal lookout gives a neighbourhood a walk to the sea. Follow the paved path between the buildings to a timber deck with two benches facing the water, a life ring, a seaward railing and two lamps. Ferry landings belong to INF-12.

The planner visits settlements in ID order and accepts at most one lookout per island. It tries 18 m and 12 m decks set back from the sea. Both are 4 m wide. The terrain must stay dry with less than 2.1 m of relief under the deck. Piers reach the rendered ground. The approach must connect to the street across three walking lines and meet the deck directly or with up to three treads.

## Matched views

Seed 8, year 8610, animation time 4 seconds. Each pair shows INF-10 (4206836) on the left and INF-11 on the right. The baseline looks at the same stretch of empty coast.

[Street connection](town.jpg) · [Seaward view](promenade.jpg) · [Steps and seats](bench.jpg) · [Life ring](rescue.jpg) · [Dusk](dusk.jpg)

## Replay on the Mac

From the project root, open the installed Timeline at dusk. Double-click the scene to resume automatic camera movement.

```sh
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/information/inf-11/views/dusk.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

Run the required-presence check on the reference view.

```sh
EVOLVING_DEV=1 EVOLVING_INF11_CHECK=1 build/bin/civheadless riverreview \
  review/information/inf-11/views/promenade.json build/inf-11 --no-ids
```

## Placement checks

At year 8610 the development build placed a lookout on seeds 1, 2, 3, 5, 6, 8 and 10. No candidate cleared all placement gates on 4, 7, 9 or 11. Use EVOLVING_INF11_CHECK=matrix to allow omissions in a multi-seed run. An omission alone does not prove every possible location is unsuitable.

Seed 8 retained the same deck centre, orientation, height and street connection in development at years 8610, 9300 and 9990. The check compares submitted instances with planned transforms and colours, tests pier and furniture contact within 2 mm, checks the submitted paving and rejects a repeat placement on occupied ground.

## Installed Timeline

[Overhead](installed-town.jpg) · [Promenade](installed-promenade.jpg) · [Bench](installed-bench.jpg) · [Life ring](installed-rescue.jpg) · [Dusk](installed-dusk.jpg)

All five Timeline windows and all five matched pairs were inspected. The faceted coastline is visible in both versions. The release and development runs agreed on the recorded coordinates and omissions across seeds 1–11. INF-03 through INF-10 ran alongside INF-11. The reference café, Modern shops, rail and transition checks passed. Repeated seed 7 at year 8610 returned matching river and terrain hashes.

Scripts/verify.sh rebuilt the project and passed the bundle, lifecycle, upgrade, transfer and era render checks. Scripts/install.sh installed matching saver, Companion, Player and Timeline bundles. Timeline navigation passed and Player initialized Metal on the M3 Pro.
