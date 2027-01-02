# Native layout trial · Round 02

[Review all 18 pairs on this Mac](http://127.0.0.1:8794/?round=13356829d8457a446bc8) · [Results](http://127.0.0.1:8794/report?round=13356829d8457a446bc8) · [Round 01](README.md)

A is the original Round 01 candidate. B is the new native Swift and Metal build on the same underlying kit revision. Both sides use the same camera, seed, lighting and time. The [inspection manifest](Round02.json) preserves the order of all 18 original scenes. The new titles and prompts describe what to inspect. Slide the divider, or switch to either image and press **D** to draw a box. Marks and votes save locally in their own round.

## What changed after the 42 annotations

| Scenes | Generator changes | What to inspect |
| --- | --- | --- |
| 1–2 | [Directional transfers](TrialTransfer.swift) choose shorter outside arms from density, fit each flyover to the lower decks and compare construction orders. All eight movements have to fit. | The tighter junction uses less land. Judge the spacing of the surviving blocks and how quickly the ramps peel off. |
| 3–6, 9 | [Service access](TrialAccess.swift) waits for the street survey. It ranks continuous cross streets by distance, skew, length and width, fits ramps to available frontage and rejects a one-way-only result. [Road surfaces](TrialRoad.swift) open the curb near a low landing. | An exit can move or disappear. Look for grade conflicts, leftover strips of pavement and side streets carrying through traffic. |
| 7–8, 12 | [Cut walls](TrialCut.swift) step down beneath mapped crossings, with gaps in the parapet over the street. [Frontage](TrialFrontage.swift) fits buildings, access paths and trees on the remaining land. | Follow the cross streets across the trench, especially at shallow angles. Some open space remains at the approaches. |
| 10–11 | Business districts are catchments. The generator searches beyond the original target for a major street where a graded approach can land. An already grounded end can continue as an urban boulevard. | Compare the river crossing and follow the new approach into the city. A successful landing is still only a geometric connection. |
| 13–14 | Walking distance to actual passenger entrances raises occupancy, shop frontage, building height and redevelopment pressure. Passenger bays can expand along the usable platform edge into parking and commercial lots. | Compare near-station density and whether the terminal still reads as isolated. |
| 15–17 | [Airport buildings](TrialAir.swift) and [public districts](TrialAirDistrict.swift) grow from demand, pier spacing, usable frontage and road access. Halls, roof forms, boarding lounges, parking, hotel and cargo sites divide the land. | Check the terminal character, taxi space, repetition and residual land. Open areas near runways are deliberate. |
| 18 | [The port](TrialPort.swift) requires dry truck access to a distributor or arterial. A yard-sized setback, warehouses and a planted belt separate new homes from loading and haul traffic. | Follow the gate road inland and look for residential conflicts, particularly around the ends of the belt. |

### Street and land-use decisions

* The street survey comes before entrance placement. A candidate needs a continuous street through the site, away from its ends and local junctions. The approach is widened through the same road width calculations used for paving, setbacks and traffic. A service bid can supply a full or partial interchange. The observed demand locations remain independent of the camera list.
* The generator can retire a redundant minor segment for a low ramp. It checks both endpoint degrees and searches the remaining graph for a short path with **all** proposed removals in effect. The curb of a retired segment no longer supports a building frontage. Through roads and the ends of branches are protected.
* [The staged changes to UrbanFabric](stage.py) fit rotated building footprints against the road decks and ramp paths. Commercial or multifamily frontage replaces detached houses beside the approaches. Existing compact blocks can remain within the larger junction. This approximates redevelopment without modelling construction history.
* The render captures a general rule even when its result moves away from the original camera. A separate six-pair comparison at the resulting exit sites is stored in `.native/round2/landings/preview.jpg`. Those supplemental views were taken before the last station forecourt pass. They do not change the review sequence.

## Checks and limitations

The Mac renderer generated 18 matched full-HD comparisons. [check_round.py](check_round.py) compares each A file with the original B bytes, checks every camera field and image dimension, and checks the per-seed capture logs. [test_review.py](test_review.py) checks the manifest sequence, guards against review inputs and literal seed comparisons in the trial sources, and tests a two-round annotation cycle in a throwaway database.

The following counts are from the subject tiles only. A ramp is a single drawn path. A district landing is a successful new approach to a distributor among the endpoints classified as business districts. The count excludes town, port and airport gates.

| Survey | Seed | Tile | Corridors | Exit sites | Ramp paths | New district landings |
| --- | ---: | --- | ---: | ---: | ---: | ---: |
| Review | 216 | 1, 0 | 2 | 6 | 25 | 0 of 2 |
| Review | 65 | 0, 0 | 2 | 4 | 22 | 2 of 2 |
| Review | 86 | 0, 1 | 2 | 3 | 17 | 1 of 3 |
| Review | 129 | 0, 1 | 1 | 2 | 8 | 2 of 2 |
| Review | 3 | -1, 1 | 1 | 2 | 6 | 1 of 1 |
| Additional | 123 | 1, 1 | 2 | 5 | 25 | 2 of 3 |
| Additional | 446 | -1, 1 | 2 | 4 | 23 | 3 of 3 |
| Additional | 480 | 0, -1 | 1 | 3 | 8 | 1 of 2 |
| Additional | 487 | 1, -1 | 1 | 0 | 0 | 0 of 2 |

In the five review tiles, the search found six new district landings out of ten targets. The marked river approach now continues to a through street. Two other targets in each of the 216 and 86 tiles still lack a fitted continuation. The station view has taller neighbouring buildings, but the western approach still has a large open area. Airport landside facilities use more of the reservation, with substantial open grass remaining beside the runway ends.

Additional geometry checks were separate from the full-scene renders. In a sample of 12 four-way crossings, the eight ramps fitted each original input and failed all 24 deliberately broken inputs. In the isolated crossing probes the total ramp lengths fell by 36.9% in world 216, 44.4% in world 65 and 44.0% in world 86. Outside the intended merges the sampled deck separation was at least 8.4 m. The maximum sampled ramp grade was 6.4%. Dry-airport checks sampled 181 sites and found no modelled aircraft overlap or missing pavement support. In a 12-site port survey five sites qualified. Removing the qualifying roads from the test inputs prevented a port from being published. None of these checks establish engineering clearance or operational safety.

**Remaining gaps.** The local street reachability check does not yet prove complete trips between cities. District landings can still fail. Highway and freight vehicles, the airport shuttle and parked aircraft are visual only. The inherited airport grading envelope, regional rail conventions and untouched generation paths described in [the audit](../DynamicKit.md) still need work. The trial only runs in a staged Cruise build. No production generator, Flight renderer or host integration has changed.

## Replay

From the highway worktree on this Mac, use `research/Highways/Trial/open.command` to reopen the saved local rounds. To build both comparison apps from source, run `research/Highways/Trial/replay.sh 02`. It stages the first trial from Git revision `2bdfaa9` and compares it with the current trial, using the same capture manifest. Replay creates a separate output directory. Feedback remains in the local review database.

```sh
trial=research/Highways/Trial
python3 -B "$trial/test_review.py"
python3 -B "$trial/check_round.py" .native/trial/manifest.json .native/round2/release/manifest.json
python3 -B "$trial/review.py" --export --round 13356829d8457a446bc8
```
