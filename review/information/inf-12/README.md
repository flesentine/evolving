# INF-12 · Estuary ferry

A double-ended passenger boat links two sheltered stops. Follow the paved walk from a street to a covered landing. The boat opens its shore-side doors, extends a boarding plate, retracts it before departure and crosses to the other terminal. The two canopy colours distinguish the stops. The service is visual. It does not alter the population or transport economy, and individual passenger boarding is outside this ticket.

## Watch the crossing

From the repository root, launch the installed Timeline at seed 3, year 8610. The boat leaves after three seconds, calls at the opposite pier around 31 seconds and completes a round trip in about 62 seconds.

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 \
EVOLVING_REVIEW_VIEW="$PWD/review/information/inf-12/views/crossing.json" \
"$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

Omit EVOLVING_PLAY_REVIEW for a still. Use boarding.json for the open doors or dusk.json to look along the pier.

## Matched views

Each comparison uses the same recorded view on both sides. INF-11 (b8e51ca) is on the left. INF-12 is on the right.

[Boarding](boarding.jpg) · [Mid-channel](passage.jpg) · [Arrival](arrival.jpg) · [Dusk](dusk.jpg) · [Street connections](town.jpg)

## Placement and replay checks

The planner accepts at most one pair of terminals per island. It searches in settlement ID order and tries a straight stretch of navigable water 55–480 m long. Each landing requires a walk to a submitted street. Neither landing can occupy an existing promenade. Piers are 19, 27 or 36 m long. A failed search omits the service.

The 12 m hull draws 0.55 m. A 4 m wide corridor, extended by 6.5 m at either end, is checked at 0.5 m intervals for at least 0.90 m of water. The entire corridor must also clear the river footprint, banks and reserved obstacles. This is a sampled seabed test. No river or coastline mesh changes are involved.

```sh
EVOLVING_DEV=1 EVOLVING_INF12_CHECK=1 build/bin/civheadless riverreview \
  review/information/inf-12/views/boarding.json build/inf-12 --no-ids
```

The check compares submitted terminal and vessel instances, inspects hull vertices, checks pile contact within 2 mm and verifies both paths against submitted paving. It tests a blocked crossing and samples 241 phases for door timing and periodic travel. EVOLVING_INF12_CHECK=matrix allows suppressed sites and checks for leftover instances.

## Development matrix

| Seed | Crossing | Pier length | Round trip | Service at 9300 and 9990 |
|---|---:|---:|---:|---|
| 1 | 69.2 m | 19 m | 47.7 s | Same route |
| 3 | 104.7 m | 19 m | 61.9 s | Omitted at both dates |
| 5 | 84.3 m | 19 m | 53.7 s | Same route |
| 6 | 148.1 m | 27 m | 79.2 s | Same route |
| 10 | 71.4 m | 19 m | 48.5 s | Same route |

At year 8610 seeds 2, 4, 7, 8, 9 and 11 produced no qualifying pair. The matrix verified empty batches for those cases. Only the five operating islands were checked at the two later dates.

## Installed Timeline

Three captures from one uninterrupted playback at normal speed show [departure](installed-start.jpg), [mid-crossing](installed-middle.jpg) and [arrival](installed-end.jpg). The overhead crossing camera keeps both docks visible. The earlier low offshore camera framed open water during playback and was replaced.

Separate saved views show [boarding](installed-boarding.jpg), [the vessel](installed-passage.jpg), [the second terminal](installed-arrival.jpg), [dusk](installed-dusk.jpg) and [both street connections](installed-town.jpg). The angular coastline and dark shoreline edges are visible in the INF-11 baseline too.

The release and development matrix agreed on placements and omissions across seeds 1–11. INF-03 through INF-11 passed alongside the ferry checks. Repeating year 8610 on seed 3 produced matching geometry, river mesh and submitted terrain hashes. MOD-04 shops, MOD-11 rail, MOD-12 cargo, MOD-21 transition and the INF-01 reference passed.

Scripts/verify.sh rebuilt and verified the saver. Scripts/install.sh installed byte-matching bundles for the saver, Companion, Player and Timeline. Timeline navigation passed and Player initialized Metal on the M3 Pro.
