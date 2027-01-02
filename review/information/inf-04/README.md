# INF-04 · Shops with flats above

Seed 7 at year 8610, clear weather and four seconds of animation. The pairs use identical saved cameras, with INF-03 at `e5ccc23` on the left and INF-04 on the right. These are ordinary plots. The earlier opt-in Harimfell café remains separate.

| Form | Hour | Street | Overhead | Installed Timeline |
|---|---:|---|---|---|
| Café with outdoor seating | 10 | [Street](espresso.jpg) | [Roof](espresso-overhead.jpg) | [Timeline](installed-espresso.jpg) |
| Grocer with produce stands and roof garden | 16 | [Street](produce.jpg) | [Roof](produce-overhead.jpg) | [Timeline](installed-produce.jpg) |
| Bookshop with outdoor shelves | 10 | [Street](books.jpg) | [Roof](books-overhead.jpg) | [Timeline](installed-books.jpg) |

## Replay

Run from the repository root. Swap in any saved camera from [views](views).

```sh
view="$PWD/review/information/inf-04/views/espresso.json"
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$view" "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
EVOLVING_DEV=1 EVOLVING_INF04_CHECK=1 EVOLVING_INF03_CHECK=1 build/bin/civheadless riverreview "$view" build/inf-04 --no-ids
```

## Placement and assets

The fitter reserves accepted homes first, then tries commercial plots. An unfilled main-street plot can take a shop if the town still lacks one. Failed fits retain their original building. Each model includes separate street doors for the flats and shop. The front paths meet the slab at its finished height and follow the terrain toward the street. Compact sites can use a 94% horizontal footprint with full-height doors and awnings.

[Contact sheet](contact-sheet.jpg) · [Editable Blender collection](../../../Assets/Information/information.blend) · [Initial authoring script](../../../Scripts/author_information_shops.py) · [Export instructions](../inf-02/README.md)

Two fresh Blender exports matched byte for byte. The default export added three meshes and preserved the hashes of all 427 existing runtime meshes.

## Development checks at year 8610

The submitted meshes were checked for roof coverage, foundation support, separation from other buildings, wet ground and blocked walking lanes. Each entrance was matched to the submitted paving and street. The height check allows 2 mm difference at three points just inside the path where it meets the shop pavement.

| Seed | Cafés | Grocers | Bookshops | Shop and flat entrances | INF-03 home entrances |
|---:|---:|---:|---:|---:|---:|
| 1 | 4 | 4 | 3 | 22 | 44 |
| 2 | 2 | 3 | 3 | 16 | 96 |
| 3 | 2 | 2 | 1 | 10 | 35 |
| 4 | 2 | 2 | 2 | 12 | 50 |
| 5 | 2 | 1 | 1 | 8 | 56 |
| 6 | 3 | 2 | 2 | 14 | 77 |
| 7 | 3 | 3 | 3 | 18 | 79 |
| 8 | 2 | 1 | 1 | 8 | 59 |
| 9 | 4 | 3 | 4 | 22 | 93 |
| 10 | 3 | 4 | 3 | 20 | 62 |
| 11 | 3 | 3 | 2 | 16 | 70 |

## Release and installed checks

- The release verifier built the project and passed compatibility, lifecycle, bundle and era checks. The saver presented 48 frames in the 1.5-second smoke check. This does not measure sustained performance.
- The six release views matched the saved camera records from INF-03. Each submitted three of each shop type in seed 7, for 18 connected entrances. The seed 7 year 8610 determinism check passed. The Modern storefront checks, Harimfell café reference and inherited tower transition also passed.
- The installed apps and saver matched the build. Each rendering bundle contained all three exported meshes. Timeline navigation passed, Player started on Metal and all three installed views were inspected.
- The checks cover each frontage and the paths to the local street. Some surrounding streets still end abruptly. The shop displays are static. Street planning and animated routines remain separate tickets.
