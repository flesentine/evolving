# IND-12 · Late Industrial station

Between years 7100 and 7399 an existing freight railway can gain one station. The open-ended train shed has iron supports, a glazed ridge, two brick booking rooms and a clock over a 3.14 m entrance. This is a visual addition. It keeps the freight route, train schedule and economy intact.

The search starts at the depot end and tries both sides of each straight stretch in a fixed order. It rejects a station if it cannot fit the entire building on suitable dry land and pave an approach to a public street. The platform starts outside the 3 m railway shoulder. Both the station and the walk reserve space for subsequent placement. In the 7250 comparison a pedestrian that would occupy the station site is absent.

## Compare the same cameras

The left image is IND-11. The right image includes IND-12. All views use seed 6, hour 14.1 and animation time 6 seconds.

| Year | Comparison | What to inspect |
|---|---|---|
| 7250 | [Overhead](overhead.jpg) | The station straddles the existing line. Its approach meets the street at the right. |
| 7250 | [Entrance](entrance.jpg) | Clock, booking windows and the clear passage to the platform |
| 7250 | [Shed](shed.jpg) | Locomotive passing between the iron columns and brick rooms |
| 7250 | [Approach](street.jpg) | Approach alignment and ridge glazing |
| 7099 | [Suppressed](suppressed.jpg) | The freight line operates before the opening year. Both PNGs are byte-identical. |
| 7100 | [Opening](opening.jpg) | Same camera as 7099, with the station beside the goods depot |

## Launch on the Mac

Run from the repository root. Remove EVOLVING_PLAY_REVIEW=1 to freeze the saved pose or choose another camera from [views](views).

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/industrial/ind-12/views/shed.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Reproduce the checks

```sh
for n in overhead entrance shed street opening suppressed; do
  mode=1
  if [ "$n" = suppressed ]; then mode=suppressed; fi
  EVOLVING_IND12_CHECK="$mode" build/bin/civheadless riverreview \
    "review/industrial/ind-12/views/$n.json" "build/ind-12/$n" || exit 1
done
for n in opening overhead; do
  EVOLVING_IND12_CHECK=scrub build/bin/civheadless riverreview \
    "review/industrial/ind-12/views/$n.json" "build/ind-12/scrub-$n" || exit 1
  cmp "build/ind-12/$n/normal.png" "build/ind-12/scrub-$n/normal.png" || exit 1
done
```

The geometry checks read the submitted station parts, railway, paving and street. They verify six ground contacts, overhead clearance, platform coverage, a continuous dry walk, and rejection with the corridor blocked or streets removed. The blocked corridor is a separate test fixture. The 7099 screenshot demonstrates the date restriction. Scrubbing from 7099 reproduced the direct-open PNGs at 7100 and 7250 byte for byte.

## Installed checks

[Overhead](installed-overhead.jpg) · [Entrance](installed-entrance.jpg) · [Train shed](installed-shed.jpg) · [7099](installed-suppressed.jpg) · [7100](installed-opening.jpg) · [12 live samples](live-shed.jpg)

The live sequence shows the loaded train leaving the shed, reversing and passing back through it. The standard build, verification, installation, Timeline navigation, IND-06 rail and IND-07 train checks passed. In 1.5 seconds the installed saver presented 36 frames during concurrent capture and 49 on its own at year 6848. The sustained performance check is due under IND-14.

The standard build matched five of six preview PNGs exactly. The entrance differed in 3,334 of 1,296,000 pixels by at most 5 of 255 per channel. The cause of the small cross-build difference is unresolved. The gallery uses the standard render. Its repeat capture and its scrub from 7099 were byte-identical to direct entry, as were the standard scrub comparisons for opening and overhead.
