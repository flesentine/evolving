# CLA-10 · Civilian clothing and work

Classical shopkeepers weigh goods and set out pottery at the market stalls. Where the landing approach has enough clear, dry pavement, a cloaked carrier walks it with a two-handled jar. The workers use the existing articulated character parts and instance batches. Shop approaches stay clear, and the work phases are seeded by settlement and task.

The [editable Classical Blender library](../../../Assets/Classical/classical.blend) contains the new Civilian Clothing collection. The straight tunic, restrained flax and madder tones, short cloak, fastening, and leather footwear are interpretations for the island. Fragments of tunics and cloaks and surviving footwear at Vindolanda informed the wardrobe. [Vindolanda Trust collection](https://www.vindolanda.com/outstanding-quality)

Two fresh Classical exports matched byte for byte, and all twelve earlier Classical meshes matched their runtime copies.

## Matched views

CLA-09 is on the left and CLA-10 is on the right. Both sides use the same camera, lighting, and animation time. The clips play each loop at normal speed.

| Routine | Comparison | Loop | Installed Timeline |
|---|---|---|---|
| Weighing goods, seed 10 at year 2750 | [Still](weighing.jpg) | [3.8 seconds](weighing.mp4) | [Capture](timeline-weighing.jpg) |
| Setting out pottery, seed 10 at year 2750 | [Still](pottery.jpg) | [4.6 seconds](pottery.mp4) | [Capture](timeline-pottery.jpg) |
| Carrying a jar at Galebridge, seed 1 at year 2750 | [Still](carrying.jpg) | [10 seconds](carrying.mp4) | [Capture](timeline-carrying.jpg) |

## Mac verification

Build, verification, and install passed. The installed Player and saver launched, Timeline navigation passed, and all three routines displayed with live animation. The saver presented 46 frames in a 1.5-second launch test.

The headless fixtures checked 41 samples per loop for eleven workers across the two worlds. Worker and jar transforms submitted to Metal matched exactly on direct-open and scrub. The shop stills also matched pixel for pixel. The landing still differed by up to two RGB levels at six pixels on the distant hillside. The worker and jar pixels matched. Both CLA-09 market fixtures still passed, and the seed-10 terrain and river mesh hashes matched CLA-09 with zero static placement violations.

## Replay

```sh
build/bin/civheadless classicalpeoplecheck build/cla-10-shop 10 2750 shop
build/bin/civheadless classicalpeoplecheck build/cla-10-landing 1 2750 landing
```

Open the weighing view at normal animation speed in the installed Timeline from the repository root. Use `pottery.json` or `carrying.json` for the other routines. Omit `EVOLVING_PLAY_REVIEW` to open the exact saved pose.

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/classical/cla-10/views/weighing.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```
