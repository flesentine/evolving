# INF-21 · Harimfell observatory

The split silver dome and copper-trimmed telescope mark a high point near town. This is a visual landmark with no effect on population, chronology or the simulation economy. The observatory and the Modern water tower share a deterministic high-ground search. The observatory also excludes runways and aprons. Local model dimensions are metres.

## Visit the installed Timeline

The INF-22 survey moved the observatory to a different hill. The original images and saved cameras below document INF-21. To visit the current site from the repository root, use the command below or open the [Near Future view](../inf-22/views/site-inherited.json).

```sh
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/information/inf-22/views/site-detail.json" \
"$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

| Seed 7 at 14:00 | Comparison | Installed Timeline |
|---|---|---|
| Water tower at Harimfell | [8590 to 8610](tower.jpg) | [8610](installed-tower-after.jpg) |
| Observatory before and after INF-21 | [Detail](detail.jpg) · [Overhead](overhead.jpg) | [9999](installed-detail.jpg) |
| Same site through the era change | [9990 to 10010](transition.jpg) · [9999 to 10010](boundary.jpg) | [10010](installed-inherited.jpg) |
| Near Future before and after INF-21 | [Inherited](inherited.jpg) | |

## Reproduce

```sh
set -eu
out=$(mktemp -d)
build/bin/civheadless moderntransition "$out/tower" 7
for seed in 1 2 3 4 5 6 7 8 9 10 11; do
  build/bin/civheadless informationtransition "$out/$seed" "$seed"
done
EVOLVING_DEV=1 build/bin/civheadless riverreview "$out/7/detail.json" "$out/close" --no-ids
```

Direct entry reconstructs the final Information Age scene once per seed and caches its pad. A surviving town, dry site and clearance from buildings, roads and rail are required. If ineligible, the observatory is omitted. New crop parcels fit around a retained pad. Seed 11, Marormere, previously lost the landmark to a field at 10010.

The checks compare submitted models, materials and colours with the boundary structure, inspect ground contact at 48 points, and reject a deliberately blocked site. They cover the sampled years and do not guarantee continuity across every intermediate year. The INF-20 baseline is a1c47f5.

## Release checks on Apple M3 Pro

- Seeds 1–11 passed direct entry, scrub, clearance and blocked-site checks for 238 parts at years 9990, 9999 and 10010. Harimfell's 97-part water tower passed at 8590, 8599 and 8610. The INF-01 café check passed.
- Seed 7 at 9999 matched INF-20 on repeated geometry (faa63d5dcf555203), river mesh (c2f7e47d976b0fdb) and submitted terrain (afae9fd6a5fe4625). These hashes do not cover all landmark instances, which the transition test reads separately.
- Build, verification and installation passed. Installed bundles matched the build. Timeline navigation and Player startup passed. Six comparisons and three installed Timeline views were inspected. The saver presented 47 frames in 1.5 seconds. The cost of first entry into the Near Future still needs the INF-22 performance comparison.
