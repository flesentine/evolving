# IND-13 · Two working towns across era changes

## Matched views

| Town | Comparison | What to look for |
|---|---|---|
| Zorenfell, seed 1 | [6190 and 6210](zorenfell.jpg) | The Renaissance mill, shaft and waterwheel remain beside the same bank. |
| Coranwick, seed 7 | [7390 and 7410](transition.jpg) | The tiled brick mill remains as the surrounding town changes. |
| Coranwick, seed 7 | [7399 and 7410](boundary.jpg) | The final Industrial mill is the source of the retained model. |
| Coranwick, seed 7 | [7410 before and after](modern.jpg) | The previous build left grass here. The new build adds the mill and a short paved entrance to the existing road. |

Each pair uses the same camera, hour, weather, season and animation time. The two towns have different cameras. The Modern structure is a retained building. Its former production and smoke effects end with the Industrial era.

## How placement works

Direct entry reconstructs the year-7399 layout once for the seed. Scrubbing through that year records the same candidates. The planner tries production buildings first, then single-entrance shops and villas. It only preserves one building where the associated town is still alive, the footprint is dry and clear, and a paved entrance can meet the current road or street. Sites without a fit stay unchanged. No Modern building is moved to make room.

The paving meets the actual low stone step. The roof overhang gave an incorrect door position in the first preview. The check samples the submitted step at three points and requires a rise of 0–20 cm. It also compares the mill instance, including colour and material, with the 7399 draw buffers. It checks a blocked fixture and compares all other building instances to the unmodified Modern planner using the renderer's supported placement terrain.

## Reproduce

From the repository root, run the following checks with the standard build.

```sh
build/bin/civheadless renaissancetransition build/ind-13-ren 1
build/bin/civheadless industrialtransition build/ind-13-modern 7
for mode in scrub jump; do
  cmp build/ind-13-modern/year-7410.png "build/ind-13-modern/year-7410-$mode.png"
done
```

Open the installed Timeline with the saved Modern camera. Substitute another [view](views) to inspect the earlier years.

```sh
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/industrial/ind-13/views/year-7410.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Installed Timeline

[6190](installed-year-6190.jpg) · [6210](installed-year-6210.jpg) · [7390](installed-year-7390.jpg) · [7399](installed-year-7399.jpg) · [7410](installed-year-7410.jpg)

Both standard transition checks passed. The 6210 and 7410 PNGs each matched across direct entry, stepping through the boundary and jumping over it. The Zorenfell images matched IND-12. The installed Timeline navigation check passed. The installed saver presented 45 frames during its 1.5-second smoke test, separate from IND-14's sustained performance check.
