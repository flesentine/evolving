# MOD-02 · Modern Blender export

Open [modern.blend](../../../Assets/Modern/modern.blend) in Blender. The **Evolving Modern Exports** collection contains the Coranwick reference street as one mesh. In Edit Mode, select a vertex group to edit the foundation, saloon, house, grocer, doors and steps, awning or streetlamp. The building atlas is packed into the file. Dimensions are in metres.

[Contact sheet](contact-sheet.jpg) · [MOD-01 and MOD-02 comparison](matched-street.jpg) · [Installed Timeline](installed-timeline.jpg)

## Export

Save edits to the collection, then run the [exporter](../../../Scripts/build_modern_reference.py) from the repository root. The [initial authoring recipe](../../../Scripts/author_modern_reference.py) refuses to overwrite existing Blender work.

```sh
scratch=$(mktemp -d)
blender=/Applications/Blender.app/Contents/MacOS/Blender
for run in a b; do
  "$blender" -b --factory-startup --python-exit-code 1 \
    -P Scripts/build_modern_reference.py -- --output "$scratch/$run" || exit 1
done
diff -qr "$scratch/a" "$scratch/b"
```

To update the runtime meshes and render a preview sheet, use the default output directory.

```sh
"$blender" -b --factory-startup --python-exit-code 1 \
  -P Scripts/build_modern_reference.py -- --sheet "$scratch/contact-sheet.png"
```

Use lowercase names like `modern-reference-high-street` with a letter immediately after `modern-`. Keep numbered variants in the shared variant generator. Each asset needs a nonempty mesh with active UVs, applied rotation and scale, and no parenting or constraints. The exporter writes local coordinates through the shared staged writer. Blender remains outside the normal app build.

## Checks

- Blender 5.2 produced one 1,426-triangle mesh in each fresh export. Both copies and the MOD-01 asset had SHA-256 `516ff4a623cb68ec6a7813f8192fea59a948eea18861bd34a255182aa2a2241e`.
- All 407 runtime mesh paths and hashes were identical before and after the default export. The installed saver, Player and Timeline contained byte-identical copies of the exported asset.
- Reopening the source confirmed the packed atlas and exactly one of seven named groups per vertex. Invalid names, a numbered variant, an Industrial asset, unapplied scale and missing UVs were rejected.
- The [saved street camera](../mod-01/views/street.json) at seed 7, year 7410 produced a byte-identical PNG to MOD-01. The submitted placement check passed. Player and Timeline launched on Metal, navigation passed and the installed window was inspected. The existing installation was retained because neither application code nor runtime assets changed.
