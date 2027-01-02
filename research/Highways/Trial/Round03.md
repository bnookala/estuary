# Native layout trial · Round 03

[Review the 18 original views](http://127.0.0.1:8794/?round=e97a21465ab49661f679) · [Seven additional views](http://127.0.0.1:8794/?round=78374f367bb69ffe8bb7) · [Round 02](Round02.md)

A is the exact image reviewed as B in Round 02. B is the next Swift and Metal trial. The [original camera sequence](Round03.json) keeps position, yaw, tilt, field of view, time and seed. **D** marks a detail. Each review saves its own notes, votes and boxes locally.

Round 02 received 18 votes and 14 boxes. Fifteen votes favoured the revision, one favoured the previous view and two chose neither. The marked issues included buildings inside ramps, vacant blocks, the end of a highway, a street over a trench, the area around the metro, the freight terminal and the airport estate.

## The airport competes for land

The earlier dry-site trial varied runway and terminal geometry inside a reservation inherited from an airport family. [The new survey](TrialAirSite.swift) sizes even the first terrain reservation from regional demand. It fits the operating area around the runway ends, stagger, spacing, access roads and space for passenger and freight facilities. The [staging changes](stage_air.py) then repeat grading and drainage using the fitted plan, before streets and other development take their share of the land. The road planner uses the new airport entrance. Building height limits follow the same strips as the rendered aircraft.

For a possible waterside approach the planner tests both directions of each strip, across a widening fan, on up to 96 bearings. It considers water, homes, high ground, construction costs and whether the city can reach the entrance. An inland airport can keep its original terrain-derived bearing. Its reservation can move and resize around the inner passenger runway.

| Original view | Previous area | Fitted area | Result at the same camera |
| --- | ---: | ---: | --- |
| 15 | 22.68 km² | 11.16 km² | The runways turn toward the water. Development returns on both sides. |
| 16 | 22.68 km² | 12.08 km² | The terminal stays close to the original site while the airport boundary moves inward. |
| 17 | 22.68 km² | 12.83 km² | The landside district contracts and streets approach the new airport entrance. |

In view 15 the camera faces approximately east. The near-vertical runways in the picture run roughly east–west in world coordinates. A compass direction is never forced. The target is a clear approach over water where the site permits one.

## What to compare

| Scenes | Changes and tradeoffs |
| --- | --- |
| 1–2, 5, 10 | Moving an airport gate changes which highway routes and crossings win. The two named stacks shifted by about 3.1 km and 650 m. The first now lies outside the frame. Use the [additional pairs](http://127.0.0.1:8794/?round=78374f367bb69ffe8bb7) to see both new locations and the industrial approach. |
| 3–4, 6, 9 | [Street frontage](TrialDistrict.swift) uses an [occupancy grid](TrialLotMask.swift) that splits diagonal structures into short strips. A missing edge no longer rules out every lot. Dry, accessible frontages can receive courts, pitches, workshops, offices and parking. Where ramps and mainlines squeeze a plot, the trial screens it from traffic and excludes new ordinary housing. |
| 7–8, 12 | [Street realignment](TrialCut.swift) moves shared junctions outside the walls of a cutting and checks approach grades. Through streets can still bridge the highway. Look for turns or long sections travelling along the opening. |
| 11 | [Boulevard planning](TrialAccess.swift) traces the receiving street through changes of road ID. It looks for an onward connection, then tests each curved turn against intersecting streets and available merge distance. The river approach now has a wide through connection and two turn ramps. Further view 3 shows the junction up close. |
| 13 | Development follows the metro entrances and the buildable edges of the elevated guideway. The diagonal strip at the upper left carries regional rail. It now has a planted buffer. |
| 14 | [The freight pass](TrialFreight.swift) takes a fan of switching tracks off the existing freight rail and tests industrial plots against streets, loading loops and occupied land. The marked terminus gained five tracks and 20 work sites in its catchment. A constrained or through station can retain its existing tracks. |
| 18 | The earlier port and truck access rules remain in use. Inspect their fit with the surrounding development. |

## Checks

The [dry-airport test](check_airports.swift) surveyed seeds 1–520. It found 181 eligible sites and 181 distinct width and depth pairs. Of those, 96 received a single runway, 62 a pair, and 23 three runways. Twenty turned toward water. Areas ranged from **6.39 to 16.61 km²**. Seven reservations expanded. The median change was a reduction of 37.1%.

The test repeated each airport fit with identical inputs, checked sampled runway levels and tile margins, verified the bounds of drawn parts with a 10 m tolerance and sampled pavement support and separation for 8,054 model aircraft. These are geometric tests. Actual aircraft movements, wind, operational separation and engineering clearances need separate evaluation.

The final integrated run used the following subject tiles. Counts cover the entire tile, including sites outside the images. District results count approaches for which the solver fitted a continuation to a major street.

| Set | Seed | Local exits | Ramp paths | District connections | Added sports sites | Workshops and offices |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Review | 216 | 1 | 12 | 1 of 2 | 55 | 1315 |
| Review | 65 | 3 | 20 | 2 of 2 | 73 | 1803 |
| Review | 129 | 2 | 9 | 2 of 2 | 26 | 719 |
| Review | 86 | 4 | 22 | 0 of 3 | 76 | 1939 |
| Review | 3 | 2 | 6 | 1 of 1 | 50 | 1340 |
| Extra world | 178 | 3 | 20 | 1 of 3 | 47 | 1319 |
| Extra world | 187 | 5 | 27 | 2 of 2 | 52 | 1611 |
| Extra world | 235 | 3 | 22 | 2 of 2 | 103 | 2561 |
| Extra world | 316 | 3 | 19 | 2 of 2 | 85 | 1511 |

The seven [further cameras](Round03Further.json) are a separate inspection set. Both builds were rendered at each of those locations. The generators never load either manifest, votes or rectangles. Tests check for review inputs and direct comparisons against literal world seeds in the trial sources. The kit uses seeded variation throughout. The four additional worlds were chosen for dry airports and cover independent terrain, rail and road scenarios.

### Limits

This remains an isolated Cruise prototype. Dry airport land area is dynamic. The outer grading envelope is still rectangular and this version favours parallel runways and terminal piers. Reclaimed islands retain the separate existing earthworks system. The [kit audit](../DynamicKit.md) identifies other inherited conventions. The production generator, host airport operations and distant Flight rendering are unchanged.

There are still gaps between some lots. Four of ten business district targets in the main five tiles lack a fitted connection. The trial shows physical lanes, ramps and a switching yard. The new highway movements and shunting are static, and the tile solver does not certify complete intercity trips.

## Reproduce

Run from the highway worktree. The replay builds Round 02 from Git revision `d54b28f` and stages the current trial separately. The airport test accepts an optional first and last seed.

```sh
trial=research/Highways/Trial
python3 -B "$trial/test_review.py"
bash "$trial/check_airports.sh" 1 520
bash "$trial/replay.sh" 03
python3 -B "$trial/check_round.py" .native/round2/release/manifest.json .native/round3/publish/manifest.json
python3 -B "$trial/review.py" --export --round e97a21465ab49661f679
python3 -B "$trial/review.py" --export --round 78374f367bb69ffe8bb7
```
