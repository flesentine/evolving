# INF-14 · Telecommunications

The Information Age gains one visual relay on eligible islands. A 25.3 m lattice mast carries three banks of three sector panels and a beacon. Two vented cabinets sit beside the footings on a fenced pad with a service opening. The relay has no effect on population, communications coverage or the simulation economy.

## Inspect in Timeline

From the repository root, launch the installed app at seed 5, year 8610.

```sh
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/information/inf-14/views/mast.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

The matched images show INF-13 (7d98455) at left and INF-14 at right.

[Mast](mast.jpg) · [Equipment](equipment.jpg) · [Dusk](dusk.jpg) · [District](district.jpg)

## Placement checks

Settlements are searched in ID order at four distances. An 8 m square must be clear and dry, with at most 0.65 m relief sampled at 0.5 m intervals. The planner reserves the site after the ferry and airfield, checks the strip and apron, and excludes sites within 14 m of the sampled flight centreline. An unsuccessful search omits the relay.

```sh
EVOLVING_DEV=1 EVOLVING_INF14_CHECK=1 build/bin/civheadless riverreview \
  review/information/inf-14/views/mast.json build/inf-14 --no-ids
```

The check compares submitted box transforms and colours, checks that the pad spans the terrain on a 21 × 21 grid, counts panels, checks base contacts and rejects the occupied site. The development run at year 8610 placed one relay on each of seeds 1–11.

## Installed Timeline

[Mast](installed-mast.jpg) · [Equipment](installed-equipment.jpg) · [Dusk](installed-dusk.jpg) · [District](installed-district.jpg)

All four installed views and matched comparisons were inspected. The animal visible on the original plot is excluded from the new compound. The service opening faces open ground. There is no new access road.

All 11 release sites matched the development coordinates. The previous Information Age checks ran alongside INF-14. Repeated seed 5 at 8610 returned identical geometry, river and terrain hashes. The reference café, Modern shops, rail, port, airport and transition checks passed.

Scripts/verify.sh rebuilt and verified the saver. Scripts/install.sh installed matching saver, Companion, Player and Timeline bundles. Timeline navigation passed and Player started Metal on the M3 Pro.
