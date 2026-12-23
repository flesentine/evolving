# MOD-13 · Modern island airstrip

Follow the red-tipped high-wing aircraft as it accelerates from the terminal, climbs over the town, banks around the island and returns to the same runway. The visual loop lasts about 71 seconds. It includes four seconds stopped at the centre of the strip. This is a compact, stylized shuttle circuit. There is no passenger simulation or ground traffic control.

## Watch in Timeline

Run from the repository root. The live view begins on final approach so you can see touchdown and departure without waiting a full circuit. For a still, omit EVOLVING_PLAY_REVIEW and choose a [saved camera](views).

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/modern/mod-13/views/live.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Gallery

Seed 5, year 7800. Each pair shows the local MOD-12 build on the left and MOD-13 on the right with the same clock, weather and camera.

[Terminal](terminal.jpg) · [Overhead](overhead.jpg) · [Climb](takeoff.jpg) · [Banked turn](circuit.jpg) · [Final approach](landing.jpg)

## Geometry checks

```sh
EVOLVING_DEV=1 EVOLVING_MOD13_CHECK=1 build/bin/civheadless riverreview \
  review/modern/mod-13/views/terminal.json build/mod-13 --no-ids
```

The check reads the runway, terminal, aircraft and shoulder buffers, checks livestock clearance, compares the rendered frame with replay, then samples all three wheels and flight continuity at 1,201 points. A blocked strip must fail the fit. On a saved view with no suitable site, use EVOLVING_MOD13_CHECK=empty to check for residual runway geometry or aircraft.

The search tests radial, crosswise and contour-following alignments near existing settlements. It reserves the 106 m strip and apron separately, rejects wet or obstructed ground, and connects the raised edges to the submitted terrain. The height and length of the circuit are scaled to the island. Existing roads and the river network are unchanged.

## Local verification

- At year 7800, seeds 2, 4, 5, 10 and 11 accepted a strip. Seeds 1, 3, 6, 7, 8 and 9 correctly submitted no airport or aircraft. Each active check found 84 instances, 1,056 shoulder faces and about 38 m of climb.
- Railway checks passed on all 15 runs including the five seed 5 views. Port checks passed on seeds 8 and 10.
- Inspected all five matched Metal renders above. Terminal, overhead and approach matched the development PNGs exactly. The first release climb and turn differed at 6,611 and 8,307 of 1,296,000 pixels respectively, with maximum channel differences of 10 and 14 out of 255. Two subsequent runs of each view matched the development images byte for byte. The cause of the initial differences is unresolved. The submitted aircraft replay checks passed throughout.
- Build, saver verification, installation, installed Player Metal startup and Timeline navigation passed.

## Installed Timeline

[Terminal](installed-terminal.jpg) · [Climb](installed-takeoff.jpg) · [Banked turn](installed-circuit.jpg) · [Final approach](installed-landing.jpg)

These four stills were captured from the installed app with playback disabled. The first live check exposed a timing issue. Enabling playback discarded the saved animation time and included scene loading in the elapsed time. Live reviews now start the clock at the saved time on the first drawable. Ordinary saver playback and fixed stills keep their previous clocks.

[Installed flight sequence](installed-flight.jpg) · Seed 5, year 7800. Read left to right, top to bottom. After rebuilding, verifying and reinstalling, I captured 70 Timeline window images and inspected the sequence. The plane enters from the right, touches down, slows to a stop opposite the terminal, then accelerates and departs to the left. The sheet shows every second capture through departure. Capture intervals vary and are unsuitable for frame-rate measurement.
