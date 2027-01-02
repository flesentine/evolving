# INF-02 · Harimfell café export

Open [information.blend](../../../Assets/Information/information.blend) in Blender. The **Evolving Information Age Exports** collection contains one café building with its atlas packed. Use Edit Mode and the ten vertex groups to select the shopfront, stair and apartments, each floor’s glazing, balcony and timber screen, roof services or solar array.

[Blender contact sheet](contact-sheet.jpg) · [Ordinary zoom](matched-ordinary.jpg) · [Street view](matched-street.jpg) · [Overhead](matched-overhead.jpg)

## Editing and exporting

The [initial authoring recipe](../../../Scripts/author_information_reference.py) refuses to replace an existing source. Save edits to the Blender file, then use the [Information Age exporter](../../../Scripts/build_information_reference.py) from the repository root. Blender is only needed for asset authoring.

```sh
scratch=$(mktemp -d)
blender=/Applications/Blender.app/Contents/MacOS/Blender
for run in a b; do
  "$blender" -b --factory-startup --python-exit-code 1 \
    -P Scripts/build_information_reference.py -- --output "$scratch/$run" || exit 1
done
diff -qr "$scratch/a" "$scratch/b"
```

To publish the edited meshes into the local asset directory and preview the sheet, run

```sh
"$blender" -b --factory-startup --python-exit-code 1 \
  -P Scripts/build_information_reference.py -- --sheet "$scratch/contact-sheet.png"
```

Use lowercase names such as `information-reference-cafe`. Keep numbered variants in the shared generator. The exporter sorts meshes by name and uses the shared staged writer. It exports local coordinates, ignoring object translation. Apply rotation and scale, remove parenting and constraints, and keep an active UV map.

The café is in metres, with its base at Blender Z = 0 and the street facing negative Y. The exported footprint must stay inside the 8.4 m square slab centred at the origin. The renderer fits the slab to terrain and adds the awning, menu, sign, handles, planters, tables, chairs and customers. Keep those attachment points aligned when editing the shell.

## Installed preview

Rebuild and reinstall after replacing a runtime mesh. Open the same [INF-01 street camera](../inf-01/views/street.json) from the repository root.

```sh
EVOLVING_DEV=1 EVOLVING_INF01=1 \
  EVOLVING_REVIEW_VIEW="$PWD/review/information/inf-01/views/street.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

The reference remains opt-in at seed 7, year 8610. The pairs show INF-01 at `b87ac87` on the left and the exported shell on the right. The atlas changes the appearance of the timber, glazing, brickwork and roof. The new model adds rear windows, rooftop vents and solar panel dividers.

## Export evidence

- Two clean Blender 5.2 runs and the runtime file matched byte for byte. The 1,704-triangle mesh has SHA-256 `de48aaf452aa5d9f739fdebc18a8fa081fe531a9ef133a980893f43f2e5d9ec6`.
- The default export added one mesh. All 422 existing mesh paths and hashes stayed unchanged.
- Reopening the file confirmed the packed atlas and one group per vertex. The exporter rejected five invalid names, including a Modern asset and a numbered variant, plus unapplied scale, rotation, a constraint and missing UVs.

## Native checks

Inspected the installed Timeline at [ordinary zoom](installed-ordinary.jpg), [street level](installed-street.jpg) and [overhead](installed-overhead.jpg). The awning, café tables and customers remain visible. The timber is darker than INF-01. The surrounding grid still has gaps.

- The release build, verification and installation passed. The saver presented 60 frames in the 1.5 s smoke check. Player started on Metal and Timeline passed its navigation check. All installed bundles matched the build and all three rendering bundles contained the exact exported mesh.
- All five INF-01 view records matched. In each replay the renderer submitted one café mesh and 128 other reference parts. The slab, access, building clearance and inherited tower checks passed.
- At seed 7 and year 8610, `build/bin/civheadless determinism 8610 7` repeated geometry hash `1a5f65b4d1ca6c08`, river hash `c2f7e47d976b0fdb` and terrain hash `afae9fd6a5fe4625`.
- Four consecutive street replays matched byte for byte. The initial release capture differed from those repeats at 1,729 of 1,296,000 pixels by at most two levels per RGB channel. The preview-disabled render matched the merged Modern baseline exactly and differed from the INF-01 disabled render at 32 pixels. The small colour variation remains unexplained. The exported meshes are byte-identical.
