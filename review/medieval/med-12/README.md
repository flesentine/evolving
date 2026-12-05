# MED-12 · Late Medieval fortified manor

A tiled timber hall sits behind a stone enclosure with two gate towers and an open court. The island can place one manor from year 4700 through 4999. It fits a dry precinct beside a submitted street and only builds when the route through the gate reaches the court. The Blender source is editable in the [Medieval library](../../../Assets/Medieval/medieval.blend).

## Matched views

Seed 1, Ravodale, year 4900. The left panels show MED-11. The right panels show MED-12 at the same camera, weather, and animation time.

| View | Before and after | Installed Timeline |
|---|---|---|
| Gate towers and street approach | [Comparison](approach.jpg) | [Window capture](installed/approach.jpg) |
| Enclosure and court from overhead | [Comparison](overhead.jpg) | [Window capture](installed/overhead.jpg) |

Open **Evolving Timeline** in `~/Applications` and select **Medieval**. To jump to the Ravodale approach from the repository root:

```sh
EVOLVING_DEV=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/medieval/med-12/views/approach.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Reproduce the checks

```sh
./Scripts/verify.sh
build/bin/civheadless medievalmanor build/med-12-views 1
```

## Validation

- Seed 1 placed one manor at Ravodale. Seed 8 placed one at Norimton. Both passed the building-buffer check, exact direct-open and scrub replay, dry plot and structure clearance, and a route through the authored gate into the court.
- Blocked and disconnected sites produced no manor. Both seeds withheld the landmark before year 4700 and removed it at the Renaissance boundary.
- All 19 Medieval meshes re-exported byte for byte. The worker and late Medieval traffic regressions passed.
- Seed 1 determinism output matched MED-11 at years 4250, 4900, and 5010, including the submitted terrain and river mesh hashes. The late scene adds the manor and its paving.
- Build, verify, and install passed. Player rendered year 4900. Timeline navigation passed and both saved views were captured in the installed app. The installed saver presented 46 frames in its 1.5-second smoke test.
