# INF-10 · Local commuter service

One double-ended battery shuttle runs between two neighbourhood platforms on eligible Information Age islands. Both stations need a dry, paved connection from a stair to a submitted street. If the planner cannot fit both, it omits the service. This replaces the old train running alongside a road. It has no effect on passenger counts or the simulation economy.

## Matched views

Each pair uses the same saved camera and animation time in INF-09 (5ba6cb3) on the left and INF-10 on the right. Seed 7, year 8610.

[First station](station.jpg) · [Open doors](doors.jpg) · [Closed doors](closed.jpg) · [Mid-run](run.jpg) · [Far terminus](terminus.jpg) · [Both walking routes](town.jpg)

The 54 m track leaves space at both ends for the buffers and the 12 m carriage. The train travels 36 m between stops. The four-second dwell includes a half-second door slide each way, two seconds fully open and half a second stationary with the doors closed at each end of the dwell. Only the platform side opens. The blue canopy panels, ticket machine and suspended display are visual details. There is no animated boarding.

## Try it on the Mac

From the repository root, start the installed Timeline at the first station in motion. Omit EVOLVING_PLAY_REVIEW for a fixed frame.

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/information/inf-10/views/station.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"

EVOLVING_DEV=1 EVOLVING_INF10_CHECK=1 build/bin/civheadless riverreview \
  review/information/inf-10/views/doors.json build/inf-10 --no-ids
```

## Checking the service

The rail check compares the submitted train, wheel and station instances with direct replay. It checks indexed rails, grade, ground clearance, both pedestrian links and a blocked-track fixture. It measures tread contact at 241 points in the cycle. The commuter check also tests both stair landings and the actual yellow door leaves in the submitted frame, then samples 261 poses through the cycle. The opposite side must stay closed.

To repeat the seed matrix on the built executable, use a scratch directory for the saved views and PNGs.

```sh
set -e
out=$(mktemp -d)
for seed in {1..11}; do
  sed "s/\"seed\": 7/\"seed\": $seed/" review/information/inf-10/views/town.json > "$out/$seed.json"
  EVOLVING_DEV=1 EVOLVING_INF10_CHECK=1 EVOLVING_INF09_CHECK=1 EVOLVING_INF08_CHECK=1 \
    EVOLVING_INF07_CHECK=1 EVOLVING_INF06_CHECK=1 EVOLVING_INF05_CHECK=1 \
    EVOLVING_INF04_CHECK=1 EVOLVING_INF03_CHECK=1 build/bin/civheadless riverreview \
    "$out/$seed.json" "$out/$seed" --no-ids
done
```

## Results

The year 8610 matrix passed on seeds 1–11. Each had two connected platforms, a 54 m track and a 26 s service cycle. The maximum observed grade was 3.4993% against a 3.5% limit. The largest sampled tread error was 0.0074 mm against a 2 mm limit. The reported platform and access coordinates matched between development and release, as did the earlier district and vehicle checks. Seed 7 passed development checks at years 9300 and 9990.

### Placement changes from INF-09

The Information Age no longer reserves a road-offset railway before placing buildings. It fits the new track after reserving buildings, parking, pathways and fields. The following counts are diagnostic records for year 8610. Equal counts in this table indicate changed locations or schedules.

| Feature | Seeds and record counts before → after |
|---|---|
| Tower sites | 4 (13 → 15) |
| Greens | 6 (63 → 64) |
| Cycle lanes | 7 (47 → 47) |
| Parked vehicles | 3 (92 → 92), 4 (98 → 96), 10 (99 → 100), 11 (113 → 113) |
| Moving trips | 4 (23 → 23), 10 (25 → 26) |

Pedestrian links, crossings and signal locations were unchanged. All 309 release journeys passed the traffic checks.

Build, verification and installation passed. All four installed bundles matched the build. The navigation check passed and both Player and Timeline initialized Metal. The seed 7 determinism check, Harimfell café, Modern shops, Modern railway and Modern transition passed. Six matched headless pairs were inspected. The existing large pedestrian proportions visible near the first stop remain part of INF-17.

Three alternating runs per version with diagnostics disabled gave median headless station render times of 7.57 seconds for INF-09 and 7.56 seconds for INF-10. This includes startup and PNG output. First display and sustained frame rate remain part of INF-22.

## Installed Timeline · Pass

The installed Timeline matched the build for 2838759. Native navigation passed. All six window captures were compared with the matched renders at seed 7, year 8610. The platform doors opened at the stop, closed before departure and stayed closed in the mid-run view. The far stop showed the shuttle beside the platform. The overhead view showed both footpaths meeting the street network.

[First station](installed-station.jpg) · [Open](installed-doors.jpg) · [Closed](installed-closed.jpg) · [Mid-run](installed-run.jpg) · [Far terminus](installed-terminus.jpg) · [Walking connections](installed-town.jpg)
