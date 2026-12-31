# Fitting highways above and below a city

**Start with an elevated urban segment and local streets at their existing levels.** It exercises real grade separation without moving the terrain. Reserve a second, dry site for a recessed prototype. An open cut is a separate terrain feature. Lowering the asphalt alone would bury the road.

This is an implementation proposal for EstuaryKit at `be1f67b`. Dimensions in worked examples are simulation parameters. Existing values below come from the code.

## Choose a profile for a whole reach

| Site evidence | Preferred treatment | Reject or move the route when |
| --- | --- | --- |
| Unbuilt outskirts with occasional collectors | Follow the terrain. Carry a selected collector over the highway or take it underneath where the valley permits. | The collector cannot reach its first existing junction within grade, or the diversion isolates a neighbourhood. |
| Low urban plain, riverbank, port approaches or frequent crossings | Keep both carriageways up on a continuous viaduct across several blocks. Put columns in mapped gaps, preferably on a median or unused verge. | Columns occupy through lanes, walkways, rail or landing sites, or the upper envelope intersects an airport approach. |
| Dry upland, dense cross streets and a long clear strip | Recess both carriageways between retaining walls. Span the opening with ordinary streets at street grade. Use short lids where an important square or walking route needs continuity. | The excavation reaches water, the walls intrude into foundations, or the approaches run into another crossing. |
| Ridge, confined shoreline or active shipping channel | Compare a contour bypass, a bridge with protected approaches and, later, a tunnel with explicit portals. | A span requires a pier in a vessel path or a hidden section lacks valid portals. Prefer the bypass in the first release. |

Score the full approach, crossing and recovery together. Penalize changes of structure, length of exposed wall, displaced frontage and additional walking distance. Compare a continuous structure with individual overpasses when crossings lie one block apart. A crossing need not have ramps.

## Solve the ramps with the decks

