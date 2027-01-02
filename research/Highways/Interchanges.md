# Choosing and building interchanges

The four supplied sheets are a catalogue of movement patterns. For each site first decide **who needs to go where**. Then fit a footprint and a height profile. A road intersection on a map is insufficient evidence for a connection.

## What is included

The [interactive catalogue](Movements.html) constructs **35 service and 28 system designs** plus two no-ramp checks. Search by name or filter by family. Press the arrows to compare sequentially. Every drawing starts from one-way movement rules, applies the current approach lengths, separation, curvature and skew, and mirrors the selected compass movement for the opposite driving side. A × identifies a missing trip.

* [Service movements](Service.js) cover diamonds of different widths, split and frontage-road terminals, single-point and offset layouts, three-level configurations, diverging diamonds, displaced turns, circulating junctions, hybrid terminals, partial cloverleafs and limited access.
* [Highway movements](System.js) include directional and semi-directional Ts, Y branches, both trumpet orientations, a double loop, partial forks, cloverleafs with and without collector roads, stacks, turbines, windmills, loop and flyover combinations, braided transfers and experimental inside-turn arrangements.
* The [regional study](Region.html) compares complete transfers for the actual approach count. Some choices remain diagram-only. In particular, partial access needs a proven alternate route, and experimental crossovers need a lane solver. The diagram coordinates are dimensionless. Production ramps must be solved anew against the actual landing points, vertical profile, traffic and footprint. No diagram can be pasted into a city.

## Choose the role before the shape

| Roads and demand | First candidate | What must work |
| --- | --- | --- |
| Trunk crosses a local street, footpath or railway | Bridge with no ramps | Keep continuity in both networks. Spend no merge space here. |
| Trunk crosses a busy suburban arterial | Conventional diamond | Two surface junctions, two exits and two entrances. Protect queue space between the junctions and before the next local signal. |
| Downtown grid, few open parcels | Tight diamond or a split diamond on a pair of streets | Coordinate both junctions. With a split pair, use a one-way distributor on each side and test the circuit back to all directions. |
| Two adjacent exits serve different halves of the same catchment | Paired half diamonds or staggered single ramps | Declare missing movements. Accept only after checking their substitutes on the street network and signing each destination upstream. |
| Highway ends at an airport spur, a bypass, or another highway | Directional T for strong turning demand, trumpet if one quadrant has room for a low-speed loop | No signal on the high-speed connection. Put the highest demand on the straighter paths. A trumpet only makes sense if both roads need free-flow movements. A terminal driveway alone gets a service exit. |
| Two through highways cross outside the core | Four-leg directional interchange, with the lowest feasible number of levels | Preserve both through routes. Compare a compact stack with longer, sweeping turbine ramps where height is restricted. Check all eight turning movements and the four straight ones. |
| Industrial belt, uneven demand or one obstructed quadrant | Partial cloverleaf | Compare loops leading **onto** the freeway (A) with loops **off** (B). Place loops in open quadrants. Screen slow turns and queue length for the selected truck mix. |
| Two through routes, abundant open land and little weaving demand | Full cloverleaf as an exception | Test the entry followed by an exit on every side. Isolate weaving on a collector–distributor road or replace a loop with a flyover. Decline if the movements still conflict. |
| Multiple nearby ramps constrained by a river, rail or a city wall | One shared exit to a parallel distributor, then split locally | Isolate slow decisions from through traffic. Where paths must swap sides without merging, cross the ramps at separate heights (a braid). |

