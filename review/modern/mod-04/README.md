# MOD-04 · High street

Seed 7 at year 7410, 14:00, dry weather, animation time 4. Each comparison uses one saved camera for MOD-03 on the left and MOD-04 on the right. The paired shops have flats above, two doors and a shared level pavement.

| Frontages | Street | Overhead | Installed Timeline |
|---|---|---|---|
| Bakery and café | [Awnings and display counters](bakery-cafe.jpg) | [Block](bakery-cafe-overhead.jpg) | [Window](installed-bakery-cafe.jpg) |
| Bookseller and newsagent | [Books and papers](books-news.jpg) | [Block](books-news-overhead.jpg) | [Window](installed-books-news.jpg) |
| Chemist and barber | [Cross and striped pole](chemist-barber.jpg) | [Block](chemist-barber-overhead.jpg) | [Window](installed-chemist-barber.jpg) |

## Replay

From the repository root with the updated build installed, choose any file in [views](views). Leave the MOD-01 reference override off.

```sh
view="$PWD/review/modern/mod-04/views/bakery-cafe.json"
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$view" "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
EVOLVING_MOD03_CHECK=1 EVOLVING_MOD04_CHECK=1 build/bin/civheadless riverreview "$view" build/mod-04 --no-ids
```

## Placement and checks

Commercial sites and up to one additional mixed-use site per town can take a pair. Secondary streets only take mixed-use infill where the new residential model did not fit. Existing residential or original buildings remain the fallback. A stable plot order, seeded preference and counts of accepted pairs distribute the three designs. No changes to settlement centres, population or era boundaries.

The check reads the submitted triangles and instance transforms. It checks roof coverage, foundation support, dry footprints, obstacles, paved door lanes and clear landings. It measures the frontage through the pavement edge. Network-wide paths and raised road grades are still MOD-06 work.

[Blender contact sheet](contact.jpg) · [Editable source](../../../Assets/Modern/modern.blend)

To regenerate just the three shop objects run the first command. It replaces manual changes to those objects. For manual Blender edits run only the exporter.

```sh
blender -b --factory-startup --python-exit-code 1 -P Scripts/author_modern_shops.py
blender -b --factory-startup --python-exit-code 1 -P Scripts/build_modern_reference.py
```

## Results

Five of each pair were submitted, with 30 entrances checked and all 20 MOD-03 residential instances still passing. Six matched camera comparisons, the Industrial transition replay, seed 7 determinism, build, verification, installation, installed saver check, Player launch and Timeline navigation passed. The installed screenshots above show the three pairs. Sustained performance remains a MOD-22 check.
