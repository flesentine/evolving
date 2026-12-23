# MOD-17 · Modern pedestrians

Seed 9, year 7800. [School](school.jpg) · [Clinic](clinic.jpg) · [Transformer](transformer.jpg). Each pair shows MOD-16 at left and MOD-17 at right. The route changes mean pedestrians may move to different paths.

[Adult](adult.jpg) · [Child](child.jpg) · [Backpack](backpack.jpg) · [Freight](freight.jpg)

From the project root, open the installed Timeline with any of the saved cameras.

```sh
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/modern/mod-17/views/adult.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

Adults measure 1.63–1.81 m and children 1.28 m. Pedestrians use park paths, entrance links and civic approaches. Freight workers retain their existing routes. The visible count depends on available paths and does not change simulated population.

The headless MOD-17 check verifies uploaded instances against replay, crown height, supporting shoe contact and water exclusion at the captured pose. Seeds 1–11 passed at 7800. Seed 9 passed at 7400 and 8599 and showed no Modern walkers at 7399 or 8600.

```sh
EVOLVING_DEV=1 EVOLVING_MOD17_CHECK=1 build/bin/civheadless riverreview \
  review/modern/mod-17/views/school.json build/mod-17 --no-ids
```
