# MOD-19 · Modern harvest

[Field](field.jpg) · [Tractor](tractor.jpg) · [Overhead](overhead.jpg)

Seed 9, year 7800, 14:00. MOD-18 is on the left and MOD-19 on the right. The field is a visual addition with no effect on food production or population. One eligible dry plot has twelve strips of stubble, five rolled bales and a tractor following a 32-second circuit. The bales stay in place.

From the project root, replay the whole lap in Timeline. Omit the playback flag for the saved pose or substitute tractor.json for the close camera.

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 EVOLVING_REVIEW_VIEW="$PWD/review/modern/mod-19/views/field.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"

EVOLVING_DEV=1 EVOLVING_MOD19_CHECK=1 build/bin/civheadless riverreview \
  review/modern/mod-19/views/field.json build/mod-19 --no-ids
```

Seeds 1–11 passed at 7800. Checks cover instance replay, road and water exclusion, five bale contacts and four tyres at 257 positions against submitted field triangles within 5 mm. Seed 9 passed at 7400 and 8599 and omitted the farm at 7399 and 8600.

[Installed field](installed-field.jpg) · [Installed tractor](installed-tractor.jpg)

Release images used. Development and release field and overhead PNGs matched exactly. Close-up RGB differences peaked at 4/255.
