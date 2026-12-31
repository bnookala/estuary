# Highway layout trial · Round 06

[Main comparison](http://127.0.0.1:8794/?round=a7045bae3f12151550b5) · [Airport variations](http://127.0.0.1:8794/?round=a6760e8c3009927f999f) · [Port variations](http://127.0.0.1:8794/?round=dc9ee3763a35d8de2eb1) · [Train station variations](http://127.0.0.1:8794/?round=f3c3477dfd20bf525efd)

[Earlier airport cameras](http://127.0.0.1:8794/?round=dc5e2a9287937c700a5f) · [Further views](http://127.0.0.1:8794/?round=2226fbb3160ffeeaf558) · [District approaches](http://127.0.0.1:8794/?round=d370dc0760621776671a) · [Browse all 24 variations](../../../.native/round6/publish/gallery.html)

## What changed after the vote

The 18 Round 5 decisions included ten preferences for the new image, seven ties and one preference for the earlier image. The three supplemental reviews had no votes. The three written box annotations were all on [view 17](http://127.0.0.1:8794/?round=a7045bae3f12151550b5#s86-airport-1). Each returning comparison starts from the exact Round 5 candidate file. The 39 returning camera records match in order, position, orientation, lens and simulation time. The 24 additional pairs show the same location and time in two independent native builds.

There are 63 comparisons across 23 regions. Five are pixel-identical and remain available as references. These are main view 10, further view 3, district approaches 1 and 2, and airport variation 2. Both the Mac and local network endpoints served all 126 full-size images. The gallery uses 48 smaller previews. A stale update was rejected in each set without recording a vote. All four prior feedback snapshots remained unchanged. The phone endpoint was tested from the Mac.

- **The dark roof.** A repeated sawtooth shed mesh presented a bank of steep, shaded faces to this camera. The new [terminal wings](TrialAirDistrict.swift) use shallow vaults with roof lights. In the annotated rectangle, pixels with all three channels below 86 fell from 7,952 to 392. This is an image check on the two renders.
- **Both grass gaps.** The [airside planner](TrialAirCampus.swift) spans the entire row of satellite stands with an apron between its two through taxi lanes. It preserves the runway infield, fits transverse taxiways between neighbouring buildings and matches each shuttle to a different secure aisle. Gate count weights the cost of a lateral detour. Review the airside edge of the slab as well as the additional paving.
- **[The station blocks](http://127.0.0.1:8794/?round=a7045bae3f12151550b5#s65-metro-0).** The preference for the earlier streetscape came without a written reason. The working interpretation was to keep continuous storefronts on the busiest walks. The generator reserves deeper setbacks for larger sites farther out. At regional entrances it uses the actual adjoining shop parcels and slope to fit a plaza, arcade or hotel on each side of the road.
- **Highway edges.** The ties left room to test a smaller change along viaducts. Each outside edge considers [nearby homes](TrialRoadside.swift), roof height, distance, water and adjacent ramps. [Screens](TrialRoad.swift) follow the deck only where a sustained run fits. The original highway routes and ramp schedules remain in place. The five main regions retain 22 local access sites and highway approaches to nine of ten business districts.

## Where the layouts differ

| Gallery | Examples to compare |
| --- | --- |
| [Airports](http://127.0.0.1:8794/?round=a6760e8c3009927f999f) | 1 has one ticket hall and two satellites. 2 has four independently served public buildings with no satellite row. Its two images are identical. 5 has four public buildings, two satellites and 68 gates. 8 shows three runways. |
| [Ports](http://127.0.0.1:8794/?round=dc9ee3763a35d8de2eb1) | 1 uses nine grain silos and a conveyor beside a container berth. 2 devotes its only berth to containers. 4 has 16 silos beside a deep storage yard. 8 has six refrigerated blocks. The [original quay](http://127.0.0.1:8794/?round=a7045bae3f12151550b5#s129-quay-0) keeps all 14 blocks and uses three for refrigerated cargo. |
| [Train stations](http://127.0.0.1:8794/?round=f3c3477dfd20bf525efd) | 1 stacks two services and trims the lower canopies around the transfer. 3 has side shelters. 5 turns trains back. Compare regional passenger halls in 2 and 8, about 74 and 48 m wide respectively. 4 and 6 put public access beside freight operations. |

The [yard](TrialPortYard.swift) uses a sample of cultivated land and population inland of the surveyed gate. A [grain elevator](TrialPortElevator.swift) needs room for intake, storage and a belt to the selected hatch while retaining a working container berth. Truck crossings avoid crane wheels. The [station planner](TrialStation.swift) uses the line geometry, surrounding activity, crossing clearance and street approaches. [Station squares](TrialStationSquare.swift) work within the existing frontage grants. None of these decisions reads a camera, ballot or review region list.

## Validation

| Check | Result |
| --- | --- |
| [Native airport survey](check_airports.swift) | 780 regions in two runs yielded 279 eligible mainland sites with one to three runways and one to five public terminals. All 534 secondary wings passed the roof check. All 158,460 pavement samples in 151 gaps passed. Reducing demand with the same geometry and random stream reduced gate counts at all 279 sites. |
| [Port demand](check_ports.swift) | 37,044 paired combinations held the berth and gate geometry fixed while changing the inland market. They produced 60 silo arrangements. These are stress tests. They do not estimate how often a region grows grain. |
| [Train stations](check_stations.swift) | 8,484 metro and 8,484 regional cases passed tests for platform, canopy, hall, crossing and parapet geometry. |
| [Traffic](check_transfers.swift) | 12 of 21 tested regions generated highway traffic. All 245 ramp movements had schedules. The 64 transfers each contribute two joins, for 309 continuous joins and zero unmatched ramps. This includes 124 joins in the five original regions. |
| [Review](test_review.py) | 12 checks passed, including camera equality, unique variation views, gallery links, vote isolation and separation of review data from planning code. [Image checks](check_round.py) compare each returning A file byte for byte against the last reviewed B file. |

## Scope and replay

This work lives in the native highway trial. The production kit and main branch are unchanged. Airports still favour parallel piers. Reclaimed airports keep their existing treatment. Port loading, shuttle and passenger activity are visual studies. Station changes use the existing rail alignments. Highway traffic ends at local streets. The screen rule is a visual approximation without an acoustic model. In a separate preliminary port probe, earlier homes fell within a preferred buffer near a distributor tie-in. The nearest was 37 m from the truck path. That preference is still advisory for pre-existing homes.

Run from the highway worktree on the Mac. The replay builds the previous trial at `d9afd59` and the current staged kit, then renders and registers the seven comparisons. The region arguments below select tests only.

```sh
trial=research/Highways/Trial
python3 -B "$trial/test_review.py"
mkdir -p .native/trial
swiftc -O "$trial/TrialStationLayout.swift" "$trial/check_stations.swift" -o .native/trial/check-stations
.native/trial/check-stations
bash "$trial/check_airports.sh" 1 520
bash "$trial/check_airports.sh" 521 780
bash "$trial/check_transfers.sh" 216,1,0 65,0,0 129,0,1 86,0,1 3,-1,1 628,1,1 351,0,1 582,0,-1 402,0,-1 {801..812}
bash "$trial/replay.sh" 06
```
