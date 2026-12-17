# IND-07 · Industrial steam freight

At seed 1 in year 6210 a short steam shunter takes a coal wagon and a wagon of crated goods to the goods depot. The train reverses as a unit. The cargo is visual and does not change the economy. The 42 m route takes eight seconds each way with two seconds stationary at each end. Longer lines extend the running time. Later eras keep their existing train.

## Explore in Timeline

From the repository root, start a live run with the whole track in view.

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/industrial/ind-07/views/overhead.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

Omit `EVOLVING_PLAY_REVIEW=1` for a fixed frame. Choose a saved camera in [views](views) for a different angle.

## Matched native views

Each pair uses the same seed, year, weather, animation time and camera. The earlier train is on the left.

[Loading yard](departure.jpg) · [Loaded run](freight.jpg) · [Depot stop](stop.jpg) · [Wheelsets](wheels.jpg) · [Whole route](overhead.jpg)

## Reproduce the checks

```sh
EVOLVING_IND07_CHECK=1 build/bin/civheadless riverreview \
  review/industrial/ind-07/views/freight.json build/ind-07
```

The check reads the submitted instance buffers and validates the track with the IND-06 mesh check. It samples 241 poses over a round trip on both the reference line and a separate 36 m radius test curve. It checks terminal dwell, clearance inside the reserved track corridor, body separation, drawbar attachment, wheel rotation and tread height. A short track must suppress the train.

The editable models live in the Industrial Blender collection. Run Blender in background mode with `-P Scripts/author_industrial_train.py` to regenerate the five objects, then `-P Scripts/build_industrial_reference.py --` to export the collection. Normal builds use the checked-in mesh format.

## Installed evidence

[Loaded freight](installed-freight.jpg) · [Depot stop](installed-stop.jpg) · [Live round trip, top to bottom](installed-run.jpg)

The live strip samples the installed Timeline window at roughly two-second intervals with playback enabled. The two fixed views use the same cameras as the native comparisons. The reference freight PNG matched across independent renders and the standard build. Both Blender exports matched and the six prior Industrial meshes retained their original checksums.

Build, verify, installation, Timeline navigation, IND-06 and IND-07 passed. The installed saver presented 40 frames in the 1.5-second smoke test. Sustained performance remains part of IND-14.
