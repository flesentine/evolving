# MOD-05 · Apartments and offices

Each pair uses a single camera at seed 7, year 7410, 14:00 in dry weather with animation time 4. MOD-04 is on the left. MOD-05 is on the right.

| Family | Street | Overhead | Installed Timeline |
|---|---|---|---|
| Three-storey brick walk-up | [Front](walkup.jpg) | [Roof](walkup-overhead.jpg) | [Window](installed-walkup.jpg) |
| Five-storey flats with balconies | [Front](balcony-flats.jpg) | [Roof](balcony-flats-overhead.jpg) | [Window](installed-balcony-flats.jpg) |
| Seven-storey office | [Front](office.jpg) | [Roof](office-overhead.jpg) | [Window](installed-office.jpg) |

## Placement

Homes, shops and the inherited mill retain priority. The remaining ground-level sites use the following visual rules, without changing the population simulation.

- Walk-ups require residential plots in settlements with at least 500 people.
- Balcony flats require at least 2,000 people and a residential plot within the first four grid rings.
- Offices require at least 5,000 people, a plot within those four rings and a rendered road or street within six metres ahead of the lobby. On residential plots, flats are the fallback when the office cannot fit.
- Only main and secondary frontages qualify. Allow up to three new blocks per town, including at most one office. Keep the original building on a failed fit.

The street check measures proximity. Continuous pedestrian connections across raised roads remain part of MOD-06.

## Reproduce

Choose a camera from [views](views) and run from the repository root with the updated build installed. Leave the MOD-01 override off.

```sh
view="$PWD/review/modern/mod-05/views/balcony-flats.json"
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$view" "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
EVOLVING_DEV=1 EVOLVING_MOD03_CHECK=1 EVOLVING_MOD04_CHECK=1 EVOLVING_MOD05_CHECK=1 build/bin/civheadless riverreview "$view" build/mod-05 --no-ids
build/bin/civheadless industrialtransition build/mod-05-transition 7
```

[Blender collection](../../../Assets/Modern/modern.blend) · [Contact sheet](contact.jpg) · [Authoring script](../../../Scripts/author_modern_blocks.py)

The authoring script replaces the three named objects. To preserve manual edits, export the edited collection directly with Scripts/build_modern_reference.py.

## Results

All six camera records matched between builds. The submitted meshes passed the pitched or flat roof, entrance paving, clearance and foundation checks for 16 walk-ups, five balcony blocks and one office. All 20 homes and 15 shop pairs passed their checks too. The walk-up view shows a remaining break in the pavement connection to the raised road, tracked under MOD-06.

Seed 7 at year 7410 reproduced the MOD-04 river hash c2f7e47d976b0fdb and terrain hash afae9fd6a5fe4625. The Industrial transition replay, build, verification and installation passed. The installed saver presented 31 frames in the 1.5-second launch check. Player launched, Timeline navigation passed and the three installed views above were inspected. Sustained performance still needs the MOD-22 benchmark.
