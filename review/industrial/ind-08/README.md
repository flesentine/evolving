# IND-08 · Wynelton freight wharf

Seed 8, year 6800. A timber landing on six piles carries a fixed iron jib crane. Its hook hangs over the water between the pier and the navigation lane. A brick apron joins the slate-roofed storehouse to a dry lane into town. The site is selected after the railway and industrial works. The survey can omit the wharf entirely. Workers and moving cargo belong to IND-09.

## Matched native views

The left side shows IND-07 and the right side shows IND-08 from the same saved view.

- [Landing and storehouse](landing.jpg)
- [Wider overhead view of the full route](overhead.jpg)
- [Rejected exposed coast](rejected.jpg)

## Reproduce

From the repository root, open the installed Timeline at the landing. Substitute overhead.json to see the town connection.

```sh
EVOLVING_DEV=1 EVOLVING_REVIEW_VIEW="$PWD/review/industrial/ind-08/views/landing.json" \
  "$HOME/Applications/Evolving Timeline.app/Contents/MacOS/EvolvingTimeline"
```

Run the site check and reproduce the wider gallery camera.

```sh
build/bin/civheadless industrialwharfcheck build/ind-08 8 6800
build/bin/civheadless riverreview review/industrial/ind-08/views/overhead.json build/ind-08-wide
```

## Evidence

- The submitted landing, six piles, storehouse foundation and jib support passed. The checker tested 99 points along three lines across the berth against the ocean mesh, terrain and river surface. The dry route reaches a submitted street and clears the railway.
- Direct entry at 6800 and advancing from 6799 matched deck, paving and structure transforms. Exposed, shallow, steep and river-mouth sites were rejected. The excluded coast rendered identically before and after. Seeds 1 and 3 had no eligible wharf at 6800.
- The seed 8 determinism output matched IND-07, including river mesh hash `4cdf3cfb2a9447a3` and submitted terrain hash `5159965847ff5c8d`. The freight view at seed 1, year 6210 matched the earlier PNG byte for byte. The Renaissance harbour check passed at seed 1, year 5750.

## Installed Timeline

[Landing](installed-landing.jpg) · [Town connection](installed-overhead.jpg)

The standard build, verification, installation and Timeline navigation checks passed. The installed saver presented 31 frames in the 1.5-second smoke test. Sustained performance is still due under IND-14.
