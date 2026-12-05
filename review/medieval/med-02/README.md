# MED-02 · Medieval Blender export

The [editable Blender library](../../../Assets/Medieval/medieval.blend) contains Corewatch’s reference shop-house and a packed copy of the building atlas for previewing the material. The [Blender contact sheet](contact-sheet.jpg) shows the shutter, timber bracing, tiled roof, and recessed doorway. The shop uses the same ground origin, frontage, and foundation depth as the MED-01 prototype. The renderer uses the exported mesh in the same opt-in Corewatch scene.

## Export

Author meshes in metres with Blender Z-up, the local origin on the ground plane and the frontage toward negative Blender Y. Keep an active UV map and apply rotation and scale. Add export meshes to `Evolving Medieval Exports`. Names use `medieval-` followed by a letter, so the existing numbered Medieval variants keep their own export path.

From the repository root:

```sh
/Applications/Blender.app/Contents/MacOS/Blender -b --python-exit-code 1 \
  --python Scripts/build_medieval_reference.py -- \
  --output build/medieval-export --sheet build/medieval-contact.png
```

Omit `--output` to write the collection to the runtime variants directory. Use `--source` to export an alternate library. The separate authoring script can regenerate the starting shop-house. Save subsequent edits in Blender and run the exporter when the asset is ready.

## Validation

Two independent Blender 5.2 processes exported byte-identical files. The runtime export matched both. SHA-256 manifests for all 353 existing building meshes matched before and after the runtime export, including the numbered Medieval variants and every other era. Normal app builds bundle the resulting `.civmesh` file and run without Blender.

The reference shop exports 306 triangles. Its runtime checksum is `ea4f2f06e0ba4d0dab4d6458b81a8782c936890ac6690a6db59b113c7278e40b`.

The matched [street](street.jpg), [close](close.jpg), and [overhead](overhead.jpg) views show the MED-01 prototype on the left and the Blender-authored shop on the right. The native check read the submitted shop mesh and confirmed its buried foundation and continuous paved approach. With the reference flag off, the matched ordinary Corewatch render was byte-identical.

Build, verify, install, Player launch, and Timeline navigation passed. The installed saver drew 47 frames in its 1.5-second smoke test. The updated shop is visible in the installed Timeline [street](timeline-street.jpg), [close](timeline-close.jpg), and [overhead](timeline-overhead.jpg) captures. Use the [MED-01 saved-view launch command](../med-01/README.md#replay-on-the-mac) on the updated build.
