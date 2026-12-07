# REN-02 · Renaissance Blender export

The editable [Renaissance library](../../../Assets/Renaissance/renaissance.blend) has an `Evolving Renaissance Exports` collection. Its meshes use the shared `.civmesh` writer. Export objects need an active UV map and applied rotation and scale.

```sh
/Applications/Blender.app/Contents/MacOS/Blender -b --python-exit-code 1 \
  --python Scripts/build_renaissance_reference.py -- \
  --output build/renaissance-export --sheet build/renaissance-contact-sheet.png
```

Two fresh exports matched the shipped and installed 404-triangle shop byte for byte. The runtime asset directory stayed unchanged. The installed Timeline rendered the saved Pelorgate scene at year 5010. [Contact sheet](contact-sheet.png) · [Matched Timeline views](../ren-01/README.md)
