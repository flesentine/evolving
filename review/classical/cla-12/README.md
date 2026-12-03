# CLA-12 · Late Classical amphitheatre

One eligible late Classical town can build a modest oval amphitheatre in years 3200–3499. Low earth banks, three seating treads and opposed entrances enclose an open arena. One approach meets the existing town street and the opposite entrance opens onto a dry exterior apron. Sites without enough dry ground or usable access omit the arena.

The open oval and edge-of-town siting draw on Silchester. The building’s dimensions, shallow stone treads and paths are an interpretation for the island. [English Heritage · Silchester Roman City Walls and Amphitheatre](https://www.english-heritage.org.uk/visit/places/silchester-roman-city-walls-and-amphitheatre/history/)

The floor and entrances are clipped to the rendered terrain. The bank toes follow that surface. The fitting reserves roads, fields, existing structures, river banks, and traffic footprints.

## Matched Norimton views

Each pair shows CLA-11 on the left and CLA-12 on the right, with the same camera and weather.

| View | Detail |
|---|---|
| [Overhead](overhead.jpg) | Open oval, three seating treads, and two opposed entries. |
| [Street approach](approach.jpg) | The path from Norimton's street through the entry and into the arena. |
| [Rain](rain.jpg) | The same entrance in rain. |
| Installed Timeline | [Overhead](timeline-overhead.jpg), [approach](timeline-approach.jpg), and [rain](timeline-rain.jpg). |

## Validation

At year 3490, Norimton (seed 8), Yelanwatch (seed 10), and Corewatch (seed 1) each submitted one arena with 6,840 bank vertices and two clear approaches. All three matched direct-open and scrub geometry. Blocking the available site suppressed the arena, and opening Norimton at years 3199 and 3500 submitted no arena. The seed-10 river mesh and terrain hashes matched CLA-11 at year 3490, and the river diagnostics passed.

Build, verification, and installation passed. Timeline navigation passed and all three saved views displayed in the installed Timeline. Player launched at year 2010 and the installed saver presented 38 frames in its 1.5-second launch smoke test.

## Replay

```sh
build/bin/civheadless classicalarenacheck build/cla-12-norimton 8 3490
```

Open the saved street approach in the installed Timeline from the repository root.

```sh
EVOLVING_DEV=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/classical/cla-12/views/approach.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```
