# Bronze Age release review

The baseline is the merged Neolithic release `a349a9b3380633aae7beb488de5d016126b631d3`.
The Bronze runtime is `a3e69456cf6b71a0ec904e64b629a8782e658e60`.
BRZ-13 also updates the headless roundhouse fixture to check leakage into Medieval. The dedicated transition fixture still checks the exact retained Classical homes.

## Matched gallery

The Neolithic release is on the left and the Bronze release is on the right. Both sides use the same seed 8 view record, including fractional year, camera, hour, weather, animation time and viewport. Each rendered pair has byte-identical normalized view records.

| Year 1450 | Daylight | Dusk | Rain |
|---|---|---|---|
| Inland overhead | [Daylight](inland-overhead-daylight.jpg) | [Dusk](inland-overhead-dusk.jpg) | [Rain](inland-overhead-rain.jpg) |
| Inland close | [Daylight](inland-close-daylight.jpg) | [Dusk](inland-close-dusk.jpg) | [Rain](inland-close-rain.jpg) |
| Exposed overhead | [Daylight](exposed-overhead-daylight.jpg) | [Dusk](exposed-overhead-dusk.jpg) | [Rain](exposed-overhead-rain.jpg) |
| Exposed close | [Daylight](exposed-close-daylight.jpg) | [Dusk](exposed-close-dusk.jpg) | [Rain](exposed-close-rain.jpg) |

- [Year 1450 island](island-daylight.jpg). The river courses, shore and terrain match at island scale.
- Norimton at [790](transition-790.jpg) and [810](transition-810.jpg), using the same camera across the transition. The year-790 PNGs are byte-identical across builds.
- The Classical transition at [1990](transition-1990.jpg) and [2010](transition-2010.jpg), using the same camera across the transition.
- [Late communal enclosure at 1990](late-communal-1990.jpg).
- Installed Timeline windows at [inland daylight](installed-timeline-inland.jpg) and [exposed rain](installed-timeline-exposed.jpg).

The overhead and close comparisons show continuous thatch, foundations seated in the ground and working courts with space between homes. At the exposed site the inherited low stone homes remain identifiable beside the new roundhouses. The tighter BRZ-08 views include the [working hearth](../brz-08/README.md) at dusk.

## Seed matrix

[Paired check outcomes](check-matrix.tsv) and [seed-by-seed hashes and clearances](seed-results.tsv) cover seeds 1–11 at years 1450 and 2336. All 88 commands exited successfully. Each determinism command independently generated the same scene twice. Submitted terrain and river mesh hashes match the baseline for all 22 seed/year pairs. The full river diagnostic matches at 2336. At 1450, the only changed river metric is nearest object clearance, an intentional result of relocating buildings. Its value is recorded for each seed. All placement diagnostics pass. Bronze building counts and layout hashes change at 1450 as intended. At 2336, the raw determinism report matches the baseline. Submitted retention is tested independently in the year-2010 renderer fixture.

Blender 5.2 exported all 43 Bronze meshes in two fresh processes. Each export matched the other and the checked-in runtime meshes byte for byte.

## Native verification and release

`./Scripts/verify.sh` ran `./Scripts/build.sh`, loaded and presented the saver, checked world upgrade and transfer, exercised sleep and wake, and rendered years 500, 5000 and 10000. `./Scripts/install.sh` installed the saver, Timeline and Player. Installed executables and the saver resources in all three bundles matched the verified build. Timeline's navigation check passed. Both installed desktop apps completed Metal rendering at seed 8, year 1450. The two screenshots above come from the installed Timeline.

The release PR records the paired 60-second native benchmarks and required GitHub checks. Its size and changes to the Blender authoring scripts exceed the existing hands-free merge eligibility rules. The complete patch and review evidence are preserved on the feature branch.

## Replay and launch

From the repository root, replay either the renderer view or the same camera in the installed Timeline.

```sh
build/bin/civheadless riverreview review/bronze/brz-13/views/inland-close-daylight.json build/brz-13-replay --no-ids
EVOLVING_DEV=1 EVOLVING_NEO01=0 \
  EVOLVING_NEO01_VIEW="$PWD/review/bronze/brz-13/views/inland-close-daylight.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

For normal exploration, open the apps without the review environment. Use Shift-drag, right-drag or Move mode to pan in Timeline.

```sh
open "$HOME/Applications/Evolving Timeline.app"
open "$HOME/Applications/Evolving Player.app"
```

Select Evolving in **System Settings → Screen Saver** to preview the installed saver.
