# IND-05 · Mills and foundries

The Industrial town layout can place a low textile mill near the rendered river and a brick iron foundry near an ore-bearing area. The foundry has a tall chimney and a wide loading door. The mill has a long row of sash windows and a low slate roof. Both are authored in the [Industrial Blender collection](../../../Assets/Industrial/industrial.blend) and exported with the scoped Industrial exporter. [Contact sheet](contact-sheet.jpg)

Each building needs a supported foundation and a dry yard that joins a submitted town street. Candidate sites clear existing buildings, wet areas, banks, crossings, and the rail corridor. Buildings are placed only where these conditions hold. The Renaissance mill and its yard keep their earlier geometry.

## Native validation

- The mill and foundry passed together at year 6800 in seeds 3 and 8. The checker verified their submitted geometry, grounded foundations, resource context, and continuous connections from yard to street. Each blocked-site fixture rejected the building. Seed 1 showed the mill and suppressed the foundry.
- The reviewed seed-3 mill is 10.41 m from the submitted river. The foundry's nearby ore score is 0.142 on the resource map's 0–1 scale.
- In seed 1, the inherited mill and its Industrial transition passed, and the 42 m freight route kept its exact endpoints and geometry checks. Seed 3's determinism output and submitted river and terrain hashes matched the IND-06 baseline.

## Matched views

IND-06 is on the left and IND-05 is on the right. Each pair uses the same seed, year, camera, weather, and animation time.

| Building | Street | Overhead |
|---|---|---|
| Textile mill | [Comparison](textile-mill-street.jpg) | [Comparison](textile-mill-overhead.jpg) |
| Iron foundry | [Comparison](iron-foundry-street.jpg) | [Comparison](iron-foundry-overhead.jpg) |

Run the native geometry check from the repository root after building.

```sh
EVOLVING_IND05_CHECK=1 build/bin/civheadless riverreview \
  review/industrial/ind-05/views/textile-mill-street.json build/industrial-works-review
```

To open the same mill view in the installed Timeline, run this from the repository root.

```sh
EVOLVING_DEV=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/industrial/ind-05/views/textile-mill-street.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```
