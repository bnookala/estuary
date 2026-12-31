# Highway traffic in EstuaryKit

**Recommendation.** Give each carriageway and ramp its own directed lanes. Compile trips against the finished road surfaces before rendering. Feed the existing vehicle renderer from a second, optional timetable. The first useful demonstration is a continuous trip from an airport approach onto a mainline, across a tile boundary, through a freeway fork and down an exit to a city arterial. Preserve the same vehicle, direction, paint and motion throughout.

## What the current engine can reuse

At `be1f67b` there are three different pieces to keep separate.

| Component | Current contract | Implication |
|---|---|---|
| [StreetNetworkMap](../../Native/EstuaryKit/StreetNetworkMap.swift#L69) and [EstuaryCruise.streetRoute](../../Native/EstuaryKit/Cruise.swift#L523) | On-demand routing by distance over both directions of centimetre-quantized 2D edges in loaded tiles. | A ramp in this graph becomes reversible. Two decks ending at the same map point can weld. Keep the existing public query for surface roads. |
| [UrbanFabric](../../Native/EstuaryKit/UrbanFabric.swift#L392) and [RoadTraffic](../../Native/EstuaryKit/RoadTraffic.swift#L76) | Bake straight, aligned metropolitan runs from the survey graph, clip within a tile, add a second lane only where the whole run fits, fit heights to emitted strips. Launch spacing is 60 or 120 seconds per lane. [Rural tiles exit early](../../Native/EstuaryKit/UrbanFabric.swift#L84). | Widening a road cannot produce bends, turns, merges, busy flow or intercity movement. Build highway traffic outside the urban-only path. |
| [Renderer.collectTracks](../../Native/EstuaryKit/Renderer.swift#L265) | Timed tracks and surveyed traffic share instance batches. Vehicle poses carry model, paint seed, position, level, yaw, rise and braking. | Extract the pose consumer once. Sample each traffic source independently so a missing city timetable cannot suppress rural highway cars. |

Keep the existing **left-hand** convention initially. Outer exits go left. A right-driving region requires mirroring lane order, ramp branches, [signal positions](../../Native/EstuaryKit/TrafficJunctions.swift#L46), [stop bars](../../Native/Assets/World.metal#L1410) and local turns together. Reject mismatched terminals.

## From destinations to legal paths

1. Estimate origins and destinations per interchange catchment from [MetroScale](../../Native/EstuaryKit/MetroScale.swift#L9) density and jobs, neighbouring cities, confirmed airport approach roads and freight gates. Allocate each district once among reachable entrances by feeder travel time. Weight commuter trips toward job centres, airport trips toward passenger and service approaches, and trucks toward ports and industrial bypasses. Reserve through trips between regions even in rural terrain. These are visual demand weights. Flight playback seconds alone provide no local rush-hour clock.
2. Route between gateways by directed travel time plus turn and lane-change costs, with stable tie breaks. Each lane stores a logical ID, travel direction, level, 3D path by distance, speed profile, vehicle permissions and explicit successors. Only declared connections permit movement. An elevated crossing above a street has no turn or signal. A partial interchange may require the next exit. Check both outbound and return paths.
3. Work backward from the selected exit to find feasible lanes. Initially schedule trips already in a compatible lane. At a fork, continue on exactly one successor. Later, permit smooth lane changes only inside marked intervals with gaps in both lanes. When entry and exit are too close for a required weave, omit that movement or provide a parallel collector–distributor road with separated connections. Never slide across a painted gore.

## A seekable schedule for ramps

Use a repeating schedule aligned to the [60-second junction clock](../../Native/EstuaryKit/TrafficJunctions.swift#L8). For a first test, use a 120-second window with a candidate slot every three seconds in a busy lane. That gives 40 candidate movements. Reserving eight for an entrance leaves at most 32 through movements there. This is a synthetic load test. Derive actual occupancy from vehicle lengths, speeds and following gaps.

- **Entrance.** Reserve the downstream gap first. Fit an acceleration curve from the ramp to the merge, checking both leader and follower. Hold at the upstream queue if necessary. A lane addition needs no merge until the lane actually ends.
- **Exit.** Decelerate along the exit lane. Reserve queue space and a legal discharge time at the arterial before admitting the trip. A full ramp suppresses later departures at their origin. Record rejected demand. This first model will not reproduce dynamic spillback.
- **Street terminal.** Bind only to an explicitly surveyed surface junction. Turn paths must clear the opposing flow, pedestrian intervals and receiving lane, including the rear of a [15.8 m truck](../../Native/EstuaryKit/TrafficVehicle.swift#L9). The current signal phase alone cannot protect a turn. Initially use dedicated feeder lanes with no overlapping street timetable. For shared lanes, export occupied intervals from the existing bake and schedule around them, or defer that turn. Keep [airport curb loops](../../Native/EstuaryKit/Airports.swift#L1048) and airside operations independent.

Reserve whole trips in stable order, rolling back all slots on failure. Check wraparound conflicts, including earlier departures still travelling after a repeat. Store elapsed time along each path separately from the repeating launch clock. A ten-minute journey can have five generations on the same path at once.

## Streaming, rendering and acceptance

Publish one immutable schedule per bounded corridor with agreed entry and exit slots at regional boundaries. Clip only after scheduling. Neighbouring tiles share station, time, tangent, height, lane and trip identity at each cut. Assign each vehicle centre to one half-open tile, with overlapping path samples for its nose and tail. Filter density by trip identity after scheduling. Changing the camera, reloading a neighbour or reducing density must leave surviving poses unchanged.

Store the optional schedule alongside [Directory.traffic](../../Native/EstuaryKit/Scene.swift#L91), outside serialized keys. [Reset it per tile](../../Native/EstuaryKit/Cruise.swift#L189). Cull by path bounds before sampling. Derive height and pitch from the deck, including the lane's lateral offset on a bank. Start with modest banking because the existing pose lacks roll. Share the [1.25–4.3 km visibility range and twelve headlight pairs](../../Native/EstuaryKit/Renderer.swift#L289). Draw only the shared road footprint in [FlightCity](../../Native/EstuaryKit/FlightCity.swift#L293). [EstuaryFlight](../../Native/EstuaryKit/EstuaryFlight.swift#L4) should remain independent of detailed traffic.

Extend [RoadTrafficTests](../../Native/Tests/RoadTrafficTests.swift) with a separate highway fixture. Verify legal successors, zero overlapping swept vehicle envelopes on shared levels, no cross-deck turns, and complete trip counts through every merge and split. Replay backward, across the repeat, and with reversed tile load order. Compare IDs and poses at every seam. Profile bake time, sampled and drawn vehicles, frame time and CPU timetable bytes separately. [Cruise statistics](../../Native/EstuaryKit/Cruise.swift#L538) count Metal buffer lengths and will miss Swift timetable arrays. With highways disabled, retain existing routes, street poses and render output.
