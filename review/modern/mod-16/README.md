# MOD-16 · Civic services

The Modern planner looks for one school, one clinic and one fire station per island. Each is optional if there is no suitable site. Schools have a clock tower, classroom windows, benches and a hopscotch yard. Clinics have a shaded entrance, planters and a medical sign. Fire stations have a training tower, three appliance bays and a parked ladder truck. These are visual landmarks. The ticket does not add dispatch, patient or education simulation.

## Explore in Timeline

From the project root, open a saved view of seed 9 in year 7800. Replace school.json with clinic.json or fire.json to switch sites. The [saved views](views) also include higher camera angles.

```sh
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/modern/mod-16/views/school.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

## Matched Metal gallery

The left half shows the local MOD-15 build and the right half shows MOD-16. Both use identical camera, time and weather settings.

| Site | Street view | Higher view |
|---|---|---|
| School | [Clock and yard](school.jpg) | [Street access](school-high.jpg) |
| Clinic | [Entrance](clinic.jpg) | [Street access](clinic-high.jpg) |
| Fire station | [Bays and engine](fire.jpg) | [Street access](fire-high.jpg) |

## Placement checks

The planner searches street ends followed by positions along the street sides, in stable order. The access starts at the edge of the submitted street, including the 6 cm end extension. The planner rejects conflicts with existing infrastructure, fields, wet ground and low flight paths. The largest allowed height range across a sampled site is 1.1 m. The approach grade is limited to 16%.

```sh
EVOLVING_DEV=1 EVOLVING_MOD16_CHECK=1 build/bin/civheadless riverreview \
  review/modern/mod-16/views/fire.json build/mod-16 --no-ids
```

The strict fixture requires all three sites. It reads the submitted boxes and wheels, checks their transforms against replay, samples the foundations against the rendered terrain and checks the ramp joints at the pad and asphalt. It also checks tyre contact, livestock exclusion and overlap between plots. Use EVOLVING_MOD16_CHECK=empty outside the Modern era to detect retained instances.

## Local results

All 11 seeds at year 7800 submitted a school, clinic and fire station, with 181 boxes and eight wheel parts per island. The first search missed fire station plots on seeds 6 and 7. Checking the remaining streets and quarter points found sites without relaxing the terrain or clearance tests. Rail, airfield, factory and electricity regressions passed across the same 11 seeds. Port checks passed on seeds 8 and 10.

On seed 9, the full set appeared at years 7400 and 8599. Empty-buffer checks passed at 7399 and 8600.

## Installed Timeline

[School](installed-school.jpg) · [Clinic](installed-clinic.jpg) · [Fire station](installed-fire.jpg)

Build, verification, installation and Timeline navigation passed. Inspected all three installed views. The clock face clears the school eaves and the fire engine leaves the central bay open. All six release Metal renders matched the development PNGs byte for byte.
