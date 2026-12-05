# MED-06 · Medieval town gates and walls

A Medieval gatehouse follows the centreline of an existing inter-settlement road. A pointed stone vault spans a clear opening between two towers. Short curtain walls extend away from the road where the ground can support them. Sites without room for both towers and both wall wings are left unfortified.

The gate uses the shared approach and foundation checks. It respects fields, banks, water, the existing parish and other structures. Typical gate approaches use the original road surface through the vault. The [editable Medieval library](../../../Assets/Medieval/medieval.blend) includes the pointed vault and its masonry trim.

## Matched views

The MED-05 build is on the left in each pair.

| View | What to inspect |
|---|---|
| [Approach](approach.jpg) | The road passes through the vault between the two towers |
| [Overhead](overhead.jpg) | The gate follows the existing road and the short walls step with the terrain |
| [Omitted site](omitted.jpg) | An eligible town with an approach road where a gate could not be fitted |

## Replay and verify

Open **Evolving Timeline** from `~/Applications` and select Medieval. To load the exact approach camera from the repository root:

```sh
EVOLVING_DEV=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/medieval/med-06/views/approach.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

```sh
./Scripts/verify.sh
build/bin/civheadless medievalgates build/med-06-views
build/bin/civheadless classicalgatecheck build/med-06-classical-regression
```

## Results

| Seed | Year 3510 | Year 4250 | Year 4990 |
|---:|---:|---:|---:|
| 1 | 1 | 3 | 3 |
| 8 | 2 | 4 | 4 |

The counts refer to submitted Medieval gatehouses. Each held at least two grounded curtain-wall sections on both sides. Three tracks across every submitted gate approach passed continuity and obstruction checks, with at least 3.30 m of headroom under the submitted vault mesh. Nearby gates kept at least 38 m of separation. Direct-open and scrub placement matched exactly. A controlled case accepted the original approach and rejected the same location when its support grade became too steep. The omitted view shows Beladale at year 3510, where the foreground road has no gate.

The Classical gate and retained-wall checks passed, along with Medieval houses, streets, yards, and parishes. Seed 1 terrain and river mesh hashes matched MED-05 at years 3510 and 5010. The sampled year-5010 Renaissance determinism output also matched. All seven Medieval Blender exports matched on repeat.

Build, verify and install passed. Player launched, Timeline navigation passed, and the installed Timeline rendered all three saved views. The Mac display was locked during window capture. The gallery uses matched stills from the native renderer. The installed saver presented 46 frames in the 1.5-second smoke test.
