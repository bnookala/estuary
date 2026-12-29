# Original Window Seat airport audit

> **Historical baseline.** This page records the earlier integration blockers. See the [current implementation and repeatable fleet evaluation](WindowSeatAirportOperations.md) for the operating version and the current test matrix.

**Decision — hold integration.** Estuary can find a named route for each tested stand and runway end. Its schedule moves generic aircraft. Window Seat cannot request those routes or preserve the clearances, and placing full-size aircraft on the tracks produces real mesh intersections in the offline test. Keep generated aircraft traffic illustrative until the two engines share an operational interface.

This audit covers Estuary `ee7c8bd` and Window Seat `cb453dd`. Both Window Seat Xcode projects pin Estuary `e0b799c`, which predates [AirportNetwork](../Native/EstuaryKit/AirportNetwork.swift). Paths beginning with `Apple/`, `data/` and `models/` below are in Window Seat. Results describe game geometry and simulated motion. No live flights or real airport procedures were evaluated.

## Design for a mixed fleet

Use the **777-9 with extended tips** as the upper design target for broadly served airports. Give larger sites a dedicated widebody apron with a continuous heavy-capable path to the active runway system. Preserve closer gate spacing on the other piers. Let regional sites declare the aircraft they can actually accept. A route planner must refuse an incompatible aircraft before reserving a gate.

| Measured 777-9 property | Layout consequence |
|---|---|
| 71.892 m unfolded span, 76.559 m mesh length, 19.53 m high | Use at least the larger of the mesh and catalogue dimensions. Catalogue length is 76.73 m. The 65.024 m folded span is only a geometry experiment. Native `Wing.swift` leaves the tips extended. |
| Reference 35.296 m aft of nose, nose gear at 5.89 m, main gear at 38.22 m | Place the stop from the nose and the towbar from the axle. A fixed centre stop puts the nose 11.63 m beyond the painted hold along the fuselage. |
| 32.33 m between gear stations, 42° nose steering, steerable mains | A simple single-track model gives a 35.91 m rear-axle turn radius at full lock. Native steering uses a shorter 29.41 m lever. Use the real rig for a swept turn including tail and outer wing. |
| Painted front left door (L1) 6.76 m aft, sill about 4.93 m high | Provide a movable bridge and a typed docking target. Recheck other types independently. The 747’s L1 is 9.50 m aft and its main wheel track is slightly wider. |

**Starting dimensions for the generator.** With a 4 m study margin, a dedicated straight bay needs about 80 m across, and a perpendicular passing 777-9 needs roughly 117 m from the parked nose to the through centreline. Parallel, abeam unfolded 777-9s need about 76 m centre spacing for a single 4 m gap. At a square approach to a stop line, allow at least 39.3 m between the reference and the line. Project the hull onto the bar normal at other angles. These are layout calculations for the simulation, with the existing [clearance test](../Native/Tests/AirportNetworkTests.swift) as the margin reference. They exclude extra room needed for equipment, curved paths, wing flex and structures.

### Dedicated aprons and flexible stands

In **168 layouts** the widest contact bay measured 60.088 m between side stripes. Across 8,130 gates, try one nose-aligned 777-9 at a time. Require a 4 m separating-axis gap to all other occupied contact gates and to every straight through-lane sweep in both directions. With A320neos as neighbours and passing traffic, 4,014 positions in 124 layouts pass this space check. With other 777-9s, only 152 positions in 52 layouts pass. These positions still need new markings and a complete operational check. Each position was evaluated independently.

The **Heavy apron** view tests a different proposition on 30 scheduled fields. Choose two parallel or nearly parallel stands 80–165 m apart on one apron face. Keep the intermediate stand available for small aircraft only when the heavy pair is inactive. Check both parked 777-9s against occupied A320neo stands, then sweep one moving 777-9 at a time along its assigned arrival and departure segments with the other parked. Mark extra stands to close and check nearby lanes for passing A320neos. The study prefers fewer conflicts and displacements. It tests straight segments, excluding turn arcs, lead-ins, bridges and pushback.

| Outcome | Samples | Design action |
|---|---:|---|
| Pair clears this limited screen | 15 | Prototype the flexible apron first at Piers, Delta or Orchard. Validate every bend and service route before enabling it. |
| Smaller through traffic also needs restrictions | 4 | At Crescent and Boulevard, reserve a separate bypass or move the through lane away from parked tails. |
| Heavy route passes too close to the other heavy, plus through-traffic restrictions | 8 | At Bay arc, Fan, Midfield and Starfish, move the taxilane or create a deeper outer apron. Midfield 1848 pairs gates 1 and 3, holds 2 empty and still conflicts at F. |
| No pair fits the search | 3 | Both Three wheels layouts and Regional 1848 can retain smaller stands or use a physically separate apron. |

