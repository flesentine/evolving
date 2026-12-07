# REN-12 · Renaissance-to-Industrial continuity

Seed 1. Each pair uses a fixed camera, hour, weather and animation time.

| Comparison | What to inspect |
|---|---|
| [Pelorgate, years 4990 and 5010](manor.jpg) | The town keeps its Medieval manor as the Renaissance streets and houses develop. |
| [Zorenfell, years 6190 and 6210](renaissance-industrial.jpg) | The town keeps its watermill and wheel while the roads and buildings around it change. |
| [Year 6210 before and after retention](industrial-comparison.jpg) | The same Industrial camera in the REN-11 build and the REN-12 build. |

Installed Timeline captures are available at [4990](installed-year-4990.jpg), [5010](installed-year-5010.jpg), [6190](installed-year-6190.jpg), and [6210](installed-year-6210.jpg).

Industrial placement replays the submitted year-6199 layout. It tries the mill, waterfront storehouse, and then the printing workshops in their submitted order. A new road, rail line, protected structure, or loss of suitable ground can disqualify a candidate. The first eligible landmark keeps its original transforms.

From the repository root, open the retained watermill at year 6210 in the installed Timeline. Replace the view filename with `year-4990.json`, `year-5010.json`, `year-6190.json`, or `year-6199.json` to review the other saved cameras.

```sh
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/renaissance/ren-12/views/year-6210.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

The headless checks exercise the same renderer and compare the submitted mesh instances across direct open and scrub paths.

```sh
build/bin/civheadless medievaltransition build/ren-12-manor 1
build/bin/civheadless renaissancetransition build/ren-12-industrial 1
```

At Pelorgate the year-4999 manor was submitted once, at its exact transform, in year 5010. At Zorenfell the submitted millhouse, wheel, and loading yard matched year 6199 in the year-6210 scene. Both transitions passed direct-open and scrub checks. The Industrial mill stayed clear of streets, roads, fields, and rail, and the obstructed fixture rejected every candidate. The city, submitted terrain, and river mesh hashes matched REN-11 on seed 1 at year 6210.

Build, verification, and installation passed. Timeline rendered all four saved years and passed the navigation check. Player rendered, and the installed screensaver presented frames in its bundle smoke test.

A cold seed-1 year-6210 headless scene build took 8.0–8.3 seconds in two alternating runs, up from 3.0–3.3 seconds before retention. The first Industrial open replays the source boundary and caches its candidates in that renderer. These timings measure scene construction. First display and sustained frame pacing remain part of REN-13.
