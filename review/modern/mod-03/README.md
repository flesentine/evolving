# MOD-03 · Modern homes

Seed 7, year 7410, 14:00, dry weather, animation time 4. Each pair uses the same saved camera, with MOD-02 on the left and MOD-03 on the right. These are ordinary residential plots. Leave the MOD-01 reference override off.

| Home | Front garden | Overhead | Submitted buildings |
|---|---|---|---|
| Three-door brick terrace | [Street](terrace.jpg) | [Roof](terrace-overhead.jpg) | 4 |
| Semi-detached pair with bays | [Street](semi.jpg) | [Roof](semi-overhead.jpg) | 7 |
| Single-storey bungalow | [Street](bungalow.jpg) | [Roof](bungalow-overhead.jpg) | 4 |
| Detached house with projecting bay | [Street](detached.jpg) | [Roof](detached-overhead.jpg) | 5 |

## Replay

From the repository root on a Mac with the current build installed, choose a file in [views](views).

```sh
view="$PWD/review/modern/mod-03/views/terrace.json"
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$view" "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
EVOLVING_DEV=1 EVOLVING_MOD03_CHECK=1 build/bin/civheadless riverreview "$view" build/mod-03 --no-ids
build/bin/civheadless industrialtransition build/mod-03-transition 7
```

## Fit and scope

The seed, settlement ID and grid coordinates choose a family without consuming the city generator's random stream. Each eligible ground-level plot tries the original position and then adjacent block interiors. The fit reserves other original plots as well as accepted houses and their gate landings. Failed fits keep their original building. The Industrial landmark and its approach have priority.

The headless check reads the submitted instance and mesh buffers. It tests pitched roof coverage over the main walls, samples terrain against the foundation skirt, and checks the footprint and gate landings against nearby buildings, roads, streets, rail, fields, yards, water and banks. The gate check allows up to 18 cm between the foundation datum and sampled ground. The authored garden paths end at the property boundary. Connecting them to the raised street network belongs to MOD-06.

## Authoring

[Collection contact sheet](contact.jpg) · [Editable Blender source](../../../Assets/Modern/modern.blend)

Run the authoring script only to regenerate the four named houses. It replaces edits to those objects. To export manual edits, use just the second command.

```sh
blender -b --factory-startup --python-exit-code 1 -P Scripts/author_modern_houses.py
blender -b --factory-startup --python-exit-code 1 -P Scripts/build_modern_reference.py
```

## Installed checks

[Terrace](installed-terrace.jpg) · [Semi](installed-semi.jpg) · [Bungalow](installed-bungalow.jpg) · [Detached](installed-detached.jpg)

The saver passed checkbundle after installation. Player launched and Timeline passed navigation and displayed the four street views. All eight matched view records compared equal. Seed 7 at 7410 passed determinism (river c2f7e47d976b0fdb, submitted terrain afae9fd6a5fe4625) and the Industrial transition check. This ticket did not benchmark sustained frame rate.
