# Estuary | How a city grows

A proposed rebuild for fictional Window Seat cruise scenery · Engine inspected at `fd5cf26` · [Open the interactive fieldbook](Estuary-Fieldbook.html)

**Give every street, lot and roof something older to inherit.** Choose a navigable reach, a reliable crossing and the road that brings grain to it. A market occupies the dry side. Farms parcel out the approach before the town arrives. A rail yard eventually cuts across the fields. New streets stop at that reservation. Warehouses accumulate on the freight side, apartments around the passenger entrance. When a mill becomes housing, keep its chimney, quay walls and long property boundary. At cruise altitude the passenger should be able to trace those decisions.

Generate that history once, in a handful of ordered passes. The first frame shows the completed place. No residents, economic clock or live traffic solver are required. Keep the native Swift planner, Metal renderer and Blender parts. The experiments here are offline diagnostics. They leave the shipping world and the separate Window Seat project untouched.

**Start with the two banks of the original port and one Reedbank neighborhood.** Their streets already exist, so we can test property boundaries, access and selective redevelopment independently of a new road generator. Keep the six port crossings, rail reservation, named destinations, ferry markets, established skyline markers and flight cameras as controls. Then run the same rules in a valley and a mountain settlement to catch assumptions that require flat land.

**The first calibration is running offline.** The [city comparison](#city-targets-and-hill-climbing) includes 28 primary targets, plus ten U.S. center samples and Manhattan. Compare the same fictional plan before and after tuning in the fieldbook. [See all scores](Results.md).

## Native implementation

The fieldbook and its scores describe the original offline trials at `fd5cf26`. The [current native engine](../../README.md#how-the-native-planner-uses-the-studies) now uses those fits as starting points. The production street extents, floor budgets, terrain constraints and frontage rules differ from the trials. The original scores measure the experimental graphs only.

## What I measured

| Question | Evidence from Estuary | Design consequence |
|---|---|---|
| Can a decorative change move a neighborhood? | One extra draw from the town random sequence left **34,989 of 57,400** baseline volume centers without a match in the same one-meter cell. A draw from a separate sequence preserved every recorded plan. | Separate planning from mesh emission before adding another building kit. |
| Is the nearest center really near? | On opposite port quays, two junctions are **323 m** apart. Walking the network takes **754 m**, or **803 m** with the nearer bridge closed. Within 800 m the count falls from 108 nodes by radius to 61 by road, then 55 with the closure. | Let access change across a river. Keep physical proximity for noise, light and views. |
| Why do the port blocks repeat? | **3,865 of 3,865** ordinary parcel records address just two directions, 1,939 north and 1,926 south. Median frontages already vary from 13.2 m at founding to 17.3 m in expansion, 23.5 m at the edge and 33.4 m in renewal. | Retain the fine and coarse lot widths. Let each usable block edge compete for frontage, including side streets and oblique quays. |
| Can a bridge still win for the wrong reason? | A synthetic 24 km road clipped a pond. The planner accepted 65.78 m of flagged wet intervals at cost 24,724.01. Disabling the first shortcut for wet candidates in a scratch copy found a dry route at **24,046.42**, 2.74% cheaper. | Price a dry alternative before accepting a structure. Preserve the existing grade and profile checks. |
| Can real street outlines support parcels? | A convex-face prototype partitioned **2,832 of 4,372** bounded walks across 60 town plans into 79,832 candidate grants. It left 1,540 faces unresolved, including the curving ribbon towns. | Implement two subdivision paths. Keep the current fallback while general offsets, curved frontage and holes are unfinished. |

These are measurements of generated geometry. They do not establish that the proposed cities look real. The access example uses a single market chosen for the test. A grant is potential land ownership, and a volume can be one wing of a building. Neither is a population estimate.

### The five fieldbook studies

1. **Block history.** Switch from Native plan to Market, Infill and Renewal. The measured Reedbank face has 19 main volume centers today. The alternative keeps the same four streets. It partitions 10,796 m² inside the setbacks into 27 grants and a 1,713 m² common garden. Two adjoining shopfronts of 11.96 m and 11.63 m support one replacement. Only those two masses are retired. Rotate and switch to plan view to see the retained lines. The market, infill and renewal stages illustrate one possible history, with intentionally simple massing.
2. **Port access.** Close the south bridge or vary the walking budget. The entire 890-node, 1,494-edge graph is available to the shortest-path search. The buildings stay still to isolate access. Counts include the starting node and samples on bends. Use weighted destinations and doors in production.
3. **Town atlas.** Inspect all 12 current plans at seed 1847. Compare Streets with Height. Extra draw marks original centers that could no longer be matched. Read a high alignment score alongside junctions and topography. A well-surveyed farm town should look different from a winding hillside village.

4. **River bends.** Compare Current, Local influence and Overlay. Move the west bank 40 m at the center of its bend. In the original port, the formula for every surveyed column includes the bank with coefficient one. In the proposed test the quay moves 40 m, its first inland neighbor 18 m, and the second inland street and those behind it **zero**. The opposite shore remains unchanged.

5. **City targets.** Choose a reference city, then compare the original street graph with the tuned experiment. The two views fit their own frames. Pay attention to both scale bars. For US cities, switch between local and published references. The map uses seed 1847. The reported scores come from other seeds.

### How far should a bend reach?

Follow water for a reason. Quays, levees, towpaths and selected parkways may parallel it. A cross street can head down to a ferry. A footpath can carry the last stretch where a floodplain makes roads impractical. Along some reaches, leave only reeds or a public park. The independent alignment of an inland grid might happen to parallel a river.

The port trial isolates the direct dependency in `src/plan.mjs:54–70`. Freeze pitch, junction IDs, existing inland bends and all cross-street connections. Replace the common west-bank contribution with a fixed inland survey bearing plus a local fraction of the difference to the bank. The trial uses a fixed reference line x = −202 − 0.048z in meters. To perturb the bank, add Δ exp(−(z/340)²), holding everything else fixed. The three influence weights are 1, 0.45 and 0. Across 391 west-bank lattice nodes, 329 have zero direct dependence. In the tests at −40, 0 and +40 m, every surveyed row retained its order and the smallest horizontal gap was 60.44 m. This is a centerline check. It does not validate every crossing, shoreline clearance or parcel after a move.

For general terrain, classify the street by purpose and flood protection. Walk the block adjacency graph **from the working waterfront**, limiting soft directional influence to the first one or two ranks of streets. Stop at a railway, ridge, older survey or district boundary. Also decay influence by distance so that one huge parcel cannot bend a whole district. Freeze the inland heading from independent anchors. Reserve bridges at favorable crossings, and keep their approaches nearly perpendicular where feasible. Reconcile mismatched directions with a T junction, deep triangular garden, public stair or wharf yard. If the new river physically floods a street, reroute the affected connection. Exclusion, drainage and grade constraints apply everywhere, even where the river has zero directional weight.

## Where the engine gives itself away

The engine already has useful ingredients. Keep population and density independent in `Native/EstuaryKit/Layout.swift`, the four road tiers, route profiling, wooded stream banks, the moving Metal buffer cache, the port mesh library and the visual distinctions in `research/layouts.json` and `research/landscapes.json`.

| Current decision | What the passenger sees | Replacement |
|---|---|---|
| `Landscape.swift:168–205,241–286` samples broad world noise, then blends a site toward a local plane using a mostly rectangular border. `shapeChannels()` skips the survey core. | The terrain can reveal the footprint of a town before a single house is visible. | Keep the original drainage surface. Grade only occupied strips and pads. Share the same soil, moisture, field boundaries and forest mask across detail levels. |
| `Settlements.swift:528–650,785–821` sends nine families through a warped survey and three through ribbons. The survey guarantees two central rows and two columns. Town validation expects degree at least two. | Bent streets can retain the same underlying crossing. Small networks are pushed into closing loops. | Grow from inherited routes, gates and property lines. Admit a terminal only when it serves a recorded destination. |
| `Layout.swift:147–254` places hubs at predetermined offsets. `Settlements.swift:959–1019` connects towns after local construction. | A station can look like it was placed to justify a district. A route has to negotiate an already finished town. | Choose ports, saddles, crossings and paths between outside destinations first. Derive new centers from transfer opportunities and reachable land. |
| `Settlements.swift:1319–1463` fits volumes along up to four sides, uses radius tests against earlier plots and sometimes multiplies lot pitch by 1.64. | Corners and interior gaps depend on placement order. A wider replacement has no surviving parent lots. | Recover legal blocks from roads, keep actual grant polygons and access intervals, then partition or join them explicitly. |
| `Settlements.swift:69–85,148–204` consumes town randomness during part creation. `Native/Assets/World.metal:160–171` repeats glazing on eligible wall faces. | More visual detail can rearrange later development. Side walls may have windows where a neighboring wing meets them. | Plan immutable building identities, joined wings, wall exposure and roof breaks before rendering. |
| `src/plan.mjs:29–35,117–184`, `src/world.mjs:58,87` and `tools/native.mjs` create the separate port. `PortGround.swift` recovers clearings from packed surfaces. | The original port misses changes made only to Swift town generation. | Export a versioned port plan from the source graph alongside its mesh. Consume the plan in Swift, then replace individual blocks without double drawing. |

### A useful distinction between grids and repetition

For each town I scanned headings 0° through 89° in 1° steps and kept the greatest share of street length within 5° of either perpendicular axis. The junction column is the share of nodes with exactly four distinct neighbors among nodes with at least three. Only town streets emitted by `road()` are included. The measures distinguish street shape from connectivity. They are inspired by [Boeing’s network comparisons](https://link.springer.com/article/10.1007/s41109-019-0189-1) and use a simpler metric than the paper’s entropy measure.

| Settlement | Aligned length | Four-way | Split / bounded | What should determine the next district |
|---|---:|---:|---:|---|
| Wheatland | 88.2% | 55% | 48 / 54 | Keep farm survey lines and shelterbelts. A grain elevator, weekly market and road junction justify the short grid. Beyond it, let a field become a small subdivision while the next field remains intact. |
| Lake Orra | 37.7% | 47% | 75 / 123 | Reserve the basin outlet. Thread employment between lake and foothill. Let separate villages meet at a new transit stop with a patch of orchards still between them. |
| Azhar | 94.3% | 68% | 81 / 90 | Keep irrigated field axes. Turn old shaded lanes toward wells and small courts. Grow blank outer walls, inward balconies and shaded shop streets around water access. |
| Northglass | 25.7% | 50% | 91 / 139 | Profile the rail line before choosing stations. Concentrate shops at station exits, add underpasses at actual paths and leave snow storage, windbreaks and pitched roofs between nodes. |
| Col du Lys | 20.0% | 4% | 0 / 14 | Separate a climbable switchback from pedestrian stairs. Put stepped foundations on contour benches. Keep forested ravines between fingers of development. |
| Alder Fell | 15.8% | 5% | 0 / 22 | Allow two older high streets to meet along a valley. Deep plots gain rear workshops and later mews. Keep the open grazing slope above them. |
| Belrive | 38.2% | 45% | 87 / 113 | Cut one later boulevard across a working older graph. Keep short remnant lanes, triangular plazas, chamfered corners and perimeter courts. |
| Reedbank | 32.4% | 47% | 52 / 95 | Begin with raised market streets and a ferry. Keep flood channels as long green gaps. A later crossing supports renewal on selected collector lots. |
| Linden Sound | 85.6% | 46% | 38 / 53 | Retain shore estates and wooded park boundaries. Give each estate one or two collector gates and its own local loops, footpaths and school green. |
| Dunehaven | 48.7% | 41% | 45 / 73 | Allow two privately surveyed grids to meet along a historic dune road. Let narrow beach paths continue where vehicle streets must turn inland. |
| Far Lanterns | 20.0% | 0% | 0 / 12 | Grow short lanes from each landing. Keep boat sheds facing water and houses facing lanes. Ferry service connects two road components in a separate travel graph. |
| Cape Meridian | 91.3% | 52% | 43 / 81 | Keep flat reclaimed quay blocks. Turn the older uphill district along relief. Step podiums between levels, leave view corridors and move truck access behind the towers. |

Cape Meridian and Wheatland have similar heading concentration despite very different terrain. Northglass has much less aligned length and a similar fraction of four-way junctions. Rotating a grid is insufficient. Different districts need different reasons for a crossing, a boundary or a long uninterrupted street.

## What the papers contribute

Seven supplied links cover six distinct works. The [ACM DOI](https://dl.acm.org/doi/10.1145/383259.383292) and ETH copy identify the same paper. The older archive link resolves to Soon Tee Teoh. Method names and section references below identify the research. The acceptance rules, pass order and dimensions proposed for Estuary are engineering choices.

| Work and location | Useful mechanism | Decision for Estuary |
|---|---|---|
| Parish & Müller, [Procedural Modeling of Cities](https://cgl.ethz.ch/Downloads/Publications/Papers/2001/p_Par01.pdf), §§2–4, Fig. 9 | Propose roads from goals and spatial patterns, then apply local geometric constraints. A street can turn, snap, terminate or split another road. | Use a typed candidate queue with destinations and veto reasons. Add hard grade, tier and navigation checks. The paper’s demonstration needed manual bridge work. A full historical model remained open. |
| Teoh, [Algorithms for the Automatic Generation of Urban Streets and Buildings](https://web.archive.org/web/20220808190155/https://citeseerx.ist.psu.edu/viewdoc/download?doi=10.1.1.219.3185&rep=rep1&type=pdf), §§3–10 | Choose places of interest and protect freeway and interchange space before finer streets. Recover boundaries of unreserved land. Fine work can wait until required. | Use a coarse occupancy grid for fast rejection, followed by exact width, ramp and clearance geometry. Avoid limiting finished streets to raster directions. |
| George Kelly, [An Interactive System for Procedural City Generation](https://www.citygen.net/files/Citygen-Thesis.pdf#page=53), printed pp. 46–71, Figs. 38–54 and §6.5 | Separate primary connectivity and terrain alignment, grow secondary streets from cells, resolve intersections and carry access through subdivision. | Generate the primary anchors automatically. Share boundary gates. Keep dangling paths when walking faces. Kelly describes limitations of simplified insets. Require a valid polygon or use a fallback. Profile mesh emission separately. |
| Vanegas, T. Kelly, Weber, Halatsch, Aliaga & Müller, [Procedural Generation of Parcels in Urban Modeling](https://www.cs.purdue.edu/cgvlab/papers/aliaga/eg2012.pdf#page=4), §§3–6, Figs. 3–6 | Group street-facing strips via a partial straight skeleton, resolve corners, split frontages and merge slivers. Recursive cuts of an oriented box work for other parcel types. | Choose by use and block depth. Retain public remnants and real alley access. Compare width, area, aspect and adjacency distributions. Use lineage for deterministic history. Geometric correspondence is useful for later editor changes. |
| Müller et al., [Procedural Modeling of Buildings](https://www.peterwonka.net/Publications/pdfs/2006.SG.Mueller.ProceduralModelingOfBuildings.final.pdf#page=3), §§2–6, §7.1 and §8 | Derive local scopes from mass to face to floor to repeated bay. Snap planes across wings, test occlusion and use street context to attach entrances. | Compile a small rule vocabulary into Swift data and Blender part references. The paper’s authored detail levels and offline renders leave real-time switching to us. |
| [Imagine a City – CityGenAgent](https://arxiv.org/html/2602.05362v2), §§3.2–3.4, §4, Tables 3–4 and 6 | Separate block and building programs. Score layout validity and semantic intent apart from visual quality. | Use editable, typed records with deterministic checks. Its 4.89% collision figure is an overlap-area measure. Do exact polygon tests after broad-phase boxes. Its reported 0.75 minutes per block on an H100 NVL makes learned suggestions a candidate for offline authoring. No model inference belongs in the cruise deadline. |

### Research beyond the reading list

- [Génevaux et al., Terrain Generation Using Procedural Models Based on Hydrology, Fig. 3](https://www.cs.purdue.edu/homes/bbenes/papers/Genevaux13ToG.pdf#page=3) gives the drainage graph a role in shaping valleys, ridges and catchments. For Estuary, precompute the shared basin structure above tile level. The paper does not establish an infinite streaming solution.
- [Beneš, Wilkie & Křivánek, Procedural Modelling of Urban Road Networks, §§3.2–3.3, 4.1](https://cgg.mff.cuni.cz/~jaroslav/papers/2014-cities/2014-cities-paper.pdf#page=3) is the closest fit for the world scale. Outside connections and transfer points help explain where a town forms. Replace its evolving traffic with a few fixed evaluations of reachable opportunities.
- [Chen et al., Interactive Procedural Street Modeling, §§5–6](https://www2.cs.uh.edu/~chengu/Publications/streetModeling/street_sig08.pdf#page=4) supplies directional fields and barriers for combining patterns. Use field boundaries, slope and older paths as inputs to automatic district design.
- [Galin et al., Procedural Generation of Roads, §§4–5](https://perso.liris.cnrs.fr/egalin/Articles/2010-roads.pdf#page=5) considers heading and explicit structure arcs. Bound the expensive search to difficult links and paired landings.
- [Weber et al., Interactive Geometric Simulation of 4D Cities, §§3.1, 5.3–5.4](https://peterwonka.net/Publications/pdfs/2009.EG.Weber.UrbanSimulation.FinalVersion.pdf) links street growth and selective building replacement. Keep its distinction between existing buildings and redevelopment potential in a finite history.
- [He & Aliaga, GlobalMapper, §§3.1 and 3.3](https://www.cs.purdue.edu/cgvlab/www/resources/papers/he-iccv-2023-globalmapper.pdf) suggests compact parametrized footprints. Add locally appropriate courtyard rings, stepped terraces and sawtooth sheds. [Haegler et al., F-shade, §§2 and 6](https://peterwonka.net/Publications/pdfs/2010.EGSR.Haegler.GrammarBasedEncoding.pdf) motivates compact façade rules on the GPU. Test average-color filtering for distant windows.

## A buildable native pipeline

Keep the ownership of geography, streets, blocks and buildings in Swift. Have Metal consume a read-only plan. Each pass must be safe to repeat on a worker, with no dependency on the previous flight.

### 1. Give a place a permanent identity

Introduce `PlanID` and versioned `RegionPlan` records alongside `Layout.swift`. Use a fixed, documented integer mixer on a canonical encoding of the world seed, plan version, logical owner, feature identifier and purpose. Avoid Swift’s process-randomized `Hasher`, floating-point coordinates as identities, traversal counters, current tile, camera and detail level. Key a street to its source junctions and era. When it splits, store child intervals on that street. Normalize a face by a cyclic ordering of directed parent segments with collinear splits coalesced. A replacement gets its own ID and links to both older grants.

| Record | Minimum retained data | Consumer |
|---|---|---|
| Region | Outlet IDs, channels, flood heights, saddle links, soil and canopy potential, previous channels | Terrain, reservations and vegetation |
| Corridor | Mode, tier, endpoints, curve, fitted levels, surface or structure intervals, right of way, portals | Routing, junctions, grading, edge agreement |
| District | Founding anchors, inherited axes, boundary, growth era, use and capacity budgets | Street proposals and redevelopment |
| Block | Directed ring, holes, public strips, level, access eligibility by interval | Parcel subdivision |
| Grant | Boundary, street intervals, front/side/rear flags, parents, yard, access route, buildable envelope | Building rules and future mergers |
| Building | Use, floor planes, wings, roof graph, active frontage, door, exposure by span, materials | Massing, instancing, distant color and night lights |

Generate street choices, trees, occupancy, architecture and decorative variation in separate streams. During migration, freeze existing layout outputs for the original seed behind a compatibility version. Simply removing a random draw changes the old sequence. First record and compare plans, then change the generator version deliberately.

### 2. Make land and water continuous before placing settlements

Seed a coarse connected drainage network above the current 32.768 km cruise columns. Assign downstream outlets and decreasing channel elevations on a regional graph, permit labeled basins and lakes, and refine tributaries within catchments. Keep agreed endpoint level, tangent, flow class and width across boundaries. Use an acyclic parent relation with a bounded hierarchy so a new column never needs to recursively materialize the world. Begin with a finite macro-region and a halo of neighboring catchments. Test this before claiming arbitrary flight directions.

Derive buildability from slope, flood risk, access, soil and distance to stable water. Distinguish protected quay from open floodplain. Let meanders leave traces in hedges, wet grass and odd field corners. Keep old survey lines as field boundaries on the city edge. Fine tree instances and distant canopy color must use the same suitability samples. Mountain benches carry forest between roads. Above the locally derived tree line, transition through scrub and rock. Leave wet margins along channels, with gaps at farms, quays and crossing approaches.

Keep terrain height under unbuilt land. Grade road strips with shoulders, ditches and embankments. Cut short benches under houses and stabilize larger flats with retaining walls. Recheck drainage and cut depth after grading. Set a budget for changed soil volume. If a slope requires a district-sized pad, move the district. Compare cut-and-fill heatmaps against the original surface to catch rectangular plateaus.

### 3. Route the long connections and reserve their space

Select an external trade connection, usable landing, valley saddle, rail transfer or long-established village. Connect viable anchors with a minimum-cost connected backbone, adding a second route only where it significantly reduces detour or supplies a distinct district. A route can bypass a town. A town might have a single access or live on a branch railway. Large stretches of cruise scenery should contain no settlement at all.

Use `RoutePlanner.profile` as the common feasibility and pricing step. Offer at least one dry corridor, a pair of landing points at each plausible narrow crossing, and a tunnel only between feasible portals. Keep the current fast search for gentle land. When terrain forces a reversal or a long path parallel to the shore, allow a bounded search with heading and feasible elevation bands per position. Compare the actual rounded and graded paths. Do not accept a wet shortcut on a cost-to-chord threshold alone.

- Base cost per horizontal meter is **1 on land, 10 over water and 10 underground**. Classify each interval once. Add approach, earthworks, retaining, pier and turn costs separately. Penalize length spent almost tangent to a channel. Cross the channel at a good angle when dry detours are less attractive.
- Apply **7% road and 3% rail** to each finished interval. A 21 m rise needs at least 300 m of horizontal road or 700 m of rail before allowance for easing. Search both ends of the approach. Reject an infeasible ramp. Today the station track is scripted. Use the rail profile for new lines.
- Preserve the current water reference of −3.18 m and the open-water deck target of +24 m as initial values. Verify the actual underside against each vessel’s swept three-dimensional envelope plus margin and water variation. A nominal deck elevation is insufficient. Keep piers out of the fairway. Culverts and short creek crossings have separate requirements. A crossing can move, become a ferry or disappear.
- Reserve rail, highway, interchange, drainage and freight access envelopes before lots. Do a cheap spatial-index lookup followed by exact swept tests. Distinguish the ground, deck and tunnel layers. Two lines crossing on screen need not share a junction or divide a ground parcel.

The pond regression uses endpoints (−12000, 0) and (12000, 0), both at elevation 24 m. Terrain blends from −6 to 23.38 m with smoothstep over radii 25–80 m around (9, −25). The scratch variant guards the first early return in `RoutePlanner.swift:314`. The second heuristic break at line 316 is another place to require a priced alternative. Reported wet length is the sum of sample intervals flagged by the planner. This is a synthetic regression, independent of the port’s six authored bridges.

### 4. Grow different neighborhoods in a few passes

| Pass | Action | What survives in the finished city |
|---|---|---|
| Before settlement | Place farms, dry paths, canals, crossing rights and landing grounds. | Hedge lines, field gates, abandoned loops, a green strip where a stream once ran. |
| Market | Join the landing, church, courthouse or exchange to nearby villages. Grant narrow shop plots first. | A kinked high street, irregular square, small doors and long rear lots. |
| Rail and industry | Pick a plausible grade through the region. Put freight yards on the service side and a station entrance on the passenger side. | Long sidings, retaining walls, sheds, a few underpasses and a second center. |
| Expansion | Assign bearings and street types independently to estates, survey grids and older villages. Reserve local schools and parks. | Mismatched grids, T junctions, longer blocks, corners where a later avenue cut through. |
| Renewal | Rank accessible underbuilt lots. Replace or combine only an explicit share of eligible sites. | A modern building over two old shops, an old wall or lane behind it and neighboring houses left alone. |

Start with a small set of useful destinations and a route network. Compute travel cost from each anchor with a shortest-path pass over the appropriate mode. An illustrative accessibility score is `A(p) = Σ weight(h) × exp(−networkCost(p,h) / reach(h))`. Charge for boarding a ferry, crossing a steep flight of stairs or transferring. Unreachable land contributes zero. Use separate graphs for walking, road freight and rail service. Preserve physical distance for flood, noise and industrial buffers.

Separate **how much land gets occupied** from **how many floors go on it**. Allocate a finite floor-area budget by use and catchment to accessible buildable plots. Fit low-rise housing first on a small town’s fringe. At a major station add floors and mixed uses before extending the survey. Estimate renewal potential from accessible floor capacity minus built floor area, less demolition cost and a preservation penalty. Recompute after each major transport era. A fixed number of sweeps prevents runaway feedback. A small town retains a short main street, scattered homes, farms and whole untouched fields. A large city can have multiple peaks separated by older low-rise tracts.

Choose directions locally. Given candidate axes θ and weights w, sum `w × (cos 2θ, sin 2θ)` and halve the resulting angle. If the vector nearly cancels, keep the inherited bearing or form a district seam. Choose the perpendicular direction explicitly for cross streets. Keep only the local waterfront influence described above. Prefer an old boundary or accessible contour over arbitrary noise. Place an actual junction at the first valid intersection. Snap a near miss to a compatible vertex or split a segment. Reject crossings of incompatible levels and geometry too short for the chosen junction.

Use local → collector → arterial → highway. Buffer arterials and keep highway frontage empty. Protect the current collector access rule for mixed, office, civic and industry. Back freight onto its own collector. Maintain the existing 70 m industrial separation test as a floor during migration. Permit a dead end only at an identified farm, landing, yard, terminal court or genuine barrier with a purpose and turning space. The ferry travels on a separate edge. Never manufacture a road across a strait to satisfy a connectivity assertion.

### 5. Give each parcel a street and each building a history

Walk directed ground-level edges to recover bounded faces. Keep terminating lanes as access spurs, remove twin out-and-back excursions from the perimeter, and keep holes for parks or water. Offset each edge by its own carriageway, sidewalk and buffer widths. A concave offset may yield several interiors. Validate ring orientation, positive area and containment before subdivision.

- **Ordinary perimeter blocks.** Group consecutive pieces of the same street. Assign street-facing strips by a partial straight skeleton, transfer awkward corner wedges to a stronger frontage and subdivide along it. Fit local plot widths by era. Merge slivers only across a shared edge into a compatible grant. Keep unserved interiors as gardens unless an actual service lane reaches them.
- **Ribbons and contours.** Parameterize one logical frontage by arc length. Cast local inward sections, limit depth at nearby valleys, earlier claims or opposing street strips, and trim intersecting sections. Split the chain at severe bends. Use stairs, small retaining terraces or woodland on difficult remnants. Give this path its own tests at Col du Lys, Alder Fell and Far Lanterns.
- **Deep industrial and civic land.** Use recursive short-axis cuts through a minimum-area oriented box, clipping to the block after each cut. Rotate the cut or preserve a larger plot if a child would lose access. Reserve truck courts, parking and fire lanes first. Large roofs need loading doors and a route to the collector.
- **Buildings.** A single address can own multiple wings. Pick a footprint family, generate floor planes and eaves, then fit exposed facades to bays. Classify party walls and step backs by height interval. Keep doors on accessible sides and verify a clear path to the correct curb. Preserve ridge breaks, skylights, rooftop equipment and vents at the scales where the passenger can read them.

Start the Blender backlog with connected hip and gable roofs, party-wall end caps, sawtooth industrial bays, stepped podiums, retaining walls and stairs. Then add arcade corners, balcony stacks, awnings and region-specific roof plant. Reuse `art/parts.json` instancing. A roof or a chimney needs a deterministic mount and a permitted surface. Keep panel variation subordinate to a coherent building era and maintenance state.

### 6. Let a plane fly through a consistent world

Retain the three-column worker in `Cruise.swift` initially. Today each square chooses one or two of eleven through-route templates. Fixed centerline joins and a guaranteed dry saddle make generation independent, but repeat across the flight. Give each boundary an owner chosen by the ordered pair of region keys. That owner publishes crossing coordinates, tangents, levels, water and road classes, and a shared strip of terrain. Both workers can regenerate the same compact boundary record. A road may cross elsewhere, a river may continue without a road, and a ferry can serve an island off the trunk.

Store coarse terrain, routes and district summaries farther ahead than detailed blocks. Schedule work by time until a bounding volume enters the actual window frustum, including look direction and turns. For the current eastbound flight at 250 m/s, one column takes 131.1 s. With a 13.8 km horizontal visibility radius, a new next column at 32.768 km has about 75.9 s of lead in steady flight. Initial loading, fast travel, a new view direction or a longer horizon reduces that margin. For arbitrary headings move to a two-dimensional set of visible and predicted cells. Keep double world coordinates and local floats. Evict only after all referencing GPU commands finish.

Use projected size as well as `Renderer.swift:86–90` horizontal culling. Approximate pixel height as `featureMeters × viewportHeight / (2 × viewDepth × tan(verticalFOV/2))`. Use actual projection for near, oblique or elongated features. Start with canopy and roof area color below one pixel, stable roof and block silhouettes above it, then façade rhythm, balconies and individual fittings when resolved. Use hysteresis on entry and exit. The same IDs and rooflines appear at every level. Blend distant occupancy and canopy coverage into the ground before removing instances. A runway-shaped tile transition or sudden rectangular patch of grass fails review.

## City targets and hill climbing

[Per-city results](Results.md) · [Tuned settings and raw scores](Parameters.json) · [Interactive comparisons](Estuary-Fieldbook.html)

**The 28 primary targets all improved on the three final evaluation seeds, with a median 77.6% drop in normalized street-pattern error.** This measures similarity on a small set of street statistics. It cannot tell us how realistic the aerial view, buildings, landscape or growth history will look. The search evaluated 5,130 candidate changes for the primary references and 7,287 across all 39 comparisons. The second starting point won 12 of the 28 primary comparisons. All primary evaluation runs produced valid trial graphs. The additional Dallas center study needed the original-plan fallback on one seed.

A revealing difference is Phoenix. The published four-way share is 17.1%. The downtown sample is 40.5%. The separately tuned results are 17.6% and 41.4%. A single citywide setting would conceal that distinction. A sensible generator can keep the old center permeable while reducing four-way junctions in later estates.

London exposes the limit. Belrive’s four-way share after tuning is 44.0% against 7.0% in the published comparison. Paris and Madrid remain too connected in the same family. Their next test should grow several independent high streets, truncate secondary roads against estate boundaries, protect existing diagonals and permit short branches ending at a real court or facility. Hong Kong needs a separate test for vertical access, steep land and water barriers. Resist trying to solve those structural differences with more noise.

**What moved.** A native Swift experiment compiles the actual town survey from this revision into an isolated executable. It stops before terrain integration, peripheral loops and final buildings. Belrive also runs its development loop because that loop creates diagonal avenues. For every reference the starting street records at seed 1847 must match the independently traced original generator exactly. All 39 starting graphs passed that check. Every fitted map in the fieldbook is a new fictional plan. No mapped street coordinates enter the generated geometry.

Seven controls in `Trial.swift`, in parameter-array order, change overall spacing, the template’s bend amplitude, local street retention, the rotation in radians of one side of town, east–west stretch, the chance of keeping a squared outer corner, and the fraction control for staggered junctions. `Split.swift` can take a local arm of a four-way crossing, move it along a compatible through street and split that edge. This keeps both local connections. Only use this on compatible ground streets with enough space. The trial checks the generator’s town connectivity, adjacent tiers, positive cell corners, minimum surveyed edge length, site-plane road grade and strict segment crossings. It still needs a swept road-width check, re-parceling and terrain validation before producing buildings.

**How the search works.** Start at the current settings and also try a starting point with many staggered junctions. Skip an infeasible start. Change one parameter in either direction. Accept a smaller mean training error, halve the step twice and stop after at most four sweeps per step. Select the better solution by training score alone. Invalid training candidates cannot win. If a test graph is invalid, retain that seed’s unmodified layout and count the fallback. No hand edits to test outputs. This is a local search. Several settings can tie or converge to the same local minimum.

The final fit used seeds 31, 712, 2026, 1847 and 9013. Seeds 88007, 70277 and 98837 were reserved for the final evaluation after exploratory runs. The maps illustrate seed 1847. Test columns average the three other seeds. Error is averaged over individual seed errors, so computing error on the table’s mean values can give a different result.

**Scoring.** Collapse degree-two chains into streets between intersections or terminals. Compute median centerline length, total length divided by total endpoint-chord length, and four-way share among all retained nodes. Exclude loops from bearing counts. For orientation, count both ends of the compass in 36 bins of width 10°, centered on cardinal directions, and compute Shannon entropy in nats. Use these measures for aggregate comparison, never as hard targets for every district.

| Component | Contribution before averaging |
|---|---|
| Direction | Mean of the absolute unweighted and length-weighted entropy errors, each divided by 0.45 nats |
| Street length | Absolute median difference divided by 30 m |
| Circuity | Absolute difference divided by 0.05 |
| Four-way nodes | Absolute difference divided by 0.15, equivalent to 15 percentage points |

The four components carry equal weight. These normalization scales are proposed tolerances. The all-borough New York row uses just the last three components equally weighted, substituting mean length because the municipal source supplies a mean. Missing entropy and median fields in that reference are unused placeholders. Dead-end share is reported separately because today’s town validator disallows degree-one street ends. The atlas’s alignment measure and four-way junction denominator serve a different purpose and should not be compared directly with this objective.

**Reference coverage.** The 28 primary comparisons use the published network where available, with separate entries for other geographic scopes.

- 22 come from [Geoff Boeing, Urban Spatial Order, Table 1, pp. 7–9](https://arxiv.org/pdf/1808.00600#page=7). The study uses simplified street bearings and length-weighted unsimplified segments. The renderer’s short curve segments contribute their physical length to the second measure. Manhattan is also evaluated independently. The boundaries used in this study vary by place.
- The municipal [U.S. network dataset](https://github.com/gboeing/street-network-analysis/tree/1373d4e612fa4f9cc65be7e2eb057e4c733acf78/cities-usa), row GEOID 3651000, supplies New York across the five boroughs. Its 90,011 street segments average 124.97 m. Do not assign Manhattan’s grid metrics to the entire city.
- Auckland, Fukuoka, Sapporo, Kuala Lumpur and Porto use newly measured central samples. The ten U.S. cities have extra central samples as well. Each 4 × 4 km window has a 350 m query margin. Collapse degree-two points before counting junctions, retain segments with both endpoints inside, and weight the simplified bearing by the chain length for the second entropy here. A city cut by water has less land in the window. A central sample cannot speak for the suburbs. The New York sample is centered on Lower Manhattan.
- [© OpenStreetMap contributors, ODbL](https://www.openstreetmap.org/copyright), queried through [Overpass](https://overpass-api.de/). The local study includes only derived indicators and sample definitions. `city_samples.csv` records the center, timestamp and counts. The public service returned HTTP 429 at Melbourne. Collection stopped, leaving the other 13 places with their published references. The calibration reruns offline. Do not automatically redownload the samples.

**What the score misses.** A single distorted grid can have the same entropy as five individually regular districts. A short road in an undersized model can match an alley-rich center for the wrong reason. Small test towns have far fewer junctions than the reference populations. A search can shrink the whole city because the number of blocks stays roughly fixed. Match extent, covered area, connected destinations, frontage feasibility and usable floors in the next version. Do not apply these parameter arrays to an existing built town without regenerating its lots and approaches. The original port’s shoreline, access and frontage experiments are separate from the 28-city optimizer.

### The next three experiments

1. **Make the target local.** Compare a center, prewar extension, station district, industrial belt and fringe separately. Sample equally sized, land-normalized windows and report uncertainty over several placements. Track the distribution of dominant bearings within 400 m windows and angular differences between adjacent windows. This distinguishes a collision of inherited grids from meaningless jitter. Hold total service area, access and population brief constant.
2. **Score roofs and voids.** Use public building-footprint statistics for coverage, height where available, perimeter compactness, party-wall fraction, contiguous frontage, median setback, gap lengths, court area and block-size distributions. Keep footprint coverage separate from floor-area ratio. Track where roofs, parking and trees taper into fields along road distance. Reserve uncultivable land before scoring empty space.
3. **Test from the airplane.** Render matched native passes at high cruise, approach and low oblique views in both directions. Mask water, vegetation, street surface and roofs separately. Compare patch-size distributions, silhouette breaks, long repetitive roof runs and changes in projected coverage frame to frame. Ask reviewers to identify a plausible market, freight district and urban edge without labels. Keep the baseline whenever improved geometry scores produce a less believable view.

## Landing the changes safely

| Order | Planned code seam | Exit condition |
|---|---|---|
| 1 | `PlanID`, `TownPlan` in Swift and first-class port export from `src/plan.mjs` | A single decorative draw, reversed enumeration or another camera changes no street, lot, building or roof identifier. Snapshot the previous version for comparison. |
| 2 | `RoutePlanner`, `RouteTests`, channel and port fixtures | Synthetic pond finds a dry path. Test a true channel, an estuary parallel to shore, a mountain pass and an impossible ramp. No over-grade intervals, illegal tier jumps or vessel collisions. |
| 3 | `StreetGraph`, `BlockExtractor`, `ParcelPlan` and two-bank district pilot | Every occupied lot reaches an eligible curb. No overlapping interiors, lost slivers or towers across arterial buffers. An edit on one bank changes only the affected frontage and routes. |
| 4 | `BuildingPlan` and Metal instance compilation | No exposed internal windows, unsupported wings or duplicated podium addresses. A consolidated pair keeps its old side walls or paving. Roof and shadow silhouettes agree across detail changes. |
| 5 | `CruiseColumn`, `CruiseTests`, two-dimensional streaming experiment | Compare shared vertices, normals, channels, IDs, gates and routes in both generation orders. Fly out, reverse after eviction and compare regenerated outputs. Track p50/p95/p99 generation and upload time, peak live bytes and frame stalls separately. |

Shadow-test the new planner against the existing fixed tour first. Enable it by generator version and district, with a complete old-plan fallback at a district boundary. Never mix new street geometry with stale buildings. Run multi-seed validation before expanding to the full cruise route.

## Reproducing the studies

The accompanying source lives in `~/code/estuary/research/Generation`. From the Estuary repository root on macOS with Swift and Node available, these commands write temporary analysis files and leave application sources intact.

```sh
study="$(mktemp -d)"
scripts="$PWD/research/Generation"
mkdir -p "$study/base" "$study/data"
git archive fd5cf26 Native src | tar -x -C "$study/base"
(
    cd "$study/base" || exit 1
    node "$scripts/Run.mjs" "$study/data" &&
    node "$scripts/Fit.mjs" "$study/data" &&
    node "$scripts/Analyse.mjs" "$study/data"
)
```

`Run.mjs` builds an instrumented scratch copy against the same Swift files as EstuaryKit, then runs the synthetic crossing and four modes for each seed. `Fit.mjs` compiles the isolated calibration experiment. `Analyse.mjs` checks replay, compares baseline maps, processes the original port and outputs the fieldbook, per-city results, parameters and audit metrics. These harnesses target the indicated revision. Review the injection points when the production source changes. They are deliberately outside the app target.

| Seed | Native town volumes | Same center cell after extra draw | Same town street records / original | Partitioned / bounded faces |
|---|---:|---:|---:|---:|
| 1847 | 11,562 | 2,338 | 4,256 / 4,256 | 560 / 869 |
| 31 | 11,528 | 2,208 | 4,224 / 4,375 | 602 / 909 |
| 712 | 11,377 | 4,038 | 4,285 / 4,285 | 577 / 879 |
| 2026 | 11,300 | 6,069 | 4,233 / 4,234 | 517 / 839 |
| 9013 | 11,633 | 7,758 | 4,106 / 4,315 | 576 / 876 |

The draw occurs immediately after recording the first `house()` volume in each town. Each baseline center counts as a match if the changed run contains any volume in the same rounded local x,z cell, even if its roof, height or use differs. A replay and a separate draw both produced byte-identical serialized street and volume records. No test claims full scene bytes are identical. Port-site fringe homes are excluded, accounting for 43 additional native volumes at seed 1847. Town street matches require the same ordered endpoints, width and tier. The port frontage counts use ordinary `block.parcels` records only. Cottages and special facilities have separate rules.

The parcel prototype walks the positive-area side of directed town edges. It accepts strictly convex rings with surviving usable frontage. After setbacks, each legal edge receives the area nearer its supporting line than the other legal street lines, capped at 28 m depth. Wider corner plots reduce slivers. Lots below 60 m², frontages below 10 m or blocks below 600 m² trigger a skip. On accepted faces, summed lot and garden area matches the inset block within 0.001 m² and pairwise lot intersection area is below that tolerance. These are geometric checks. A real project still needs hydrology, industrial, civic, rail, protected-land, detailed door access and building fit tests. In particular, the 79,832 grants are potential subdivisions, never a proposed building count.
