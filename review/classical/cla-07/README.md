# CLA-07 · Working waterfront

An eligible Classical town can get a timber landing, a paved cargo apron, and a small terracotta-roofed storehouse. Timber piles reach the submitted seabed. The storehouse sits on a stone plinth, and the apron connects the landing and doorway to the town paving. The placement allows one waterfront per island.

The shore survey checks navigable depth, a lee provided by a headland, a low landing shelf, and clearance from river mouths. Earlier Classical decorative piers were replaced by this placement. The sheltered anchorage at Richborough informs the choice of site. [English Heritage · History of Richborough](https://www.english-heritage.org.uk/visit/places/richborough-roman-fort-and-amphitheatre/history-and-stories/history/)

## Matched views

CLA-06 is on the left and CLA-07 is on the right. Both sides use the same seed, year, camera, lighting, and animation time.

| View | What to inspect |
|---|---|
| [Galebridge landing](landing.jpg) | Timber deck, cargo apron, and storehouse doorway. |
| [Overhead connection](overhead.jpg) | The paved route up from the landing to town. |
| [Rejected shore](rejected.jpg) | An exposed site on the same island. |

## Replay

Run the working-port and rejected-shore fixture from the repository root.

```sh
build/bin/civheadless classicalwaterfrontcheck build/cla-07-fixture 1 2750
```

Open the saved landing view in the installed Timeline.

```sh
EVOLVING_DEV=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/classical/cla-07/views/landing.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Validation

- Galebridge at seed 1, year 2750 passed. The fixture checked the submitted deck at the water edge, six piles against the seabed, the storehouse foundation, and 99 probes along the approach through the ocean mesh. The apron, landing, storehouse entrance, and town paving formed a continuous dry route.
- Direct-open and scrub produced identical landing and paving geometry and matching storehouse and pile transforms. The shore survey rejected exposed, steep, shallow, and river-mouth candidates. The gallery shows the exposed case.
- The Classical home, forum, gate, Norimton connection, and aqueduct fixtures passed. Bronze continuity passed for seeds 1, 8, and 10. For seed 1 and year 2750, the river mesh hash `ceb71e9dfdc46f78` and submitted terrain hash `0c40bf9ca6cade7f` matched CLA-06. Static river placement violations were zero.
- Build, verify, and install passed. The installed saver presented 48 frames in its 1.5-second smoke test. Player rendered year 2010, and Timeline navigation and both saved coast views passed. [Galebridge in the installed Timeline](timeline-landing.jpg)
