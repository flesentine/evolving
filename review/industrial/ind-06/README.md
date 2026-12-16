# IND-06 · Industrial freight railway

The Industrial railway starts at a paved loading yard beside an existing production building and ends at a goods depot. Both ends have buffer stops. The depot can serve rail freight on its own, and sites with a clear connection also get a road or street approach. The source is an existing Industrial building because the new mill and foundry ticket is still pending.

The planner fits the track to the submitted ground. The two rails, sleepers, ballast, and existing test train use the same alignment and height profile. The design grade limit is 4.5%, the minimum curve radius is 36 m, and fill is limited to 0.95 m. Routes that would intersect submitted roads, bridges, banks, or water are rejected. The Modern and later railway still uses the legacy alignment.

## Matched views

IND-04 is on the left and IND-06 is on the right. The captures share the same camera, seed, year, weather, and animation time. [Overhead corridor](corridor.jpg) · [Goods depot](depot.jpg) · [Production loading yard](loading.jpg)

## Validation

- Seed 1, year 6210 produced a 42 m, effectively straight route with a maximum grade of 4.5%. The submitted rails matched the fitted profile. The goods depot in this scene is rail-served.
- The blocked-corridor fixture rejected the route. An independent render reproduced its endpoints and measurements.
- IND-03 housing, all 153 IND-04 door approaches, and the inherited mill checks passed. The bridge check verified 16 spans with zero structure errors. River and terrain hashes matched IND-04. The year-7410 Modern still matched the baseline byte for byte.
- Build, verification, and installation passed. Timeline navigation passed, and both saved views rendered in the installed app. The screensaver presented 41 frames in the 1.5-second bundle smoke test. The existing simple train models are used for the preview. [Installed corridor](installed-corridor.jpg) · [Installed depot](installed-depot.jpg)

Run the native geometry check from the repository root after building.

```sh
EVOLVING_IND06_CHECK=1 build/bin/civheadless riverreview \
  review/industrial/ind-06/views/corridor.json build/industrial-rail-review
```

To open the saved overhead camera in the installed Timeline, run this from the repository root.

```sh
EVOLVING_DEV=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/industrial/ind-06/views/corridor.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```
