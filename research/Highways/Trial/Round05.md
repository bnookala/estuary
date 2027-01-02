# Highway layout trial · Round 05

[Original 18 views](http://127.0.0.1:8794/?round=00f9dc9153736b12da84) · [Airport inspections](http://127.0.0.1:8794/?round=13bf6f81ecca10109482) · [Further views](http://127.0.0.1:8794/?round=16a9897f96b0d873896a) · [New district close-ups](http://127.0.0.1:8794/?round=ce27bc14dbbc6e546167)

Round 4 received 16 preferences for B and two ties on the main ballot. Both ties were on identical images. There were no boxes, comments or tags, and neither supplemental set had votes. Those results support keeping the existing road corridors, terminal groupings and industrial access. The more detailed choices in this round are experiments for review.

All 36 existing views retain their order, position, direction, lens and 90-second capture time. A reuses the exact Round 4 candidate JPEG, and B comes from the combined Round 5 app. Three additional views look at newly connected districts from matching cameras in both builds. Use **Draw box** on either side to flag a feature worth keeping or changing. Each group saves independently on the Mac.

## Where to look

| Views | Question for review |
| --- | --- |
| District approaches 1–3 | Does the highway become a city street convincingly? In 1 the curve takes the place of a plaza. In 2 the local bridge crosses farther up the river. In 3 the approach turns between towers beside the railway. |
| Main 4, 6 and 9 | Compare traffic on the mainline with the outside lane serving ramps. [Watch ten seconds from view 6](../../../.native/round5/publish/Merge.mp4). |
| Main 7, 8 and 12 | Look at the bridge edges where the sidewalks pass above the open cut. |
| Main 10 and 11 | The regional view barely changes at this scale. The established boulevard split remains in place. The additional district shots isolate what moved. |
| Main 13 and 14 | Inspect the stepped buildings and entrance courts on eligible station streets. The switching yard and housing separation remain. |
| Main 15–17 and airports 2, 4 and 5 | Trace each entrance loop to its principal hall. Can a passenger cross from a coach stop? Inspect the smaller sites in airport views 10 and 11 as well. Airport view 3, on the maintenance side, is pixel-identical. |
| Main 18 | Follow the new aisles between the cranes, loading courts and gate. There are fewer uninterrupted stacks and more space for trucks. |

## How the rules changed

**Highway access.** When a district approach fails, the [solver](TrialAccess.swift) walks back along its descent using the elevation difference and available grade. It searches neighboring street faces on either flank, checks the land, water, clearance, existing ramps and street connections, then releases the old footprint on success. The [street bridges](TrialCut.swift) use each fitted crossing's skew, width, bank, grade and junction cuts. [Station frontages](TrialStationFront.swift) use the approved building envelope, walking distance, employment and parcel dimensions to fit a court and upper floors.

**Moving traffic.** The [timetable](TrialTraffic.swift) samples curved lanes and ramp elevations on the native traffic clock. Demand comes from metropolitan density, jobs, corridors and proximity to freight and airport entrances. Ramp schedules use gaps in the outer lanes. A transfer must find a compatible time on both roads. The same vehicle follows the mainline, ramp and receiving lane. Speed varies with lane, demand, approach distance and curvature. Highway traffic shares the kit's left-hand travel, lighting, vehicle models and density control. The clip contains 240 native frames at 24 fps. Its first JPEG matches the reviewed image byte for byte.

**Terminal entrances.** The [campus planner](TrialAirCampus.swift) chooses the principal check-in hall by the walking distance to each pier weighted by its gate count. [Curb design](TrialAirCurb.swift) separates coaches when the usable curb, boarding load and available depth support a second lane. It fits shelters between crossings. Independent public buildings retain their own entrances on a common airport road. Detached satellite gates stay airside.

**Port circulation.** The [yard planner](TrialPortYard.swift) fits vessels along the surveyed quay, then breaks the usable apron into parcels around the truck gate and cross aisles. Each parcel competes for either stack direction, reserving transfer lanes and gantry tracks. The [port](TrialPort.swift) fits loading courts, truck staging and a turning area to the remaining land. The 540 m quay in view 18 now serves two longer vessels and has 14 transverse storage blocks.

## Verification

Counts refer to whole subject tiles. A local access site is a junction with a local road. A district connection records a fitted highway approach to a connected street. A transfer is a ramp between two mainlines. These are different counts.

| Region | Districts reached, 4 → 5 | Local sites, both | Ramp paths, 4 → 5 | Transfers | Station courts |
| --- | ---: | ---: | ---: | ---: | ---: |
| 216 | 1 → 2 of 2 | 4 | 20 → 20 | 8 | 67 |
| 65 | 2 → 2 of 2 | 7 | 32 → 32 | 8 | 47 |
| 129 | 2 → 2 of 2 | 3 | 11 → 11 | 0 | 23 |
| 86 | 0 → 2 of 3 | 4 | 24 → 25 | 8 | 49 |
| 3 | 1 → 1 of 1 | 4 | 12 → 12 | 0 | 35 |
| **Total** | **6 → 9 of 10** | **22** | **99 → 100** | **24** | **221** |

- The [clock and port checks](check_transfers.swift) verify continuity at each scheduled join, repeatability at arbitrary times, and preservation of vehicle positions when reducing density. A synthetic flyover also checks space at its two joins. All 100 ramp movements across the five reviewed tiles received schedules and passed the 124 join checks. Six of twelve additional regions generated a highway timetable. Those six yielded 121 ramp movements, with all 129 joins continuous. The other six had no highway timetable.
- Of 37,044 synthetic quay combinations, all fitted storage away from the measured lane and berth envelopes. 13,275 mixed stack orientations and 10,956 used different vessel sizes together.
- The [airport survey](check_airports.swift) covered 520 region seeds. All 181 eligible mainland sites retained their runway and terminal groupings and distinct footprint dimensions. Of 361 terminal buildings, 145 gained a separate coach curb. Holding the frontage and gate distribution fixed and halving demand returned 79 of those to shared loading. Separately, halving the gate budget input reduced capacity at all 181 sites.
- Nine [review tests](test_review.py) check camera equality, unique inspections, saved feedback and isolation of generator inputs. [Image verification](check_round.py) checks the reviewed A files, camera logs, ordering and both 1920 × 1080 images. No solver reads the camera lists, ballots or annotation boxes.

## Limits and replay

One district still lacks a fitted approach. Traffic schedules end at local street boundaries. They do not yet provide continuous travel between tiles, reactive queues, arbitrary lane changes or a guarantee of collision-free movement. Airport coach stops, aircraft and port activity are visual studies. The airport trial covers mainland sites and still favors parallel piers. The shipping kit and its existing regional generators remain separate. These checks used the native Mac build, with network responses verified from the Mac.

Replay in the highway worktree. The script builds the previous trial at `c967a3b` and the current sources over the same kit revision. All seeds in the commands are test inputs.

```sh
trial=research/Highways/Trial
python3 -B "$trial/test_review.py"
bash "$trial/check_airports.sh" 1 520
bash "$trial/check_transfers.sh" 216,1,0 65,0,0 129,0,1 86,0,1 3,-1,1 {601..612}
bash "$trial/replay.sh" 05
```