Gate numbers are one-based contact ordinals for each surveyed layout. They do not persist across regeneration. The comparison starts with a hypothetical A320neo at every contact. The assigned heavy paths use the first active arrival runway and the last active departure runway. Restrict other traffic to verified routes. A layout that clears these paths can still fail the more demanding all-lane test above.

## Blocking findings

### 1. The applications have no shared airport operations interface

- `Apple/Native/CruiseScenery.swift` loads rendered scenery and elevation. `Cruise.swift` produces an airborne cruise sample. `Flight.swift` and `Renderer.swift` bypass the mapped-airport pass in this mode. The public [Cruise API](../Native/EstuaryKit/Cruise.swift) offers streets and terrain, with no airport descriptor or clearance service. Changing the dependency pin alone cannot fix this.
- Scheduled flights read `World/Airports.bin` through `Apple/Native/Airports.swift`. The offline `export-airports.cjs` picks paths for a 787-9 with seed 9927 and serializes one push, departure and arrival. The richer browser graph, ramp crew and stand constraints are absent. Keep scheduled geographic scenery separate from fictional Cruise sites.
- [Airports.swift](../Native/EstuaryKit/Airports.swift) emits parked jets, animated aircraft and service loops. [AirportTraffic.swift](../Native/EstuaryKit/AirportTraffic.swift) exports poses, clock, colour and scale for the generic airliner. Native `ApronTraffic` separately samples copies of the current flight at time offsets. `Renderer.swift` draws all such apron jets as a frozen A320neo with a 17.3 m anchor. Suppress both sets of placeholder traffic when the host supplies actors. Of 1,647 parked placeholders before scheduled stands are vacated, 157 have no matching surveyed nose within 2 m. Give each an explicit stand or decoration ID.

### 2. The native path reader loses every stop

The [native probe](../tools/airport-audit/Probe.swift) loaded Window Seat’s own SFO record (28R, G10, 399 outbound points). It then replayed 162 Estuary turnarounds on each of 14 variants through the original Swift `GroundPath`, `Motion`, main-gear steering and takeoff code. The adapter passes east, north, travel heading and speed limit. It includes moving line-up in outbound taxi, reverses travel heading during push and retains all repeated points.

All 2,268 replays reached all three endpoints within 0.001 m. **All lost the queue and hold-short dwell.** Per fleet variant, 573 seconds of queue time and 3,506.5 seconds of holds became zero. The reader integrates duration from distance and floors interior speed limits at 0.4 m/s. Estuary holds for 12–87.5 seconds and moves 105.43 m during 33.5 seconds of line-up. The native flight has a separate 16-second start and seven-second stationary line-up. Give the controller explicit stop and release events on one clock.

Every sampled Estuary takeoff lasts 48 seconds, covers 1,728 m and reaches 72 m/s. The native roll takes 33.8–40.0 seconds, covers 1,249–1,750 m and reaches 75.7–89.6 m/s before any length cap. Thirteen variants request rotation above 72 m/s. The native 777-9 needs 1,673 m in 39.1 seconds. All sampled departures have at least 2,327 m available. Keep aircraft performance authoritative for touchdown, braking, exit selection and the departure slot. Reject a short runway instead of compressing the roll.

### 3. Aircraft conflict despite separate reference points

**Reproduce the wing strike.** Select Midfield, seed 1848. At cycle time 1,558.5 seconds, zero-based flight 4 is in pushback and flight 3 is taxiing out. Both noses face west. Their reference points are (223, −589) and (224.898, −650) in local metres. Substitute two neutral full-size 777-9s at equal deck height. On the plane z = −619.5, triangle 110 of `Aileron01_R` intersects triangle 2368 of `WingBox_L` near (235.613, 6.948, −619.500). The [triangle test](../tools/airport-audit/intersection.py) also found intersections in the lower-detail meshes. Across both resolutions the 777-9, 747-8 and A350 intersect at the sampled instant. All three 747-400 variants and the 777-300ER intersect at 1,558.7 seconds using interpolated poses.

A 10 Hz planar screen evaluated 310 overlapping ground intervals and 196 ordered type combinations per interval. Seven flight pairs produced 347 flagged substitutions across 91 ordered combinations, including 316 mixed-type cases. Only the Midfield slice above received direct triangle checks. Hull overlap elsewhere is a warning. The current 56 m ground reference spacing cannot represent the fleet.

Runway masks protect the scheduled reference points. We found 272 taxi crossings of other runway centrelines, 152 on strips in use, without individually consumable crossing clearances. During another flight’s explicit runway reservation, eight A320neo and 17 777-9 trajectories extended inside the 75 m protected offset. At Fan 1848, 1,453 seconds, flight 5’s reference was 83.26 m from 09R while its 777-9 tail reached 42.00 m as flight 2 began line-up. None of these flags coincided with another landing or takeoff roll. Reserve the complete moving envelope until the tail clears.

