# CLA-02 · Editable Classical assets

Open the [Classical library](../../../Assets/Classical/classical.blend) and edit the meshes in **Evolving Classical Exports**. The library starts with the Beladale shop and worker from CLA-01. The [contact sheet](contact-sheet.png) shows both with the building atlas. The preview atlas is packed into the Blender file.

Build meshes in metres with Blender Z-up. Keep the mesh origin at its placement point and leave the UV map active. Apply rotation and scale, and remove parenting, before export. Object translation can arrange the library because the shared exporter writes mesh coordinates relative to each origin. Use a lowercase `classical-` object name. Keep cameras and other helpers in a separate collection.

## Export and preview

From the repository root, export to a preview directory and optionally render the sheet.

```sh
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
  --python-exit-code 1 --python Scripts/build_classical_reference.py -- \
  --output /tmp/evolving-classical-preview \
  --sheet /tmp/evolving-classical-preview/contact-sheet.png
```

Omit `--output` to refresh the runtime meshes in `Assets/Buildings/variants/`. Use `--source` to try an alternate library. The exporter validates the collection and stages the meshes before replacing files. It shares the existing `.civmesh` writer and keeps Blender out of the app build.

Two fresh Blender processes produced identical files and both matched CLA-01's runtime meshes. The default export left the entire runtime variants directory byte-identical, including Bronze, Medieval, and Renaissance. A test edit to the worker changed only its runtime mesh. An alternate library with a Bronze-named object failed before replacing any output.

## Review in Timeline

Run from the repository root. Use `street.json` in the same directory for ordinary zoom.

```sh
EVOLVING_DEV=1 EVOLVING_CLA01=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/classical/cla-01/views/close.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Native verification

The standard build, verification, and install passed. The street and close Metal renders matched CLA-01 pixel for pixel, and both views staged successfully in the installed Timeline. Player rendered year 2010 and Timeline navigation passed. The [installed comparison](timeline-before-after.jpg) shows CLA-01 on the left and the re-exported CLA-02 build on the right.

The branch now changes 27 files from the merged Bronze baseline. Nine are runtime files, two are Blender authoring files, and 16 are review evidence. The scoped exporter lives under `Scripts/`, which places the full branch outside the current hands-free merge rules.