[RoutePlanner.profile](../../Native/EstuaryKit/RoutePlanner.swift#L129) already resamples paths at up to 22 m spacing, propagates grade limits in both directions, checks water between samples and can accept a minimum elevation. It allows up to 7% for roads and 3% for rail. The sea deck target is **24 m in world elevation**, while the inland target is **8 m above the local stage**. Preserve the existing solver for ordinary roads. A highway solver also needs upper bounds, coupled paths and vertical curves.

1. **Lay out the horizontal geometry first.** Include each carriageway, shoulder, auxiliary lane, gore, ramp and cross street. Sweep the actual width along each curve. Split at the boundaries of each overlap, terrain triangle, merge and change of grade. A centreline-only test can miss edge conflicts at skewed crossings and between adjacent ramps. Use a spatial index to find candidate pairs, then test their footprints.
2. **Choose the order of crossings.** At each overlap designate a shared pavement joint or an upper and lower path. For separate decks require `upper surface − upper structural depth ≥ lower surface + lower traffic envelope + margin` over the whole overlap. Include crossfall, signs, lamps, rail equipment and the depth of the supporting beams where present. Check foundations and piers separately. At shared joints match position, grade, crossfall and tangent at the common lane edge.
3. **Propagate bounds along every path.** Fix the street ends, through movements and tile boundary levels. Carry minimum and maximum elevations forward and backward by the allowable rise over the *shorter* inside path. Tighten bounds across deck pairs and shared joints until stable or infeasible. Fit vertical curves, then verify grades and bounds again on the final triangulated strips. [StreetNetworkMap.ramp](../../Native/EstuaryKit/RailOverpasses.swift#L7) demonstrates a cheap raster check followed by a finer full-width rail test.
4. **Price only feasible alternatives.** For example, 6 m of lower envelope including margin plus 2 m of upper structure needs 8 m between surfaces. On level ground a 4% climb requires at least 200 m to gain that height, before rounding the crest and sag. A second 8 m rise requires another 200 m. A 150 m ramp from street level gains at most 6 m at that grade. Move the merge, exchange which road rises, or relocate the junction. Never compress the vertical profile to fit the symbol.

For a diamond, lock both ramp terminals to the crossing street, then fit four one-way ramps to the outer lanes. For a directional system interchange, solve through decks first and test each flyover against **both** through decks and the other ramps. Try another ordering before abandoning a movement. Publish the complete approved set together so a failed ramp cannot leave a stranded exit.

## Keep the city connected

[Settlements.corridor](../../Native/EstuaryKit/Settlements.swift#L1469) builds individual towns, their links, airport access, regional rail and fringe before [UrbanFabric.emit](../../Native/EstuaryKit/UrbanFabric.swift#L84) fills metropolitan blocks. Planning during final mesh emission is too late. A staged integration can keep these owners intact.

| Integration point | Minimum change |
| --- | --- |
| After the flood check in [Cruise.swift](../../Native/EstuaryKit/Cruise.swift#L256), before town generation | Reserve candidate approaches and junction footprints against the accepted terrain and airport. In the pilot go around fixed town footprints. Preserve original gates, mandatory regional passes and the reference scene's [asset-defined port streets](../../Native/EstuaryKit/UrbanPlan.swift#L6). |
| After regional rail is known, before fringe growth | Resolve the exact highway spans and optional freight spur against actual roads, plots, station approaches and rail. Use [RailStreetSurvey](../../Native/EstuaryKit/RailStreetSurvey.swift#L20) for early rejection. Check the actual track and support geometry before acceptance. Retain a feasible bypass if a spur fails. |
| Before metropolitan street validation | Supply a read-only index of reserved land, occupied height intervals, supports and permitted street crossings. Split the current shared `reserved` decision into separate checks for foundations and crossing streets. [RoadReserve](../../Native/EstuaryKit/RoutePlanner.swift#L41) uses 40 m cells with neighbour padding. Applying it indiscriminately would sever the grid under a viaduct. Give [MetroRail](../../Native/EstuaryKit/MetroRail.swift#L289) the highway exclusion areas for its stations, columns and crossbeams. |
| During street refinement and infill | Protect intended cross streets and collector landings through connector insertion, turning courts and bridge realignment. Recheck final geometry. Clip or reject intersecting plots before building allocation. Require legal frontages, retained walking paths and reachable replacement access. Feed the same reservations to planting, energy sites and [waterfront](../../Native/EstuaryKit/Waterfront.swift) placement. |

Keep new mainline samples out of [StreetNetworkMap](../../Native/EstuaryKit/StreetNetworkMap.swift#L69). It joins centimetre-quantized endpoints in plan and routes both ways. Two stacked nodes can share those coordinates. Only approved local ramp terminals should split a street and connect to the directed highway graph. A street carried over a trench keeps its own continuous route.

**Airport.** Feed the public distributor upstream of the fork in [Settlements.airportAccess](../../Native/EstuaryKit/Settlements.swift#L1428). Protect the [reclaimed land, bridge and mainland landing](../../Native/EstuaryKit/AirportReclamation.swift#L193). Test the top of each structure, sign and lamp against [UrbanFabric.approachLimit](../../Native/EstuaryKit/UrbanFabric.swift#L45) over its footprint. Leave airport-owned roads, taxiways and bridge geometry under their existing owners.

**Port.** Use the accepted [RegionalRail](../../Native/EstuaryKit/RegionalRail.swift#L461) freight stop with a `wharf` and its landside shed entrance in `attachApproaches`. Join its distributor inland, leaving queue space between the gate and the ramp. Protect the yard throat, cranes, navigation corridor and truck circuit. An inland freight yard can also justify an exit. A promenade or leisure pier alone supplies no evidence of cargo demand.

## Render one accepted alignment

- **Street view.** Emit paired graded surfaces, solid undersides, parapets, abutments and supports from the same stations as the lane paths. Merge the pavement at ramp noses and terminate the barrier before the lane joins. Batch repeated components spatially and carry overhang bounds into [renderer culling](../../Native/EstuaryKit/Renderer.swift#L365). Leave detail such as signs, expansion joints and deck lighting for closer views. Run [tree fitting](../../Native/EstuaryKit/RoadsideTrees.swift#L26) after structure emission. New mesh types need explicit protection.
- **Open cuts.** [Landscape.write](../../Native/EstuaryKit/Landscape.swift#L603) emits a regular 64 m grid in procedural Cruise. [Settlements](../../Native/EstuaryKit/Settlements.swift#L1190) already skips deep buried road spans and draws portal-like ends. That cannot expose a trench. Clip only intersecting terrain triangles against the excavation, stitch their boundary to the wall tops and add the floor and local bridge undersides. Preserve original grid indexing for [EstuaryCruise.elevation](../../Native/EstuaryKit/Cruise.swift#L559). Add a cut-aware surface query and a separate route-level lookup for stacked pavement. Check the sea plane and inland surface across the full excavation, including the approaches. A dry sample at grade cannot establish a dry floor. [Hydrology](../../Native/EstuaryKit/Hydrology.swift#L11) models surface water and banks, with no groundwater model. Exclude uncertain low ground and tile-edge cuts initially.
- **Distant Cruise.** [FarCity.bake](../../Native/EstuaryKit/FarCity.swift#L37) filters ordinary metropolitan batches in a selected draw range. New regional draws can lie outside that range. Explicitly project pavement onto dry ground at distance and retain simplified bridge geometry above water. Exclude supports from roof ink. Test sparse tiles where no atlas is produced.
- **Flight.** [FlightCity](../../Native/EstuaryKit/FlightCity.swift#L297) independently approximates regional links in a 32 m atlas with optional [8 m foreground pages](../../Native/EstuaryKit/FlightLots.swift#L6). Share a deterministic, compact corridor footprint and deck order with this worker. Suppress conflicting tower and roof placements. Preserve through routes on tiles without towns. Replace only duplicate link strokes. [Flight.metal](../../Native/Assets/Flight.metal#L354) composites water after city colour, so bridge spans need explicit coverage over water, as airport decks already have. Avoid loading detailed Cruise geometry into Flight.

## Acceptance checks

Extend [WorldValidation](../../Native/EstuaryKit/WorldValidation.swift#L21) with an explicit structure pass independent of material codes. Capture the seed, tile, path pair, station interval and worst clearance for every failure.

| Fixture | Required result |
| --- | --- |
| Skew crossing, banked loop and stacked interchange | All edge clearances pass after mesh quantization. No conflicting column or accidental transfer. A deliberately too-short ramp fails before emission. |
| Five-block trench and wet variant | Dry floor visible under every preserved street, continuous walls, no terrain across travel lanes. Wet variant selects elevation or a bypass. |
| Airport island, quay and rail yard | Reachable public entrances, clear approach envelopes and intact freight movements. No pier in the reserved channel. |
| Adjacent tiles rebuilt in reverse order | Matching cross sections, levels, tangents and lane IDs with one owner per structure. Rejection of an optional exit leaves the through route unchanged. |
| Street, oblique aerial and distant night views | Same bridge and exit locations across detail changes. Record generation time, peak bytes, draw counts and visible transitions alongside the disabled baseline. |

Good starting fixtures are [rail clearance](../../Native/Tests/RailOverpassTests.swift), [falling water](../../Native/Tests/InlandRouteTests.swift), [street seams](../../Native/Tests/StreetNetworkMapTests.swift), [aerial coverage](../../Native/Tests/FlightCityTests.swift) and [render budgets](../../Native/Tests/CruiseRenderBudgetTests.swift). These checks are proposed additions.