### 4. Navigation reaches the runway but misses the ends of manoeuvres

All 61,004 stand-to-runway-end choices in the 168-layout survey had named paths and reciprocal return paths. All 7,860 per-site taxiway names and 852 runway ends had location boards. Each of 4,917 holding markings had a matching runway panel within 55 m. In 44 offshore layouts, no sampled ground reference fell outside both land and bridge footprints. This does not verify every wheel, the cockpit view or the support height of a bridge.

The 324 scheduled paths in the smaller sample contain 1,605 named changes. Of 769 with absolute turn sine above 0.5, only 135 had an approach-facing arrow with both names and the correct side within 120 m ahead and 40 m laterally. [AirportSigns.swift](../Native/EstuaryKit/AirportSigns.swift) builds direction panels only along stored A-to-B lanes. All 351 reverse approaches lacked a matching arrow. At Bay arc 1847, flight 3 turns right from F onto A3 at (894, −420). Match boards to both directed approaches and expose the same decision to the controller. Lighting and magnetic labels are visual aids. The audit did not test night readability or cockpit visibility.

Of 9,748 contact-gate and runway-end choices, 290 require push direction changes above 120°, including 258 above 175°. Eight reciprocal arrival choices need a near reversal. The actual schedules contain three 180° turns on a straight push line, at Crescent 1847 gate 17, Bay arc 1847 gate 24 and Boulevard 1848 gate 79. Include the stand lead-in and tug release in the turn search. Returning no route is preferable to pivoting in place.

### 5. Marshalling needs an interlock and service paths

Estuary’s [gate builder](../Native/EstuaryKit/Airports.swift) places a fixed bridge drum 4.7 times the visual scale aft of the nose, 2.1 times the scale to port. For all 747 variants, the painted L1 centre lies beyond the drum’s 2.3 m fore-aft radius at every sampled gate. Window Seat’s browser bridge targets lie 0.42–3.85 m forward and 0.265–0.610 m below the estimated L1 sills across the fleet. These measurements compare painted-door UVs with target metadata. They do not establish a visible gap or a physical socket.

The [crew probe](../tools/airport-audit/crew.mjs) calls the actual browser `data/maps/ops.js` own-aircraft step, `terminal.js` bridge and `ramp.js` equipment helpers. It supplies the missing stand, hub, phase changes and clock. For arrivals it aligns each nose with the stop. For departures it initializes at the original Estuary pose, holds initial steering neutral and maps the last six stationary pushback seconds to the browser’s detach phase. In 2,268 isolated trials the helpers placed a marshaller and two walkers, extended a bridge and detached a tug. Two problems remain.

- The marshaller starts 11 m beyond the nose with only 5 m to the nominal wall. At 10.4 seconds after arrival they have walked past the wall plane in every trial. This tests the design plane, without assuming a solid wall at every gate. Route staff to a refuge and make a stop signal halt the aircraft.
- The web solver’s 5.49 m bar reaches its 72° yaw limit on 161 of 162 pushbacks for each widebody, four for the A320neo and eight for each other narrowbody. Check articulation continuously. Do not release taxi until tug, bar and walkers have cleared the aircraft path.

The native Xcode project references five of the 12 ground GLBs examined. They are the tractor, standard pushback tug, belt, loaded dolly and catering truck. Bus, stairs, cart, heavy tug, empty dolly, GPU and loader are missing from that set. The native tug uses a fixed 7.6 m offset ahead of the nose gear before separating. Browser helpers animate in response to phases. Neither supplies Estuary with authoritative stop, alignment, docking or release signals.

## Fleet measurements

Counts cover 1,682 contacts in the 30-field sample. **Adjacent** counts gates whose parked outline intersects another same-type parked outline. **Lane** counts gates whose parked outline intersects the same type sweeping a straight through segment in either direction. **Hold** is signed nose displacement along the aircraft at the bar in metres, positive past it. **Steer** counts runs reaching a demand above 42° during push, outbound and inbound taxi respectively out of 162 retimed paths per model. The probe samples the native one-second heading formula at 10 Hz. **Pairs** counts same-type moving or parked overlaps in the 310 concurrent intervals on the original schedule.

