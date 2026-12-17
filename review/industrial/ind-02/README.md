# IND-02 · Industrial Blender export

Edit [industrial.blend](../../../Assets/Industrial/industrial.blend) in Blender. The exporter reads meshes in **Evolving Industrial Exports** and writes them through the shared `.civmesh` writer. Use lowercase names beginning with `industrial-`, an active UV map, and applied rotation and scale. The numbered Industrial variants still come from the shared variant generator.

From the repository root, run this to check an export and generate a contact sheet in a scratch directory.

```sh
scratch=$(mktemp -d)
/Applications/Blender.app/Contents/MacOS/Blender -b --python-exit-code 1 \
  -P Scripts/build_industrial_reference.py -- \
  --output "$scratch/meshes" --sheet "$scratch/contact-sheet.png"
```

Omit `--output` to write to `Assets/Buildings/variants`. Blender is only used during asset authoring and export.

## Validation

- Two fresh Blender exports each produced a single byte-identical mesh. Its SHA-256 was `73357a772e4bdb632d324b81f630b9207b7931d6c52198d4f2058f6d0455a49f`.
- Hashes for all 383 building meshes matched before and after the default export. The workshop export also matched the mesh bundled in the installed Timeline.
- The matched view uses the IND-01 save for Zorenfell, seed 1, year 6210. The native renders show the same scene with small pixel differences between runs.
- The installed Timeline opened the save and rendered on Metal. The navigation check passed.

[Blender contact sheet](contact-sheet.jpg) · [Matched street render](matched-street.jpg) · [Installed Timeline capture](installed-timeline.jpg)
