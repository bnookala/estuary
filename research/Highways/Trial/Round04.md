# Highway layout trial · Round 04

[Original 18 scenes](http://127.0.0.1:8794/?round=074f49506748ca39ac1c) · [Airport inspections](http://127.0.0.1:8794/?round=bc00554a459b00b4de8e) · [Seven further views](http://127.0.0.1:8794/?round=9cd4d0f68a8105fdadab) · [Round 03](Round03.md)

Drag the divider or choose **Before** and **After**. Use **Draw box** to mark a detail. Notes and boxes save on this Mac. Each review has its own ballot.

The original 18 comparisons and the seven further views keep the reviewed order and exact camera parameters. A is the original Round 3 candidate image, byte for byte. B comes from the combined Round 4 build. For each new airport inspection, the original Round 3 app and the revised app rendered the same new camera. These are separate from the original 25 positions.

## Where to look

The primary Round 3 review had 18 votes, five negative boxes and one positive box. Nine votes favoured the new image, four preferred the earlier image, three tied and two chose neither. The seven further views had no votes.

| View | What changed |
| --- | --- |
| 1–4, 6, 9 | A narrow strip by a ramp can now accommodate a shop or office where the street-facing door is accessible. The [frontage survey](TrialDistrict.swift) evaluates rows of lots together and increases spacing between sports sites. Housing still needs separation from ramps. Look for the remaining fragmented plots in view 3. |
| 5 | Following the airport change, the old industrial exit had given way to a partial junction across the river. The [ramp solver](TrialAccess.swift) now follows the curved mainline to candidate streets on either bank, checks both directions and prefers four ramps. A divided pair of half diamonds is also possible. View 5 now has a full diamond. Compare further view 6 to see where the earlier ramps went. |
| 7, 8, 12 | [Hedges](TrialDistrictVerge.swift) follow retaining walls, breaking for crossings and approaches. [Local links](TrialCut.swift) can share a nearby bridge when their approaches fit. Some diagonal links remain. |
| 10–11 | The planner retains the approved through boulevard and its turning ramps. A street changing from divided road to urban avenue retains its eligibility as a destination. Inspect further view 3 for the actual split. |
| 13, 18 | Metro and quay views test the surrounding street changes. No new metro network or quay generator was introduced in this round. |
| 14 | Three marks concerned homes next to freight, the rural road and the crowded station junction. The [freight pass](TrialFreightAccess.swift) holds back roadside housing until the working area is known, checks for a continuous urban avenue and favours a mid-block T junction for the station. The marked yard has five switching tracks and 21 work sites. Some grass and a more distant house remain. |
| 15 | The small diamond at the entrance was where an oblique highway cut into the access fork. The highway now ends on a compact roundabout. Airport views 1–3 show the road junction, terminal forecourt and opposite runway edge. |
| 16–17 | Compare the entrance loops and the number of separate buildings and apron lanes. Airport views 4 and 5 show their public sides. |

## How an airport is divided

The [site survey](TrialAirSite.swift) fits the reservation to demand, existing strips, terrain and access. A second decision distributes available space between passenger and maintenance uses. It tests lateral runway positions for ground work and lost overwater approaches while retaining the surveyed public entrance. When space permits, maintenance or cargo sheds face a second apron on the other side of the runway group. Trucks can approach along the perimeter road. Each strip has a parallel taxiway on either side, with turning curves, selected crossings and holding marks.

The [terminal planner](TrialAirCampus.swift) allocates a gate budget based on demand, transfer share, apron depth and walking distances. Within a curb capacity and walking budget, piers share a public terminal. Beyond those limits a new terminal receives its own approach loop, drop-off area and connection to a shared airport distributor. Detached satellites use aircraft stands on both sides. Marked airside coach paths connect them to a terminal. Only the individual parking areas and circulation routes receive pavement.

[Seattle's train guide](https://www.portseattle.org/blog/users-guide-train-sea-airport) illustrates passenger transfers to the N and S gates. [Chicago's terminal transfer guide](https://www.flychicago.com/ohare/ServicesAmenities/services%2F/Pages/tbt.aspx) distinguishes the core terminals and Terminal 5. [Hong Kong's people mover](https://www.hongkongairport.com/en/passenger-guide/airport-facilities-services/automated-people-mover) also serves a midfield concourse. These examples inform the separation of curbside access from airside transfers. None supplies a plan, gate coordinates or routing graph to Estuary.

| Main view | Public terminals | Satellites | Gates | Fitted land |
| --- | ---: | ---: | ---: | ---: |
| 15 | 2 | 1 | 54 | 11.16 km² |
| 16 | 3 | 2 | 58 | 12.08 km² |
| 17 | 1 | 3 | 68 | 12.83 km² |

The three survey areas stayed the same in this comparison. The development on each side of the strips changed. Airport inspections 6–9 cover additional sites. Views 10 and 11 show single-runway sites with one public terminal each. The first needs two detached satellites, while all of the gates at the second fit on connected piers.

## Checks and open issues

A sweep of 520 region seeds found 181 eligible mainland airports. The [geometry test](check_airports.swift) measured 181 distinct pairs of dimensions and checked repeatability, runway ground samples, tile margins, drawn parts, pavement and approximate aircraft spacing for 8,682 aircraft. The aggregate plan offered 8,786 gates against 8,700 requested. Paired gates account for rounding.

| Count per site | 0 | 1 | 2 | 3 | 4 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Terminals | 0 | 33 | 121 | 22 | 5 |
| Satellites | 85 | 18 | 64 | 14 | 0 |

Seventeen sites generated a single public terminal and two satellites. At 87 sites the survey fitted a rear service apron. Holding each site, strip survey and random state constant while halving demand reduced gate capacity at every one of the 181 sites. The normal demand run yielded 24 airports with a single terminal and satellites, and 72 with multiple terminals and satellites.

The following numbers cover each entire subject tile, including areas outside the camera. An access site is a junction with a local road. A ramp path is a single rendered movement. Counts of added sports grounds exclude inherited parks.

| Subject | Local access sites, 3 → 4 | Ramp paths, 3 → 4 | Connected business areas | Added sports sites, 3 → 4 | Hedge in metres |
| --- | ---: | ---: | ---: | ---: | ---: |
| 216 | 1 → 4 | 12 → 20 | 1 of 2 | 55 → 33 | 0 |
| 65 | 3 → 7 | 20 → 32 | 2 of 2 | 73 → 53 | 1818 |
| 129 | 2 → 3 | 9 → 11 | 2 of 2 | 26 → 17 | 1764 |
| 86 | 4 → 4 | 22 → 24 | 0 of 3 | 76 → 58 | 1815 |
| 3 | 2 → 4 | 6 → 12 | 1 of 1 | 50 → 36 | 1887 |
| **Total** | **12 → 22** | **69 → 99** | **6 of 10** | **280 → 197** | **7,284** |

Views 10 and 18 are pixel-identical to Round 3. View 10 received a preference for the previous regional route without a comment. The retained airport entrance kept the same regional alignment, so this preference remains open. View 18 was a tie. Four of ten business district targets still lack fitted connections.

The trial remains separate from production EstuaryKit. It still favours parallel runways, parallel piers and a rectangular grading envelope. The shared city approach can feed separate building entrances. Individual terminals do not yet get independent intercity routes. Coach, highway and aircraft movements in these views are illustrative. There is no simulated passenger transfer, continuous intercity routing or validated moving-aircraft clearance. Reclaimed airports retain their existing generator. Tests used the native Mac renderer.

## Reproduction

Run these commands from the isolated highway worktree. Replay builds the previous trial from revision `d4e00d7` and stages the current sources separately. Only the review and test tools read the camera manifests.

```sh
trial=research/Highways/Trial
python3 -B "$trial/test_review.py"
bash "$trial/check_airports.sh" 1 520
bash "$trial/replay.sh" 04
```