The [FHWA interchange review, §§2–5](https://highways.dot.gov/field-offices/missouri/interchange-design-promptlist) describes system and service roles, diamond variants, partial cloverleafs, weaving and lane balance. It gives about one mile in urban areas and three in rural areas as initial interchange-spacing heuristics. For this fictional generator try **1.6 km urban and 4.8 km rural** between crossroad centres. Treat these as search preferences. Individual ramp ends, signing, queue storage, visibility, grade, lane changes and transfer volumes still need separate tests. Use longer gaps for system interchanges and the sparsest rural stretches. A large interchange can occupy both neighbours' preferred exit sites.

**Additional control requirements.** A single-point urban interchange (SPUI) brings ramp turns to one central signal and needs a wide structure. A single roundabout or paired roundabouts need entry yielding, circulatory lanes and usable truck turning paths. A diverging diamond and a double crossover diamond describe the [same change of side on the crossroad](https://www.fhwa.dot.gov/publications/research/safety/09060/001.cfm). A [displaced turn](https://highways.dot.gov/safety/intersection-safety/intersection-types/crossover-intersections) moves a turning stream across opposing lanes in advance. Give each its own conflict and signal model. Treat pinavia, inside-turn and other unusual arrangements as further variants requiring movement tests. Interchange names alone cannot distinguish how they route traffic.

## Two worked movement tables

[Trace each movement in the interactive diagram](Movements.html). The explorer starts with the current driving side. The mirror option changes the lateral geometry while keeping the selected compass directions.

The diamond and directional T illustrate two different control problems. At a diamond the surface junctions can be signalled. At a directional T the entire transfer must work without stopping. Use a crossing without ramps as the control case.

| Arrival from | Full diamond at a north–south arterial | Directional T with a north spur |
| --- | --- | --- |
| West | East on mainline, north or south via one exit | East through, north via ramp |
| East | West on mainline, north or south via one exit | West through, north via ramp |
| North | South across the structure, east or west via the appropriate entrance | East or west, each via its own ramp |
| South | North across the structure, east or west via the appropriate entrance | No south leg |

The diamond has **four physical ramps**, despite eight transfers. Each exit can turn in two directions at the surface, and traffic from both surface approaches can reach each entrance. The T has two through movements and four separate connectors. A missing transfer must never silently be replaced by a U-turn through a junction. Check routes **with the boundary legs cut** so a huge detour through the rest of the city cannot satisfy a missing turn in the local movement graph.

### Placement and geometry

1. Along a candidate trunk, reserve windows for highway transfers first. Then rank perpendicular roads by additional jobs, households, freight gates or passengers reachable within a feeder-time budget. Consider moving a service crossing along a willing arterial before trying an expensive shape. Leave regular pedestrian and local connections between exits.
2. Start from a labelled, directed movement table such as the one above. Fit the crossing angle and actual street endpoints. Mirror lateral offsets for the driving side. In Estuary's current left-hand world an eastbound vehicle runs on the **north** carriageway and normally exits left. A westbound vehicle uses the south side. With world axes east and south, a unit tangent `(x,z)` has left normal `(z,−x)`. For right-hand traffic mirror the lateral construction and conflict rules across the entire connected network.
3. Reserve an approach lane, a diverge taper and a paved nose where the paths separate. Give the departing lane its own deceleration length before the first tight curve. Fit tangent-continuous lines, transitions and arcs to the terminal or receiving ramp. On entry reserve acceleration distance, a parallel lane and a merge taper. If the receiving cross section grows, carry the added lane forward. Keep the through lanes continuous through normal exits.
4. As a **simulation sizing example**, slowing from 100 to 50 km/h at 2 m/s² takes about 145 m. Accelerating back at 1.5 m/s² takes about 193 m, from `distance = |v₂² − v₁²| / (2a)` in SI units. A truck at 0.8 m/s² would take about 362 m. Fit speed along the curve too. A chosen lateral acceleration budget of 2 m/s² gives an unbanked 50 km/h radius of about 96 m. Test the inside lane. Reserve taper, decision and storage lengths separately. Overlap grade changes with speed changes only when both constraints still hold. These are illustrative inputs for software tests.
5. Solve all levels together using the [profile and clearance checks](Structures.md). Reserve the full footprint, including sidewalks, shoulders, barriers, structure supports, retaining walls and the swept path of a long truck. Test both possible vertical orderings. Keep a clear view from the advance sign through the exit nose. A short tile clip cannot be the end of a ramp.
6. Build the [lane paths and timetable](Traffic.md) from accepted samples. Each ramp has exactly one legal direction. Record every allowed successor, terminal control, lane gain and drop. Require each exit lane to be reachable upstream without a last-second lateral jump. At a merge of three through lanes and one ramp lane, choose four continuing lanes or three with an explicit merge. Reject an unexplained collapse to two.

If a candidate fails, move the junction, use a shared distributor, try a less demanding movement pattern or forgo the connection. Recompute reachability and score the resulting plan. If both highways must connect and none of the transfers fit, reroute the pair before publication. An overpass can remain only when no transfer has been promised.
