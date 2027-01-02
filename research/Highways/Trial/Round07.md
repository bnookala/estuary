# Highway trial · Round 7

[Open all comparisons on this Mac](../../../.native/round7/publish/gallery.html) · [Revisit the annotated views](../../../.native/round7/publish/gallery.html#annotated) · [Selected pairs](../../../.native/round7/publish/compare.jpg) · [New locations](../../../.native/round7/publish/gallery.html#visits) · [Revised Round 6](Round06Revised.md)

Round 6 received 95 votes. The revision won 42, the original won 11, 27 tied and 15 were marked neither. I used the 16 scene notes and 24 marked details across 35 views to guide this iteration. A vote with no explanation indicates a preference but leaves its cause open.

The first 12 groups preserve all 95 cameras across 25 world seeds. A uses the exact JPEG you reviewed from the revised Round 6 build at `7dce664`. B uses the same location, orientation, field of view and time in the new build. Some buildings have moved or lost a bid for the land. The old camera stays fixed so you can see the replacement. The separate [nine additional views](Round07Visits.json) show two fairs, two zoos, two racecourses, a transfer yard and two tram stops. Each of those has a fresh render from both builds.

Choose **Only annotated views** in the gallery to revisit the 35 marked scenes, or **Show every view** for the complete set. Switch between Round 6 and Round 7, then open any image to zoom, draw a box or vote. The old ballots remain separate.

## Direct review links on this Mac

[City streets](http://127.0.0.1:8794/?round=6a8377cdfc4a6093c1b1) · [Parks and recreation](http://127.0.0.1:8794/?round=98ec61834af99d318d43) · [Public transport](http://127.0.0.1:8794/?round=5ac19ebb3d780bcec27c) · [On the water](http://127.0.0.1:8794/?round=3144b14414ac7522a43d) · [Terminal shapes](http://127.0.0.1:8794/?round=36a04426272589c401d5) · [Airports](http://127.0.0.1:8794/?round=13a741c3fdba9240337c) · [Ports](http://127.0.0.1:8794/?round=93d2c57849ed19257e05) · [Rail stations](http://127.0.0.1:8794/?round=03c386f12defeac21472) · [Original views](http://127.0.0.1:8794/?round=4ca7ea804afe97438bc7) · [Airport approaches](http://127.0.0.1:8794/?round=688035d5e7c8ef7542c3) · [Further views](http://127.0.0.1:8794/?round=684905fc6b581e6acb6a) · [District approaches](http://127.0.0.1:8794/?round=50b12429770a9839f685) · [New locations](http://127.0.0.1:8794/?round=0b8c7a6759781755ca8a)

## What changed

| Your observation | Planning rule to inspect |
| --- | --- |
| Too many detached round terminals and low bridges above aircraft | [Concourse shapes](TrialAirForm.swift) compete for usable frontage according to stand pitch, apron depth, gate demand and crossing aisles. Attached fans, piers, arcs and straight flanks can coexist. Closely spaced public halls can share a gallery. Isolated gate lounges use a passage below the apron with lifts inside the buildings. [Airport entrances](TrialAirDistrict.swift) split traffic into curved approaches with crossings clear of the turns. |
| Port roads seem to stop short or turn sharply | [Port approaches](TrialPortRoad.swift) fit the motorway, truck route and gate to a shared roundabout where grades and angles permit. The surface and route graph share the same entry points. Warehouse access roads seek a second junction, with turning space at closed ends. |
| Trams run high above streets and transfers are too long | [Light rail](TrialRailLight.swift) tries a terrain-following profile including the workshop. Excessive grades or clearance conflicts keep the elevated alignment. The planner also tries closer transfer points. Check the elevated neighbourhood stop alongside the two street-level examples. |
| Station plots feel empty and high-speed tracks end abruptly | [Station forecourts](TrialRailCourt.swift) fit a taxi turnaround and crossing where the slope permits. Terminal tracks gain stops and protective structures. Shops follow walking demand, available frontage and rail setbacks. |
| Grass reaches the edges of working yards and important city buildings | [Parcel surfaces](TrialLotFinish.swift) follow the actual sidewalk polygon and slope. Short round buildings get a café treatment with parking where it fits. Towers and public buildings get plazas, seating or planting. Service lots get hardstanding. Woodland planting respects the finished lot. |
| The ferry meets a cul-de-sac and the waterfront walk breaks at piers | [Street checks](TrialLanding.swift) require a through route away from a turning court. [Shore planning](TrialWater.swift) reserves a continuous walk along suitable dry reaches before placing sheds. The public path can pass a derelict wharf while the unsafe deck remains closed. |
| Attractions, racecourses and waste sites use unsuitable blocks | [Site selection](TrialPlaces.swift) favours visitor demand near water for fairs, bigger plots with residential separation for zoos and low-density industrial land beyond the centre for waste. Fairs have one carousel. Zoos reserve visitor parking. [Racecourse entrances](TrialRace.swift) require a connector or regional road with no nearby sampled houses. Unsuitable sites can be declined. |
| Too many simple walking loops | [Trail planning](TrialPark.swift) keeps the campground loop and grows out-and-back branches towards separate overlooks, ridges or streams. Available terrain determines how many fit. |

## What the checks found

- Of the original 95 views, 90 changed and 5 stayed byte-identical. All 35 with a note or box changed. The gallery labels unchanged pairs. All 104 pairs, including the nine supplementary locations, were verified at 1920 × 1080. The 17 review tests include an intentionally changed camera to check that the validator catches a mismatch.
- Across 97 regional highway traffic surveys, 1,400 turns and 280 transfers produced zero unmatched connections. This tests the simulated connections present in the sample.
- The same 780-region airport survey produced 279 eligible mainland fields and 13,650 gates in both builds. Of 561 terminal groups, 13 used only rotundas, down from 316. A wider 1,500-region run found 526 eligible fields, all with distinct fitted dimensions. Of these, 456 mixed gate forms. Reducing demand reduced gate capacity at every one of the 526 sites.
- The rail checks sampled 22 regions, including 16 outside the review. Seven of ten tram lines fit at street level. The other three stayed elevated. Metro and light rail stop centres were 65–80 m apart, previously 102 m. The checks covered 62 tram legs, 14 express stations and 119,040 carriage poses.
- A separate port survey checked the four marked ports and four unrelated regions. All eight truck gates joined the street network. Six had motorway approaches and all six fitted a shared junction. The synthetic checks covered 2,738 approach configurations and 37,044 port plans. Ten additional regions exercised the highway timetable away from the gallery.
- Placement checks covered 2,000 rotated and translated lots, three rejected geometries, 1,792 building assemblies, five road cross sections and 128 rotated waterfront street networks. The latter distinguish through streets from dead ends. The camera tests check that the layout sources stay independent of review manifests, feedback files and numeric seed comparisons.

The Wi-Fi review served all 208 full-size images and 208 thumbnails. Each of the 13 groups started without votes. The Mac and Wi-Fi services agreed on all ballots, and stale test updates changed no votes. The previous Round 6 state matched the pre-render export. Verification used the Mac over its local network address. A physical phone was not tested.

## Limits worth reviewing

Some zoo sites still face homes across a street. The waterfront walk can stop at a steep, obstructed or wet reach. Some station shop roofs repeat. The tram crossings have no signal priority, and scheduling does not yet carry trucks around the new gate circles. The express halls serve existing regional routes. Reclaimed airports retain their previous treatment. The underground passages are hidden from above and have no passenger simulation. These surveys sample generated worlds and cannot rule out every overlap or route gap.

## Reproduction

Run from the isolated highway worktree. The stage step applies the trial to an archived copy of EstuaryKit. Review cameras and ballots stay outside the planner. The replay builds both sides, captures all comparisons and registers them in the local review tool. It regenerates the before images. The published gallery preserves the original files for the first 95 instead. The annotated filter uses a local feedback export and is absent from a clean replay.

```sh
trial=research/Highways/Trial
python3 -B "$trial/test_review.py"
bash "$trial/check_places.sh"
bash "$trial/check_airports.sh" 1 1500
bash "$trial/check_new_rail.sh" 351,0,1 196,0,1 187,0,1 {1140..1144} 86,0,1 65,0,0 24,-1,0 13 {1155..1164}
bash "$trial/check_transfers.sh" {1301..1310}
bash "$trial/replay.sh" 07
```
