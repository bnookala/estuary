# Intercity highways for EstuaryKit

**Give the region a through route, then give the city a few good ways to reach it.** Plan a divided, controlled-access network alongside the existing town roads. Run it past employment centres, keep the busiest blocks intact, and connect airports and freight yards through their public approaches. Carry the highway above or below the street grid in long stretches. Most streets should cross without an exit.

This feasibility study uses EstuaryKit at `be1f67b`. It includes a [replayable survey](Survey.md) and [interactive interchange diagrams](Movements.html). The map below is a design example. The generator is unchanged.

[Real cities](Precedents.md) · [Interchange selection](Interchanges.md) · [Elevated roads and cuts](Structures.md) · [Traffic](Traffic.md) · [Integration](#keep-the-integration-small) · [Effort](#delivery-estimate-and-decision-points)

![A fictional coastal metropolis with a through trunk, inland bypass and four access points](CoastalCity.svg)

| Site | Decision in this city | What would change the decision |
| --- | --- | --- |
| **1 and 6** | Use three-way freeway junctions to take through traffic around the city. Keep the coastal trunk continuous. | Build the second route only if distinct inland demand or through-trip savings justify both junctions. A single trunk and an airport exit may be enough. |
| **2** | A diamond serves the airport distributor. Vehicles from the east can take 6 → 2 without entering downtown. | For a major remote airport, compare a separate spur with a directional T. End it upstream of the terminal fork. Preserve an existing island bridge. |
| **3** | An arterial reaches the second employment centre. It gives the bypass a local purpose. | Drop the exit if an existing feeder already serves those jobs or if queues would back into the previous merge. |
| **4** | Bring the trunk past the edge of the core in a cut. Carry the grid overhead. Give an arterial access to offices and shops. | Use a split diamond on paired streets if two closely spaced ramp junctions cannot fit. Where the ground is too low, carry the highway above the grid. |
| **5** | Rise onto a viaduct on the approach to the harbour. Take trucks to the inland freight gate. | Remove the freight exit if a yard or wharf never materializes. Leave navigation, rail and loading roads clear. |

The airport trip borrows from [I‑280 → I‑380 → US 101 → SFO](https://www.flysfo.com/passengers/parking/international-hourly/from-280). A transfer between highways and a local exit have different traffic rules. The cross streets over the cut borrow from [Chicago’s Eisenhower corridor](https://idot.illinois.gov/content/dam/soi/en/web/idot/documents/idot-projects/district-1/i-290-eisenhower/appendix_e1.pdf#page=32). The outer arc and freight approach borrow from London, Tokyo and Rotterdam. [Nine real metropolitan examples](Precedents.md) explain which details to adopt, when to avoid them and how constrained districts in Hong Kong and Amsterdam change the answer.

[Explore the interchange movements](Movements.html) in a local browser. Select a trip, switch the driving side and compare a diamond with a three-way highway junction. The paths are schematics for reviewing required turns.

## Two findings that change the design

1. **Widening alone would miss most city pairs within the survey area.** Only **11 of 51** qualifying pairs had a chain of current border passes connecting their core tiles within the two planning regions. In 22 pairs at least one core tile had no incident pass. [WatershedRoutes](../../Native/EstuaryKit/WatershedRoutes.swift#L13) requires towns on both sides. A long-distance route needs to be able to cross a tile with no town, sometimes for several tiles in succession.
2. **Separate bridges at individual blocks are a poor default.** Fifteen 8 km lines through five fully generated city layouts encountered **48–106 street crossings per line** in plan. For an illustrative 8 m elevation change at 4%, even a straight climb followed by a descent needs 400 m before allowing for vertical curves. Keep a continuous level past closely spaced crossings, then return to ground where the grid opens up.

[Survey method, crossing plot and replay](Survey.md) distinguish a border promise from a road, and a projected intersection from a clearance conflict. No new highway has been built or timed.

## What the generator should decide

### 1. Separate route identity, access and size

A numbered route can continue along an urban boulevard, as [US 101 does on Van Ness](https://www.sfmta.com/projects/van-ness-bus-rapid-transit). Store a stable corridor ID and optional route designation across several sections. Each section owns its access policy, lane count, speed profile, shoulder and median geometry. At a planned end, shed speed and lanes, provide queue storage and connect to an actual distributor. Never terminate a freeway at a tile border.

| Proposed section | Starting cross section | Access |
| --- | --- | --- |
| Rural intercity road or approach to a smaller centre | One lane each way, divided where justified | Current regional roads and at-grade junctions remain useful |
| Intercity freeway | Two lanes each way, divided | Ramps only. Keep space for an extra lane on the urban approach |
| Urban trunk | Two or three through lanes each way, plus short auxiliary lanes or a separate collector road | Service interchanges at selected arterials, directional transfers where highways meet |
| Major airport or port spur | One or two lanes per direction sized to the arrival and return flows | End access control at the public distributor, before curb loops or security gates |

For a first **simulation envelope**, two 3.5 m lanes, a 1 m inner shoulder and 2.5 m outer shoulder per side plus a 3 m median take 24 m. A third lane each way takes it to 31 m. Reserve more for parapets, columns, walls, drainage, verges, earthworks and ramps. Measure each from its actual geometry. The existing [RoadForm.expressway](../../Native/EstuaryKit/Layout.swift#L77) is 24 m wide with speed metadata of 120. [Settlements.generate](../../Native/EstuaryKit/Settlements.swift#L1544) uses it on fixed-tour links. [Procedural corridor construction](../../Native/EstuaryKit/Settlements.swift#L1469) connects town gates, and [flat portions can become avenues](../../Native/EstuaryKit/Settlements.swift#L1168). The [current paint](../../Native/Assets/World.metal#L1454) assumes fixed stripe offsets. Reuse the visual palette but derive lane boundaries and ramp markings from the accepted cross section.

### 2. Choose destinations before drawing roads

Use the existing 163.84 km [MetroScale](../../Native/EstuaryKit/MetroScale.swift#L6) regions for demand and the 32.768 km [CruiseColumn](../../Native/EstuaryKit/Cruise.swift#L10) tiles for streaming. Read [SettlementAtlas](../../Native/EstuaryKit/SettlementAtlas.swift#L104) and [RegionalGrowth](../../Native/EstuaryKit/RegionalGrowth.swift#L12) without changing their seed streams. Use hubs, jobs, housing density, town population and historical links as evidence. Check each historical link for water, development and buildable width before following it.

* Give every major centre candidate gateways on a few outer arterials. Start around the edge of its employment catchment. Compare a tangent route with a short radial ending on a boulevard. Penalize taking the busiest blocks, civic sites and complete local streets. Reward **time saved getting to and from** the jobs.
* Connect neighbouring high-demand regions first. Compare a direct trunk, a detour along a river terrace or existing transport corridor, and a bypass of established settlements. Allow shared trunks between overlapping trips. Try an orbital arc when two radial approaches and a secondary centre generate enough cross-town travel. Close the ring only if the last arc earns its cost.
* Search a bounded neighbourhood beyond an empty region for a viable second city. Permit a dry rural crossing without local access. Leave isolated or low-demand regions on ordinary roads if the only route requires exceptional bridges, tunnels or destruction of a town.
* Treat an airport bid as provisional. [CruiseColumn](../../Native/EstuaryKit/Cruise.swift#L138) can omit an airfield. Use industrial and coastal potential to leave room for a freight branch. Commit the branch only after [RegionalRail](../../Native/EstuaryKit/RegionalRail.swift#L436) establishes a usable yard or wharf. Neither a coastline nor a named city profile warrants an exit.

### 3. Compare the whole trip

Build a small graph of district gateways, existing regional routes and proposed corridors. For each pair estimate trips from origin population and destination jobs, passengers or freight, with demand falling as travel time grows. Include return trips and trips passing through. Assign each origin once across competing exits. Compare the best current trip against each proposal, including travel to the ramp, merge delay, trunk, transfers and the final street leg. Report newly connected pairs separately so a missing baseline never creates infinite savings.

Rank feasible plans by **weighted minutes saved per unit of construction cost**. Calibrate budget and minimum benefit on a held-out seed set. Use ground length, difficult work and tall support penalties from [RoutePlanner](../../Native/EstuaryKit/RoutePlanner.swift#L113) as starting prices. Add each ramp, displaced plot, severed walking route and structure change. Reject candidates that break existing access, clearance, water or airport constraints before scoring. Reassign trips after each accepted link so a second parallel route only earns its *additional* benefit.

For example, if a bypass saves 6 minutes on 500 through trips but costs 3 extra minutes on 200 local trips, its net gain is 2,400 trip-minutes per model period. Compare that with a shorter spur on the same basis. Check passenger and freight access separately so a single large commuter flow cannot disguise an unusable port gate. The figures are synthetic test inputs.

### 4. Fit the highway and the city together

Use a coarse least-cost search across world terrain with an incoming heading, turn costs and explicit crossing windows. Refine promising paths to smooth curves and paired decks. Compare structure choices over runs of blocks. Avoid sharp bends at merges and choose the order of stacked roads before solving the ramps. Reserve the large highway transfers first. Select local exits second. Provide a surface-road network on both sides of the route even where there is no access.

[Interchange selection](Interchanges.md) maps the supplied diagrams to demand, movement tables, footprint constraints, acceleration lengths and failure cases. [Structures](Structures.md) covers the grade solver, elevated decks, excavation, water, rail, airports and how both renderers would show them. [Traffic](Traffic.md) covers directed lanes, turning, gap reservations, queue storage and continuous cross-tile trips.

Do the first pass against the city's unmodified growth forecast. A later infill pass may favour offices near a reachable interchange or logistics lots along a freight distributor, while keeping homes away from ramp noses. Keep this local and bounded. Recomputing the original settlement bids from the new road would move the destinations used to select it.

## Keep the integration small

### Ownership and streaming

The high-risk dependency is publishing the **same continuous route** in two different generation paths. Detailed Cruise can revise its town survey and move an airport approach. [FlightStream](../../Native/EstuaryKit/FlightStream.swift#L171) builds its own cheaper [FlightCity](../../Native/EstuaryKit/FlightCity.swift#L76) representation. A worker must be able to compute its tile without waiting for a neighbour or asking which direction the camera is travelling.

1. **Propose immutable regional corridors.** For a pair of cities, use their sorted region keys, world seed and policy version to choose one owner, candidate set and random stream. Limit each bid's geographical reach. Each tile enumerates the same bounded set of owners whose footprints can intersect it, including junction approaches. Resolve competing bids by stable priority against the original proposals, without recursively waiting for a neighbour's decision. Reserve a common transfer if two winners share a corridor.
2. **Agree on the whole mainline before clipping.** Preflight from gateway to gateway against shared terrain, water, known town envelopes including alternatives, airfield exclusions and existing transport commitments. Publish stations, level, tangent, grade, crossfall, width, median, lane IDs and structure type at each boundary. A stable corridor ID and distance along it also anchor markings, signs, piers and vehicles. Use world doubles and convert to local coordinates after clipping. Keep complex junctions off seams initially.
3. **Protect the accepted route.** Critical roads, rail, runway access and original pass obligations must survive. Reserve the mainline before optional infill. Let later detailed work choose only within preflighted envelopes. A failed optional exit can disappear as a whole, including its signs and scheduled trips. A tile retry cannot move half a trunk or strand an off-ramp. A hard conflict discovered after commitment is a validation failure for the corridor. Keep automatic generation disabled until agreement can be demonstrated without full neighbouring tile bakes.
4. **Make both renderers consume the same footprint.** The shared result must say which junctions exist. If a detailed-only freight spur depends on information unavailable to Flight, keep it out of the shared highway layer until its gate survey can run independently. Cache small plans by seed, policy and owner. Eviction may cost time but cannot change the result. No unbounded search or new global mutable world state.

A practical first implementation can precompute and replay one approved, finite corridor in the test harness. This isolates lane and structure work from the unsolved cost of proving an arbitrary long route. Expand to arbitrary seeds only after measuring how much shared corridor planning costs without the detailed city bake.

### Where code would change

Use internal, flat files such as `HighwayPlan.swift`, `HighwayStructures.swift` and `HighwayLanes.swift` in `Native/EstuaryKit/`. The [Mac build](../../tools/build-mac.sh#L12), [Apple checks](../../tools/check-apple.sh#L13) and [world sweeps](../../tools/sweep-worlds.sh#L10) already compile that directory with a nonrecursive glob. This avoids touching package or tool manifests. The names describe proposals. No runtime API is added by this study.

| Owner | Smallest useful integration | Boundary to protect |
| --- | --- | --- |
| Regional planner and [CruiseBake](../../Native/EstuaryKit/Cruise.swift#L256) | A disabled-by-default option selects a pure corridor plan. Pass a read-only tile slice into the bake. | Keep the baseline generator, random streams, fixed tour, serialized assets and public defaults unchanged. |
| [Settlements.corridor](../../Native/EstuaryKit/Settlements.swift#L1469) and [RegionalRail](../../Native/EstuaryKit/RegionalRail.swift#L95) | Protect existing town sites and mandatory road and rail paths. Resolve final spans after rail and before fringe growth. Export the actual airport and goods access points. | A town-free tile must still carry a highway. Keep it outside the town road list. [RouteContinuity](../../Native/EstuaryKit/RouteContinuity.swift#L14) requires that list to be empty in an empty town tile. |
| [UrbanFabric](../../Native/EstuaryKit/UrbanFabric.swift#L138) and [StreetNetworkMap](../../Native/EstuaryKit/StreetNetworkMap.swift#L69) | Add separate queries for occupied foundations, allowable street crossings and reserved ramp terminals. Preserve them through street refinement and parceling. | One blanket blocked-ground mask would sever streets under a viaduct. Only surface terminals enter the existing bidirectional graph. Keep `streetRoute` compatible. |
| Highway lanes and [RoadTraffic](../../Native/EstuaryKit/RoadTraffic.swift#L76) | A parallel directed graph and seekable timetable feed the existing vehicle renderer. Connect both graphs only at approved terminals. | Current street scheduling follows straight left-hand runs. Keep the same driving side across the world. Mirror test templates separately. |
| [Landscape](../../Native/EstuaryKit/Landscape.swift#L603), [FarCity](../../Native/EstuaryKit/FarCity.swift#L37) and Flight | Emit continuous decks and barriers, then add terrain cuts separately. Share projected ribbons, major ramps and water spans at distance. | A lowered road can be hidden by terrain. A bridge painted into a city texture can be hidden by water. Test both from an aircraft as well as close up. |
| [WorldValidation](../../Native/EstuaryKit/WorldValidation.swift#L21) | Add a separate highway report keyed by corridor, station, crossing and movement. | Preserve today's grade, frontage, water and connectivity checks. Never relax existing checks to admit an optional route. |

**Parallel work checked.** Relative to this study's base, the public-edges branch at `b51a4be` changes `Landscape.write`, `InlandWater.emit`, `World.metal`, shoreline and planting code. It introduces `Landscape.waterPlane`, which can help test a proposed cut below dry ground where `waterLevel` returns nil. Check the sea datum as well. Give the first viaduct an independent mesh emitter. Reconcile terrain, water and material changes with the then-current branch before adding cuts. Avoid duplicating stage interpolation or claiming a new shader material number until that review. This study adds only files in `research/Highways/`.

## Delivery estimate and decision points

These are rough engineering estimates for one developer familiar with the kit, including tests and visual review. They assume procedural Cruise first, shared Flight representation, one driving side, existing vehicle assets and deterministic scheduled traffic. They exclude a live traffic simulator, submerged tunnels, a full multinational sign library and every junction family in the images.

| Increment | Effort | Gate before expanding |
| --- | ---: | --- |
| Regional proposals and debug maps | 1–2 weeks | Show two-city demand, competing corridors, a rural through tile, rejection reasons and identical decisions in reverse load order. No output changes with the option off. |
| First visible corridor | 2–4 weeks | A fixed two-tile pilot with two carriageways, a viaduct, local streets below, a working diamond, correct lane paths and views from both renderers. |
| Freeway transfers and traffic | 3–5 weeks | A directional T and continuous scheduled trips through the airport approach, a merge, a seam, a transfer and an exit. Test the reverse trip and intentional missing movements. |
| Generalize to ordinary seeds | 3–6 weeks | Bounded preflight, stable optional spurs, continuity after retries and eviction, protected rail and airport paths, acceptable streaming and memory costs. |
| True recessed roads | 2–4 weeks | Dry five-block cut, intact cross streets, terrain and water continuity, a rejected wet variant, and convincing near and distant views. |

That puts a first visible pilot at **3–6 developer-weeks** and this limited end-to-end scope at **11–21 developer-weeks** if the stages run sequentially. The largest unknowns are the cost of a shared preflight and terrain changes for cuts. Re-estimate after the first two stages. A four-leg stack, turbine or diverging diamond should be priced after the simpler movement and clearance tests pass.

**Acceptance before enabling by default.** Compare the disabled path against the same seeds on the baseline. Replay both study pairs and the five core tiles. Add empty land, estuary, hillside, port, reclaimed airport, rail conflict and four-tile-corner fixtures. Test every promised movement both ways where allowed, zero unintended joins or physical overlaps, continued local access and no new failed tile publications. Inspect the results by day and night at street, approach and cruise heights. Run fresh [world sweeps](../../tools/sweep-worlds.sh) and [flight benchmarks](../../tools/flight-bench.sh). Compare median and tail bake time, peak temporary and retained memory, draw counts and frame time on Mac and target mobile hardware. No performance or feasibility result for the proposed renderer is implied by the baseline survey.
