# IND-09 · Loading work at Wynelton

At seed 8 in year 6800, three workers share the lane from the wharf towards town. One rolls a barrel, one carries a tied sack and one pushes a loaded trolley. The roller and trolley operator back up on their return journeys. The carrier turns at each end. A second carrier works in a factory yard. These are visual routines and leave production and trade unchanged.

The cap, short coat, iron hoops and tied cloth sacks are stylized interpretations. The editable parts live in the Industrial Blender collection. Regenerate them with Scripts/author_industrial_people.py, then export the collection with Scripts/build_industrial_reference.py. The normal app build requires only the runtime meshes.

## Watch in the installed Timeline

Run from the repository root. Substitute barrel.json or sack.json for the other routines. Omit EVOLVING_PLAY_REVIEW=1 to freeze a view at its saved animation time.

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/industrial/ind-09/views/trolley.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Matched views

The baseline uses the IND-08 executable and the same camera, seed, year, hour, weather and animation time. Each motion pair shows two instants in the same cycle.

| Job | Before and after | Motion | Installed Timeline | Live frames |
|---|---|---|---|---|
| Barrel rolling | [Compare](barrel.jpg) | [Pair](barrel-motion.jpg) | [Still](installed-barrel.jpg) | [Playback](live-barrel.jpg) |
| Sack carrying | [Compare](sack.jpg) | [Pair](sack-motion.jpg) | [Still](installed-sack.jpg) | [Playback](live-sack.jpg) |
| Loaded trolley | [Compare](trolley.jpg) | [Pair](trolley-motion.jpg) | [Still](installed-trolley.jpg) | [Playback](live-trolley.jpg) |

## Reproduce the checks

```sh
build/bin/civheadless industrialpeoplecheck build/ind-09 8 6800
```

The checker samples each route at 101 instants, projects the transformed worker and cargo vertices into the reserved rectangle and checks wheel and barrel height against paving. It compares the submitted instance transforms at two saved times per job on direct opening and after scrubbing from year 6799. Placement uses the submitted surfaces and masks. Short, steep or obstructed sites may omit a job.

The two final Blender exports matched byte for byte. Earlier Industrial assets retained their checksums. The wharf, 153 door approaches and freight rail checks passed. Seed 8 at year 6800 retained the IND-08 river mesh hash `4cdf3cfb2a9447a3` and submitted terrain hash `5159965847ff5c8d`.

All four routes passed the 101-sample sweep. The six direct and scrubbed PNG pairs were byte-identical. Build, verification, installation and Timeline navigation passed. The live contact sheets each show 11 samples in reading order from a separate installed Timeline run. The installed saver presented 45 frames during its 1.5-second smoke test. Sustained performance remains part of IND-14.
