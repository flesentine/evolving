# MOD-10 · Local minibus service

[Waiting passenger](stop.jpg) · [Two stops](town.jpg)

Left is 7266dcd and right is MOD-10. Seed 7 at year 7410 shows the kerbside sign and passenger. Seed 5 at year 7800 shows both stops on one street. In that scene the bus arrives at 22.2 seconds and reaches the second stop at 2 seconds after the clock wraps.

Local services use supported straight street sections, with one or two stops each. Passengers step towards the left-hand door and disappear at boarding. The door is static. Journeys terminate at the ends of the supported section. There are no transfers or changes to world history.

From the project root, start the installed Timeline with playback enabled.

```sh
EVOLVING_DEV=1 EVOLVING_PLAY_REVIEW=1 EVOLVING_REVIEW_VIEW="$PWD/review/modern/mod-10/views/stop.json" "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

The development matrix for seeds 1–11 at year 7800 passed the traffic checks with 46 stops on 44 services. The final animation adds a walking stride and suppresses stationary bus spray. Replay the vehicle, pavement, dwell, instance and separation checks with the following command.

```sh
EVOLVING_DEV=1 EVOLVING_MOD10_CHECK=1 build/bin/civheadless riverreview review/modern/mod-10/views/town.json build/mod10 --no-ids
```
