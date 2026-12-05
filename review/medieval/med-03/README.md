# MED-03 · Medieval houses, shops, and workshops

Medieval burgage plots use three normal building forms. The low longhouse has a thatched roof and a broad wall facing the plot frontage. Commercial plots can hold a narrow timber shop with a counter and recessed doorway, or a two-storey masonry merchant's house with a tiled roof and chimney.

Before placing each home, the renderer reserves submitted streets, roads, fields, banks, civic objects, trees and the inherited wall. It checks the foundation against the rendered terrain and keeps space behind the house within the plot. If the usual spot is blocked, it tries a limited set of offsets in that plot, then uses unoccupied plots already in the settlement plan up to the original housing allowance.

The matched images use the same seed, year, camera, daylight and animation time on both builds. The MED-02 baseline is on the left.

| Form | Street | Overhead |
|---|---|---|
| Longhouse | [Street](longhouse-street.jpg) | [Overhead](longhouse-overhead.jpg) |
| Timber shop | [Street](reference-shop-street.jpg) | [Overhead](reference-shop-overhead.jpg) |
| Merchant's house | [Street](merchant-house-street.jpg) | [Overhead](merchant-house-overhead.jpg) |

[Wider settlement comparison](town.jpg)

## Replay in Timeline

Open **Evolving Timeline** from `~/Applications` and select Medieval. To load the exact longhouse street view from the repository root, run:

```sh
EVOLVING_DEV=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/medieval/med-03/views/longhouse-street.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

Replace the JSON filename with another file from [views](views) to inspect a different building. These are ordinary Medieval buildings and appear without the opt-in MED-01 scene.

## Reproduce the checks

```sh
./Scripts/verify.sh
build/bin/civheadless medievalhouses build/med-03-views
build/bin/civheadless classicaltransitioncheck build/med-03-continuity 8
```

## Results

- All three submitted meshes passed 441 roof-coverage probes each. Seed 1 rendered 40 ordinary homes in year 3510, 52 in year 4250, and 78 in year 4990. All passed foundation, clearance, and exact replay checks. Where the floor needed a step, the renderer fitted a stone tread against the same terrain.
- Seed 1 submitted terrain and river mesh hashes matched MED-02 at years 3510 and 5010. The original Corewatch prototype kept its location and passed the saved-view check. Beladale retained the exact four Classical wall and coping pieces on direct opening and scrubbing.
- Build, verify and install passed. The installed Player launched, Timeline navigation passed, and Timeline rendered the four saved street and settlement views on Metal. The desktop locked before screen capture, so the gallery shows matched native-renderer stills. The installed saver presented 50 frames in its 1.5-second smoke test.
- The shopfronts and houses have readable entrances and more room around them. The town comparison still shows sparse frontages. Connected market streets, rear yards, and lanes are part of MED-04.