| Window Seat ID | Span m | Adjacent | Lane | Hold m | Steer, push / out / in | Pairs |
|---|---:|---:|---:|---:|---:|---:|
| b38m | 36.01 | 0 | 16 | -5.51 | 161 / 153 / 32 | 0 |
| a20n | 35.89 | 0 | 4 | -6.38 | 161 / 151 / 2 | 0 |
| a21n | 35.89 | 0 | 22 | -3.19 | 162 / 156 / 81 | 0 |
| b77w | 64.89 | 712 | 1010 | +10.31 | 162 / 162 / 162 | 6 |
| b779 | 71.89 | 1240 | 1302 | +11.63 | 162 / 162 / 162 | 7 |
| b789 | 60.21 | 360 | 734 | +5.23 | 162 / 162 / 162 | 0 |
| b789rr | 60.21 | 360 | 734 | +5.23 | 162 / 162 / 162 | 0 |
| a359 | 64.84 | 712 | 930 | +7.06 | 162 / 162 / 162 | 2 |
| a223 | 35.19 | 0 | 4 | -5.86 | 162 / 154 / 42 | 0 |
| b744 | 64.53 | 708 | 956 | +8.84 | 162 / 162 / 162 | 3 |
| b744pw | 64.53 | 708 | 956 | +8.84 | 162 / 162 / 162 | 3 |
| b744rr | 64.53 | 708 | 956 | +8.84 | 162 / 162 / 162 | 3 |
| b748 | 68.49 | 1160 | 1270 | +11.41 | 162 / 162 / 162 | 7 |
| a343 | 60.39 | 364 | 792 | +5.63 | 162 / 162 / 162 | 0 |

All four narrowbody variants fit between the painted sides of 1,658 gates. At Bay arc gate 33 the A321neo passes the width check but its projected outline overlaps a passing A321neo by 0.49 m in both seeds. None of the ten widebody variants fits the widest painted bay. The stripe spacing is a visual comparator. Actual clearance depends on the surrounding geometry. Six browser stand-size preferences are smaller than their models’ actual extended half-spans.

## Required handoff and acceptance tests

1. **Expose a versioned airport description.** Estuary should supply stable airport, stand, lane, hold, sign, bridge, runway and service IDs, world transform, surface height and normal, usable pavement, obstacles, direction restrictions and route queries. Generate geometry and signs from these records. Today the graph derives semantics from surface colours and line widths. The host must never have to interpret paint or recover IDs from a mesh.
2. **Agree on coordinates.** In metres, compute the world point from tile origin plus `plan.world(point)`, then flip south to north for Window Seat. Heading in degrees is `wrap360(90 + (plan.yaw + localYaw) * 180 / π)`. Use magnetic variation for labels only. A model vertex has axes aft, up, port. The aircraft reference sits behind the nose by 46% of nominal length. A reverse path carries travel heading because the native reader adds 180°. Return actual deck contact height, including on [taxi bridges](../Native/EstuaryKit/AirportTaxiBridges.swift). Never assume the terrain below the bridge is the wheel surface.
3. **Give Window Seat one traffic clock.** Reserve compatible gates, optional blocked neighbours, directed taxi segments, service lanes, conflict areas, crossings and runway slots. The controller must be able to request, hold, release, cancel and replan. Feed back actual wheel distance, steering, main gear, fold state, tug joints and bridge extension. Keep visual detail changes independent of reservations. Test a blocked crossing, queue reorder, missed approach, short runway, pause, time seek and tile reload. No duplicate actors or disappearing reservations.
4. **Prove the whole turnaround.** On a main pier, a crossing field and an offshore field, run an A320neo, 777-9 and mixed traffic from approach to runway exit, taxi, marshaller stop, chocks, door docking, service, bridge retraction, tug attachment, push, crew release, taxi, hold, line-up and departure. Require correct steering, wheel contact, full moving clearance and agreement between route and signs. Test a 747 door separately. Fail closed when a stand, route or slot cannot be offered.

## Reproduction

To reproduce this historical study use Estuary audit revision `4be76bf` with Window Seat `cb453dd` on macOS with Xcode, Python 3.9+ and Node 20+. The runner executes its fleet generator and browser helpers, reads its GLBs and compiles its private path types into a scratch executable. It leaves both applications unchanged.

```sh
tools/airport-audit/run.sh /absolute/path/to/window-seat
open .native/window-seat-audit/audit.html
```

The [runner](../tools/airport-audit/run.sh) writes the interactive study, source revisions, `summary.json`, full-precision survey rows, per-gate and zone results, gear and docking measurements, native timings, crew tests and reproducible mesh witnesses. Successful execution means the measurements ran. Inspect the findings before accepting a layout.

The 168 topology fixtures match the seed and crossing cases in [AirportNetworkTests](../Native/Tests/AirportNetworkTests.swift), normalized to the local frame. The separate 30-field sample uses the 15 default families with seeds 1847 and 1848 and opposing flows. The sets can overlap. The survey uses neutral meshes, rigid poses and idealized deck heights. It excludes continuous animated collision detection, arbitrary winds and closures, full building and equipment sweeps, load-bearing wheel checks, rendered cockpit legibility, device performance and live integration. All proposed layouts are diagnostics only.
