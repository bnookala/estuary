# Estuary

Estuary is a standalone Swift and Metal scenery engine for fictional flights. Its [Swift package](Package.swift) exposes **EstuaryKit** for a host such as Window Seat. A Mac viewer runs the engine locally. The package and app work offline. Neither requires a web view, Node, Blender or a map service.

![The procedural market town of Northmere and its station, seed 853347809](previews/Northmere.jpg)

## Fly on the Mac

With Xcode selected, run these commands from this checkout.

```sh
bash tools/build-mac.sh
open .native/Estuary.app
```

The viewer opens in **procedural cruise** with a fresh seed. The first camera searches for a metropolis in that world. **⌘N** rolls a new world. **Destinations → Unfiltered location** takes the first random coordinate, including wilderness or open water. The seed appears in the window title. To return to a world, set `ESTUARY_SEED` when launching the executable.

The original port and its 6 minute 4 second circuit are available under **Destinations → Load reference port and tours** or key **1**. Press **5** to return to the procedural seed. Run `.native/Estuary.app/Contents/MacOS/Estuary --reference` to start directly in the reference build. The optional seed argument to `build-mac.sh` sets that build's default.

| Mac control | Action |
| --- | --- |
| ⌘N | Generate a new procedural world |
| Lighting → Day, Dusk, Night | Switch the current view with ⌘⌥1, ⌘⌥2 or ⌘⌥3 |
| ⌘T | Hold above a nearby signalised crossing in a loaded metropolis. Press 5 to fly on |
| ⌘B | Open the [model reference viewer](#model-reference-viewer) |
| 1 | Load the reference flight from the selected town |
| 2 | Fly the 102-second port approach |
| 3 | Watch the tug reach the bridge in twelve seconds |
| 4 | Fly the 42-second north fork approach over the forest at Col du Lys |
| 5 | Start or resume continuous cruise at 250 m/s |
| 6 | Visit the port region airport in free flight |
| Destinations → Parks and recreation | Visit a generated recreation site on the fixed route |
| Destinations → Civic buildings and sports | Visit a generated school, service, venue or depot on the fixed route |
| Reference destinations → Cruise | Jump to the core, airport or station of a fictional region at one of nine real-world scales |
| 5 from a station view | Resume the flight. Time advances while the aircraft holds at the station |
| A / D or left / right in cruise | Steer the aircraft |
| W / S and Q / E in cruise | Tilt the view and change altitude. Drag for an independent view and scroll to change height |
| Left / right arrows | Previous or next town on the fixed route |
| Space | Pause or resume time |
| Minus / plus | Change speed from half to four times normal |
| Drag or scroll | Look around or move along the view direction |
| W A S D, Q / E | On the fixed route, fly freely, descend or climb. Hold Shift for triple speed |

## Reference tour

The original port and twelve additional settlements coexist on a single 55.3 km square terrain mesh. The outer shelf falls away into open water. The geography and itinerary are fictional, with fixed regional anchors. Swift varies the relief, surveyed blocks, individual buildings and vegetation with the seed. The original port comes from a separate asset and stays recognisable when the region changes.

| Town | Geography | How the city grew |
| --- | --- | --- |
| Estuary | River valley | Two banks meet at the old quays, rail yards and passenger terminal |
| Wheatland | Plains | A short diagonal main street gives way to farm loops and grain silos |
| Lake Orra | Lake basin | Industry lines the edge of a string of centres |
| Azhar | Desert | Shaded arcades enclose courtyards |
| Northglass | Snow country | Three stations attract dense clusters along a raised railway |
| Col du Lys | Mountains | Curved lanes branch from a winding main road in a forested valley |
| Alder Fell | Uplands | Neighbourhoods join a chain of high streets at staggered junctions |
| Belrive | Valley | Broad avenues cross older blocks and meet at monuments |
| Reedbank | Wetland | Separate market streets occupy raised ground between tidal inlets |
| Linden Sound | Tidal estuary | Apartments and schools share parkland |
| Dunehaven | Beach | Two street grids meet behind a coastal promenade |
| Far Lanterns | Islands | Two winding streets converge on opposite ferry landings |
| Cape Meridian | Rocky coast | Towers rise from stepped podiums on a narrow shelf |

| Azhar | Northglass | Cape Meridian |
| --- | --- | --- |
| ![Courtyards](previews/Azhar.jpg) | ![Snow country](previews/Northglass.jpg) | ![Coastal towers](previews/Cape.jpg) |

## Growing over generations

Each town starts with a few local destinations. The older market, railway settlement or ferry landing draws narrow plots and short frontages. Later subdivisions follow different bearings and larger plots occasionally replace a pair of older lots. Detached homes, gardens, workshops, mature trees and fragments of older streets survive between the busier centres. The engine computes this history when it builds the scenery. Population determines development. The metropolitan traffic timetable runs separately.

Reedbank informed the lot fitting and street hierarchy. The resulting towns keep their local forms, including Northglass’s rail line, Azhar’s courtyards, Cape Meridian’s podiums and the lanes that follow the bends at Col du Lys. The original port has six centres on the two banks. Its bridges, waterfront, landmark tower and rail corridor remain recognisable. The port’s authoring rules live in `src/plan.mjs` and the compiled asset is bundled with the native engine.

### How the native planner uses the studies

[![Matching flight views before and after the new native planner](previews/NativeComparison.jpg)](previews/NativeComparison.jpg)

[Surveys.swift](Native/EstuaryKit/Surveys.swift) selects a compatible street pattern by family and seed. The [39 fits](Native/EstuaryKit/Patterns.swift) draw on the [28-city study](research/Generation/README.md), which includes separate centre samples and Manhattan. Rebuild the lookup with `node tools/patterns.mjs` after changing the fitted data. These are statistical starting points for fictional places. The production planner keeps the settlement extent, adjusts spacing and local bearings, preserves transfer points and offsets some junctions. The fieldbook's trial scores apply only to the earlier experiments.

- **Ground.** The planner samples slope, excavation and low ground before extending the survey. It protects a graded strip beneath streets and lots, restores relief through unoccupied gaps and keeps Reedbank's inlets outside its levees. Local transects fit bounded grades to the old survey. Streets and fields take a cross slope. A building keeps its walls plumb and its foundation reaches the downhill corner.
- **Streets.** The planner tests a candidate graph before drawing it. It rejects crossing or overly steep changes and can fall back to a simpler connected survey. Regional routes which would need bridges or tunnels must go through the alternative searches. This is a bounded search.
- **Property.** [UrbanPlan.swift](Native/EstuaryKit/UrbanPlan.swift) follows directed street edges around a block and measures access over those streets. It clips each frontage against other roads and earlier claims. Joined grants retain their original street intervals and parent identities. Excess ground becomes yards, groves and fields. The mountain, high-street and ferry settlements use a separate bend-aware frontage pass.
- **Buildings.** A floor-area allowance by use favours reachable parcels for additional floors. Building plans fix orientation, setback, width, depth, floor count and adjoining walls before the renderer gets its meshes. Stepped towers, street walls, pitched roofs, plant rooms and gardens draw from the existing kit. The shader suppresses windows on adjoining sides and filters distant bays. The renderer uses viewing angle, resolution and elevation to choose detail ranges.
- **Original port.** Only the quay and its nearest inland street carry the river's full and partial bend. The asset supplies the street graph, centres, bridge approaches, Exchange block, rail and special uses. The Swift planner fills ordinary blocks on both banks. Changing the regional seed preserves the bundled port survey. At seed 1847, the two banks retain 1,673 earlier properties, including 163 mill parcels. A further 295 properties combine two previous holdings.

At seed 1847, the block planner produces 15,532 developed properties across the port and nine surveyed settlements. Of those, 1,504 combine two earlier grants. Of the 4,136 ordinary port properties, 1,168 face predominantly north–south streets. The separate ribbon settlements, scattered fringe homes and specialist port assets are outside those counts.

The fixed tour still uses predetermined sites. A global drainage graph, routable pedestrian networks and freight dispatch and full building collision checks against every specialist mesh remain open research tasks.

## Reading the landscape

| [Wheatland](previews/Wheatland.jpg) | [Alder Fell](previews/Alder.jpg) | [Col du Lys](previews/Col.jpg) |
| --- | --- | --- |
| ![Small town surrounded by fields](previews/Wheatland.jpg) | ![Clustered upland streets](previews/Alder.jpg) | ![Hillside roads](previews/Col.jpg) |

The **Destinations** menu shows the fictional catchment population, size class and density for each town. Fields and farm lanes reach into Wheatland. In Northglass, stations concentrate jobs and housing at three separate centres. In the uplands, shops line a main road and lanes branch off at different points on either side. Read the [layout notes and map references](research/SettlementLayouts.md) for the population bands, road hierarchy and land uses.

| Port outskirts | Reedbank |
| --- | --- |
| [![Shelterbelts and farmland beyond the old street survey](previews/Floodplain.jpg)](previews/Floodplain.jpg) | [![Market districts separated by a planted road](previews/Reedbank.jpg)](previews/Reedbank.jpg) |

![Forested creek and hillside town](previews/Creek.jpg)

At seed 1847 the native generator produces 12,832 building volumes, 5,839 town and fringe street segments, 12 streams and 574,820 forest conifers beyond the original port asset. One building may contain several volumes. The GPU draws terrain patches and progressively adds roofs, façades, entrances, tree crowns and roadside details as the camera approaches.

## Model reference viewer

Choose **Window → Model Reference** (⌘B) in Estuary, or double-click [view-buildings.command](tools/view-buildings.command) to start the viewer on its own. The launcher builds the Mac app if needed. With the app already built, the direct command is `.native/Estuary.app/Contents/MacOS/Estuary --building-viewer`.

[![The model reference viewer with apartments at seed 1847](previews/BuildingViewer.jpg)](previews/BuildingViewer.jpg)

**Buildings** offers 14 fixed shells. Choose a building and a neighbourhood, then switch between **Base**, **Composed** and **Compare**. The two panes share their camera. Drag to orbit, scroll or pinch to zoom, and use **Front**, **Top** or ⌘0 to reset the view.

Press **New variation** (⌘R) to roll a new seed. Click a pin to keep the current choice, or choose a finish directly from a menu or colour swatch. **Auto** releases that choice. To reproduce a design, use the same building, neighbourhood, seed and pinned values. Try **Apartments** in **Old town** at seed **1849**, pin the stone walls and change the neighbourhood to **Waterfront**.

**Sites** has a searchable collection of 45 full assemblies, including houses with gardens, schools, stadiums, stations, depots and power facilities. Compare the reference site at seed 1847 with another seed on the same plot. Site layouts follow the rules of each facility. For example, hotel wings can form a courtyard, while a court keeps its regulation markings. Site mode has a separate seed and omits individual façade overrides.

### Façades and neighbourhoods

[![Six apartment façades with their neighbourhoods and seeds](previews/Facades.jpg)](previews/Facades.jpg)

[FacadeStyle.swift](Native/EstuaryKit/FacadeStyle.swift) chooses from six materials, ten wall colours, six window patterns, four balcony settings, five entrances and four accent settings. The generator uses the purpose, street identity and local conditions, including density, employment, industrial land, inherited frontages and low-lying coastal terrain. Shops get glazed ground floors. Workshops favour daylight grids. Machine halls can carry the same cladding with no windows. The automatic choices leave balconies off hospitals and workshops.

[FacadeDetails.swift](Native/EstuaryKit/FacadeDetails.swift) fits doors, porches, railings, planters and awnings to the same bay spacing as the Metal windows. The viewer shows the full assembly. Streets use a smaller selection of projecting details where the frontage allows, and shade distant bays and rails directly on the wall. The city retains its own height, lot and roof constraints. Changes to the viewer affect the preview only. [See the details from four streets in the reference port](previews/StreetFacades.jpg). For eligible entrances on sloping urban frontages, the sill follows the ground at the door. The landing stays within the approved strip, with a gentle slope on its outer edge when space allows. A narrow [entry walk](Native/EstuaryKit/HomeFrontage.swift) can cross the remaining verge to the sidewalk on the original street. It checks both edges for obstructions and stays within the frontage and a 7% grade.

[StreetCourt](Native/EstuaryKit/StreetCourt.swift) measures how much of the entrance walk each finished stone panel covers. A complete forecourt needs only the door landing. Where the shader supplies a flat residential door, a single near-detail walk can connect the sill to a local or collector sidewalk across a gap of 1.2 to 10 m. The same grade and obstruction checks apply to these walks and to modeled entrances. Where a panel fails a slope or clearance check, the walk can still reach the sidewalk. A door can also lead to a public footpath if the full width of the approach fits its visible span after junction trimming. Detached houses facing those paths omit the front garage and driveway.

[EntranceGarden](Native/EstuaryKit/EntranceGarden.swift) groups low shrubs beside suitable residential approaches, leaving the landing, walking line and paved courts clear. [EntrancePlot](Native/EstuaryKit/EntrancePlot.swift) fits turf to the private frontage and a separate mulch bed under each group of shrubs. The survey samples the ground between roots, rejects paving and grade breaks, and keeps beds back from the sidewalk. A low companion crown breaks up the silhouette inside each planting footprint. Small shrubs must retain their entire footprint in the final clearance pass. Taller trees can lose part of their crown to make room for a street.

A residential approach at least 3.6 m deep can have grass even when there is no room for shrubs. If a projecting entrance cannot fit, the door drawn on the façade can still get a walk. Outside shared courts, grass can extend up to 6 m past either wall to meet the next garden at the surveyed lot boundary. This also works on streets with just one row of lots. A crossing on one side can leave the other side intact. On uneven ground the two halves can follow different slopes, with the join beneath the walk. If the sidewalk cuts across the end of a garden at an angle, the survey can shorten each half separately by up to 70 cm and recheck it. A lone half stays only if it surrounds a planting bed.

[EntranceRow](Native/EstuaryKit/EntranceRow.swift) compares the gardens along one side of a street. If a skewed curb would leave a step of more than 35 cm between the halves of a front garden, the entrance gets a stone court. [CourtEdge](Native/EstuaryKit/CourtEdge.swift) traces three lines to the sidewalk and checks the intervening ground for obstructions and changes of slope. It can extend the paving by up to 1.8 m along an angled edge. Where the survey fails, both halves stop at the shorter setback. The entry walk and planting beds stay in place.

Adjoining gardens can share a passage when the buildings stand at least 1.2 m apart and either both setbacks reach 6 m or the garden frontage runs for 50 m. In deep gardens with more than 2.2 m between buildings, the two neighbouring entrance walks set the width of the shared path. It ranges from 1.2 to 1.65 m. Two narrow approaches get stones with grass joints. Wider entrances lead to continuous paving. Each lot supplies its own share of the path on the existing ground plane.

Gardens on the same block share a grass colour. The [Metal shader](Native/Assets/World.metal) adds wear near the sidewalk and deeper green along the wall. The texture continues across adjoining front gardens and fades with distance. On some façades at least 14 m wide, low shrubs extend beneath the windows. The shorter bed stays in place if the wider bed would cross paving, occupied ground or a break in slope.

Within EstuaryKit this example keeps a shopfront and its awnings while letting the seed choose the other components.

```swift
let style = FacadeStyle.make(use:.shop, neighborhood:.oldTown, seed:1847,
    overrides:.init(entrance:.shopfront, accent:.awnings))
let model = BuildingUse.shop.model(style:style)
```

## Composing buildings and grounds

[![Thirty model studies at seed 1847](previews/ModelKit.jpg)](previews/ModelKit.jpg)

[SiteModel](Native/EstuaryKit/SiteModel.swift) assembles parts in local metres. The entrance faces −Z and X runs along the frontage. `append` places an entire child at an offset, height and angle. `emit` rotates the result onto the site and carries the local grades through each part. Pool decks stay level. A seed fixes the choices so returning to the same site reproduces the design.

[FacilityPlan](Native/EstuaryKit/FacilityPlan.swift) first finds a buildable rectangle with a path or driveway to a surviving street. The uses that fit compete according to terrain, nearby households, jobs, transit and industry. For example, a hotel needs a busy district. The final hotel design depends on both the lot and nearby buildings. Data centres need gently graded industrial land. Schools add bus loops, parking, courts and pitches as space allows. Single-family homes and their gardens use the smaller individual lots. [Compare the same lots across four seeds](previews/ModelVariants.jpg).

[CivicDistricts](Native/EstuaryKit/CivicDistricts.swift) ranks eligible sites after parks and street entrances have been surveyed. Schools favour residential streets near parks. Hospitals require a collector, campuses need an employment or transit centre, and hotels favour busy blocks. Schools encourage housing on nearby parcels. A hospital or campus can support shops and taller buildings along neighbouring main streets. A wide campus keeps its pedestrian gate and adds a separate parking entrance only where the road frontage, slope and clearances allow one.

[CivicStreet](Native/EstuaryKit/CivicStreet.swift) checks the surrounding neighbourhood before committing a large site. Facing blocks count only when they share a stretch of surviving street. A station can attract visitors, but a hotel also needs local employment and nearby development. A quiet neighbourhood can keep its ordinary residential lots. A modest commercial street can support a two or three storey inn with a garden. On dense main streets the same hotel programme can use a courtyard or stepped upper floors. Hospitals in low districts keep the helipad and ambulance bays on a lower building.

[BuiltFrontage](Native/EstuaryKit/BuiltFrontage.swift) makes a second pass after the private lots survive grade, rail and pavement checks. It measures buildings within 80 m of each school, campus, hospital or hotel, giving extra weight to those opposite its entrance. A small tile-local index accumulates counts by height. With at least four observations the weighted median and upper quartile guide the design. A single tower among houses has little influence. On sparse streets the earlier demand estimate still applies. The survey uses floor estimates from the main building volumes and treats terraces as continuous frontage. It does not measure exact occupancy or model traffic.

[BlockFrontage](Native/EstuaryKit/BlockFrontage.swift) looks for buildable land along angled streets in dense districts. A second row on a skew block starts beyond the first row’s 55 m allotment and a 2 m buffer. A short, vacant end can yield the plot to a longer side street. At a tapered corner the house can narrow within its own title, with a lower height limit on the smallest lots. Each extra entrance needs a nearby finished local or collector street, and the building still passes the street, water, slope and rail checks. Parks, civic sites, industrial blocks, remnants and outlying neighbourhoods keep their existing subdivision rules.

[StreetWallSetback](Native/EstuaryKit/StreetWallSetback.swift) keeps the street entrance and steps back the upper floors of taller apartment buildings. The survey holds one building until it knows which neighbour survived on each side. A lower building within 9 m can set the height of the street wall and pull the upper floors away from the shared boundary. When neighbouring rooflines differ by two or more storeys, the ledge meets the lower roof and the taller side stays flush. Between similar rooflines, two setbacks leave at least 70% of the original width and at least 10 m of usable floor. The last building on each frontage looks back along its own street. Roof bays stay on the smaller footprint, and shop glazing stays downstairs.

[ApartmentStack](Native/EstuaryKit/ApartmentStack.swift) can recess individual corners above that street wall. A plate at least 18 m wide and 14 m deep with four or more storeys left above the ledge has room for a wing. The side nearest the lower roof gives up its front corner first. On wider buildings a second wing can recede on a later floor, from the street or the courtyard. The centre keeps at least 12 m of width and carries the roof bays. Each wing steps inward on whole storeys within the approved footprint and height. The base geometry retains the silhouette as the camera recedes. [ShoulderGarden](Native/EstuaryKit/ShoulderGarden.swift) furnishes some of the terraces with a low parapet, seating and planting at close range. A glazed door occupies one full window bay at the rear of the deck, with a threshold and lintel. This also works when the wing faces a courtyard.

[SteppedRoof](Native/EstuaryKit/SteppedRoof.swift) chooses a covering for the crown and both wings using the neighbourhood, street and parcel. Most buildings inherit a street finish. Independently refitted roofs can have a muted patina, zinc or bronze finish. In old towns and garden suburbs, the zinc weathers toward the local slate or warm stone. Separate parts of the parcel key select the refit and the material. Terrace floors and ledges share a stone finish. Each block carries the colour and surface type in the unused second skew component. The detailed Metal renderer uses these values to draw the roof seams or paving. The distant city map chooses the closest available ink without increasing the atlas size.

[StreetCourt](Native/EstuaryKit/StreetCourt.swift) measures each finished building against its original lot lines. Neighbouring urban buildings can share a paved passage up to 8 m wide. Wider gaps can have planted margins. Opposing rows share only the overlap of their lots, and each retains its own loading apron. Rear gaps up to 12 m can take a paved alley. In deeper gaps up to 72 m, a clear run of at least 9 m can support a garden with walks along both ends. Finished streets interrupt the court. On sufficiently wide, gently sloped garden strips behind mixed frontages, a shade tree can shelter a bench beside a hedge. The survey checks that the lawn is continuous and clear of crossings first. Where a shop faces the back of a private house, a planted strip can join the garden at the property line. The shop keeps its own sidewalk approach even on a mostly residential block. Two private gardens can share a narrow strip along their rear boundary only where both lawns reach it. This check uses the fitted grass panels after clipping against roads. [CornerGarden](Native/EstuaryKit/CornerGarden.swift) clips the end of a block against private gardens on either side of the court.

[ShopFront](Native/EstuaryKit/ShopFront.swift) fits individual glazed entrances and awnings to shops on the walk to civic entrances. In dense neighbourhoods, jobs, station access and through streets can also support a shopping row. The survey checks both ends of each frontage against the finished sidewalk before extending the treatment to those shops. A paved roof terrace can carry a raised bed, a planted corner or two gardens separated by an open aisle. The stair door retains a clear landing. Some terraces have room for a bench.

[BlockGreen](Native/EstuaryKit/BlockGreen.swift) revisits vacant land after streets are built. These parcels have no vote in street generation. A flat, enclosed site with at least three paths to pavement can host a garden, a court or a square. The survey tries the wider end of a triangular lot and can reduce the site to clear a realigned street. [ParkVerge](Native/EstuaryKit/ParkVerge.swift) carries planted areas to the sidewalk on terrain-following panels. [CivicVerge](Native/EstuaryKit/CivicVerge.swift) uses the same boundaries for schools, campuses, hotels, libraries and hospitals. [CivicSideGate](Native/EstuaryKit/CivicSideGate.swift) locates clear aisles in the assembled hospital parking lot and connects school forecourts, visitor parking and campus walks to surviving side streets where grades allow. On tapered civic plots the planner looks inward from the curb for small pockets of shade, leaving room for footpaths and existing trees. Longer hospital walks can fit a gently graded seating area between the trees. Larger libraries gain planted entrance beds and a rear path from the reading room to two shaded seating areas. Fire stations can widen their driveway to suit the truck bays when the approach is short, straight and clear of other streets. A flush strip follows the sidewalk across the full width of the truck exit, with the same slope as the rest of the driveway. At playgrounds, grass follows the block boundary. A clear aisle between trees can connect a second gate to the side street, with seating where the slope and width permit. The bench favours the inner section of the walk near the play equipment when it clears the trees, equipment and paths. Where a planter beside a playground bench has enough clearance, a small tree can shade the seat without blocking the path.

[ParkTerrace](Native/EstuaryKit/ParkTerrace.swift) looks for a clear bay beside the main path of a square or garden. It leaves the central basin and perimeter walk open. Larger spaces can pair sheltered seats with an open bench across the square.

[ParkingModel](Native/EstuaryKit/ParkingModel.swift) reserves marked bays and 6 m driving aisles before planting a standalone lot. The lawn follows the surveyed curb around the entire block, including narrow wedges beyond the last tree. Trees separate rows of parked cars from outer walks. Where a side street is close enough, a path connects one of the actual aisles to its sidewalk. [ParkingFrontage](Native/EstuaryKit/ParkingFrontage.swift) tries to shorten driveways over 8 m on standalone metropolitan lots. After the block use is chosen, it moves the whole lot toward its street, sliding along the curb only as far as the corners require. It aims for 5.5 m, tries smaller moves where necessary and keeps the original plan if the new position fails any parcel, clearance, spacing or grading check. Bay layout and lot dimensions stay fixed. [ParkingGrove](Native/EstuaryKit/ParkingGrove.swift) shades deep rear lawns in dense districts with small groups of trees along the opposite sidewalk. On large angled plots, a second group can follow the side street while leaving an opening between the canopies. Shared lots within civic compounds retain their service access. [SchoolModel](Native/EstuaryKit/SchoolModel.swift) fits shade and seating around pedestrian entrances and bus loops. At compact schools the entrance walk continues to the street on a solid base. A two-metre strip of grass slopes toward the verge where the terrain allows.

[HomeApproach](Native/EstuaryKit/HomeApproach.swift) fits a detached house’s porch walk separately from its driveway. The survey checks the centre and both edges against terrain, other paving and parcel boundaries. At a narrowing street it can retry a rejected walk if the full width of its tip lands on the sidewalk outside the traffic lanes. It can also shorten the overlap by 35 cm. The combined grade across and along the walk must stay within 7%. On either side of a change in level, the walk can end in up to seven treads.

[HomeBorder](Native/EstuaryKit/HomeBorder.swift) tries both sides of selected porches for a short planting bed, even where a full garden would be too wide. It checks garage clearance, paving, boundaries, grade and the ground under both shrubs. In Metal, small walks can have brick, stone or concrete finishes. Wide drives have slab joints and faint tracks.

[HomeGarden](Native/EstuaryKit/HomeGarden.swift) fits a planted front garden around the actual house entry and garage in mixed urban rows. A projecting wing can leave a strip between the garden and the wall. Grass follows the recessed wall around the porch and driveway, with the same slope as the front lawn. Walks step up to raised porches. On paired streets, narrow side gardens extend to the property line and can meet the front lawn at the sidewalk. Each side passes its own checks for terrain and curb alignment. [GardenEdge](Native/EstuaryKit/GardenEdge.swift) adds hedges and trees behind deep private yards. Planted edges can reach the sidewalk while trees and buildings keep their setbacks. On planar ground the renderer combines adjoining lawn panels after checking each piece for exclusions.

The metropolitan survey checks each civic driveway’s centerline against finished pavement up to the destination sidewalk. A shorter building pad can give a steep approach more room on its own land. The planner checks the use, access and grade again before accepting that change. Near runways, each rotated building footprint uses the lowest permitted height across its full extent so a roof over a side wing stays clear.

[StreetFan](Native/EstuaryKit/StreetFan.swift) detects a short collector stub between three streets that turn sharply back toward each other. When the adjacent streets line up, the planner checks a replacement T-junction and a possible continuation against the terrain, reservations and surrounding network. If the junction fails these checks the original roads remain.

[StreetHotel](Native/EstuaryKit/StreetHotel.swift) divides a long hotel into stepped wings framing a glazed entrance. The depth of the court determines whether a pool fits at the rear or on a lower roof. A residential edge can retain a garden inn. Taller neighbourhoods support stepped hotel towers. Broad urban schools can face the street with a reading room linked above the walk. Wider clinics wrap around a planted courtyard and smaller ones can set their upper floors back. Nearby storeys and lot depth influence the choice of a clock gate, teaching hall, shops or gallery at a university. Joined shop roofs follow their former title boundaries. [CivicApproach](Native/EstuaryKit/CivicApproach.swift) checks the plot edges and drive clearances before planting long approaches or the unused corners of irregular lots.

[CivicFrontage](Native/EstuaryKit/CivicFrontage.swift) follows the street from a public entrance. Shops and flats concentrate along continuous walks to a campus or hospital. School approaches favour housing. A gap in the street cuts off this extra influence even when two parcels are close in a straight line. Where a second approach fits, school traffic enters beside the marked crossing and a separate hospital walk reaches the public street. Where it does not fit, the entrance stays shared.

[TownFacilities](Native/EstuaryKit/TownFacilities.swift) also considers settlement size and estimates the lengths of residential and commercial frontage across the street. A small village can support an elementary school or library. A university competes for land only in a city or metropolis. Each 32.768 km tile compares its metropolitan candidates against the town facilities already placed there. Minimum distances between facilities of the same kind include 465 m for hotels and 5.6 km for campuses. These are layout rules. They do not estimate enrolment, traffic or service capacity. Spacing can be closer across tile boundaries.

[SchoolModel](Native/EstuaryKit/SchoolModel.swift) uses the space behind elementary classrooms for a covered teaching area and eight raised beds where the play yard leaves enough room. A high school with a wide apron between classrooms and pitch can have two team shelters beside the exit. [RoadDepotModel](Native/EstuaryKit/RoadDepotModel.swift) gives bus and taxi yards a pedestrian crossing to dispatch, distinct loading and parking surfaces, and solar panels above the service bays.

Within EstuaryKit a caller can also choose the use directly. For example, these two plans keep the baseball diamond the same size. The wider parcel has room for a basketball court and visitor parking in the side strips.

```swift
let compact = Facility.baseball.model(width:80, depth:78, seed:15)
let wide = Facility.baseball.model(width:160, depth:78, seed:15)
```

[![Generated sites in their neighbourhoods](previews/ModelSites.jpg)](previews/ModelSites.jpg)

Passenger stations share platform components. Train depots occupy two storage sidings in a freight yard. A metro line can extend one pair of terminal tracks to a maintenance shed if the ground and clearances permit. Parked vehicles illustrate the use of each site. The generator does not dispatch depot vehicles or simulate utilities. Wind farms use exposed ground outside airport approaches. Low-head dams span suitable river sections and leave the water simulation unchanged.

### Roof shapes and finishes

[![The same three sites before and after varying the roofs](previews/Rooftops.jpg)](previews/Rooftops.jpg)

[RoofModel.swift](Native/EstuaryKit/RoofModel.swift) fits one roof at a time to the footprint and height allowance of a wing. The ridge usually follows the longer side. A school can combine a barrel vault over the gym with a planted classroom roof. A workshop can repeat short gables or use a sawtooth roof. Raised windows, solar panels and planted beds turn with the roof. The generator keeps a level surface where the building needs a pool, a helicopter landing area or mechanical equipment.

Roof choices use stable site and street identifiers. This lets neighbouring homes share slate, clay or weathered metal while varying pitch, ridge direction and detailing. [Eight homes on one street](previews/RoofStreet.jpg) show the result. For a custom wing inside EstuaryKit, append a roof at the wall height, using the same dimensions and rotation as the walls.

```swift
var wing = SiteModel(width:28, depth:14, seed:1847)
wing.box(0, 0, 0, 28, 8, 14, 0xe4cfb4, 19)
let roof = SiteModel.roof(width:28, depth:14, seed:wing.seed,
                          form:.monitor, color:0x49776a, limit:3)
wing.append(roof, at:0, 0, y:8)
```

After building the Mac viewer, use these two passes to inspect isolated assemblies and the sites selected in the generated world. Which sites appear in the second pass depends on the seed.

```sh
ESTUARY_SEED=1847 .native/Estuary.app/Contents/MacOS/Estuary --models .native/model-stills
ESTUARY_SEED=1847 .native/Estuary.app/Contents/MacOS/Estuary --commons .native/site-stills
```

## Parks and recreation

| The athletics ground in Linden Sound | The central transfer in the Tokyo-scale city |
| --- | --- |
| [![Running track](previews/Athletics.jpg)](previews/Athletics.jpg) | [![Metro interchange](previews/MetroRail.jpg)](previews/MetroRail.jpg) |

[PublicSpace.swift](Native/EstuaryKit/PublicSpace.swift) reserves recreation sites before private frontage is allocated. Buildable space, neighbourhood density and collector access contribute to the score. The best sites within walking distance compete. Both the fixed block surveys and cruise districts use the same fit against the street setbacks. The planner samples inside the proposed site, rejects excessive grading and requires a gentler surface for sports. Existing groves and the original specialist port parks remain separate.

[Allotment](Native/EstuaryKit/Allotment.swift) keeps a cross path between four quarters of a community garden. Each has its own beds and paths. Tool sheds and greenhouses face the central paths after a check for obstructions. [PlayingFields](Native/EstuaryKit/PlayingFields.swift) fits spectator aisles and stands outside the baseball dugouts. A large diamond can accommodate a visiting section across the field.

The seed 1847 fixed route receives 69 new sites. These include three athletics grounds, 17 football pitches, 20 tennis complexes, four basketball courts, five civic squares, 14 gardens and six allotments. Metal draws lane and court markings, worn asphalt, allotment rows and paving joints in local metres. The final road and roof coverage helps distinguish paved areas from unbuilt ground in cruise. Woodland planting happens after public sites and railway land are reserved.

## Continuous cruise

![A lakefront metro from the streamed flight](previews/Metro.jpg)

Fly on any heading. A/D or the arrow keys turn the aircraft. Drag to look out either side. The six procedural destinations scout existing geography in the current world. They only set the camera. The reference tour has a separate set of benchmark flights.

### What a seed controls

1. [WorldGeography](Native/EstuaryKit/WorldGeography.swift) evaluates continent shelves, mountain belts, watershed divides, descending trunks and tributary beds, moisture, snow, aridity, fertility and mineral potential in global metres. The terrain exists before a settlement is proposed. [Hydrology](Native/EstuaryKit/Hydrology.swift) fills depressions on overlapping elevation windows, routes water to descending neighbours and accumulates upstream area over 22 steps of a 512 m grid. The pre-development watershed drives channel width, bank vegetation and inland pools. The later survey rounds bends and can divert a river around a town or airport. Inland water and land use the same 64 m triangle grid for rendering and clearance checks. A shared sea plane covers tidal water.
2. [SettlementAtlas](Native/EstuaryKit/SettlementAtlas.swift) compares viable sites, resource access, gradient and competition from neighbouring basins. A region can have no capital. A tile can have no towns, one town or two. The origin uses the same rules. City scale influences the density envelope and architectural vocabulary. Regional job centres, settlement names, local populations and possible airfields come from the seed and site. An airfield needs a town connection to be built.
3. [WatershedRoutes](Native/EstuaryKit/WatershedRoutes.swift) surveys passes from both sides using the original settlement bids. Terrain cost, demand and local access determine which passes exist. [RouteContinuity](Native/EstuaryKit/RouteContinuity.swift) checks the graph from boundary and airport gates to a local street in each town. [StreetNetworkMap](Native/EstuaryKit/StreetNetworkMap.swift) splits at-grade intersections, searches for short dry collector links, then prices short inland bridges for remaining isolated districts. A second search tries longer, graded connections to upland districts, while a local search checks whether a river or railway forces a long detour. Jobs and housing demand help rank the extra spans. A crossing in projection cannot create a junction on a flyover. `EstuaryCruise.streetRoute(from:to:maxSnap:)` searches the currently loaded network in world metres. A nil result can mean missing tiles, a distant endpoint or a physically separate district. The sweep reports the share of metro street length reaching the regional network within tiles that have an intercity pass.
4. [WorldValidation](Native/EstuaryKit/WorldValidation.swift) inspects the CPU bake before the Metal buffer is allocated. It checks tile slices, finite geometry, 7% road and 3% rail grades, bridge clearance, promised passes, rail endpoints, surveyed parcel access and overlap, runway grades and approach heights. A 70 m industrial setback is a planning target and is reported separately. A rejected layout can be surveyed again deterministically. Four failed attempts reject the tile with the seed, coordinates and reasons. An unresolved pass cannot silently become a dead end.

[Waterfront](Native/EstuaryKit/Waterfront.swift) surveys the actual shoreline and nearby development after streets and buildings are in place. Developed marine frontages can receive promenades, paths, shore gardens, recreation courts, concession plazas, beach furniture and piers. Exposed wild coasts get sand or rock clusters. Inland lakes and ordinary riverbanks do not receive the marine kit.

At a river mouth the sea and river can cut through the same triangle at different heights. [Waterfront](Native/EstuaryKit/Waterfront.swift) traces both intersections, clipping each where the other water surface is higher. Both ends of the quay follow the local level with 1.55 m of freeboard. The survey rejects grades over 5% and checks the centre and both sides for high water, obstructions and terrain. [PierHead](Native/EstuaryKit/PierHead.swift) checks the gangway and lookout corners. At an accepted pier the promenade leaves an 8.7 m opening and a covered aisle between two kiosks leads to the end railing. Each support reaches the local bed. [QuayLanding](Native/EstuaryKit/QuayLanding.swift) cuts the start of the path to match the landward edge of the deck and checks both outer grades against a 6.5% limit. Beach umbrellas require dry sand under the seat.

[InlandWater](Native/EstuaryKit/InlandWater.swift) passes the terrain’s marine sand and rock flags to Metal alongside water depth. This lets tidal shallows match their banks while inland rivers retain their freshwater colours. On cultivated lowlands, [Woodlands](Native/EstuaryKit/Woodlands.swift) thins scattered firs on level ground while retaining trees along streams and slopes. The viewing distance and screen footprint determine how much detail remains visible in planting rows, turning strips and wheel tracks.

The water model is a bounded drainage survey. A broad, deep submerged shelf seeds the marine flood, which is limited to 24 neighbour steps. Lake stage includes an allowance for sub-grid spillways. The survey traces dominant feeders up to four cells above the perennial threshold, narrows the spring and cuts through intervening spurs. Shallow water reveals the streambed. Narrow channels and inlets can still look angular at 64 m spacing, and engineered aprons may cover water. There is no time-varying fluid solver. Some separated street clusters have no affordable grade-compliant crossing in the current search radius.

In cruise mode, the settlement atlas initially estimates demand from elevation, terrain and access. The tile then checks proposed towns and airfields against the actual lake levels from [Hydrology](Native/EstuaryKit/Hydrology.swift). If a site falls inside a lake, the planner ranks dry sites from the same survey, extending the search by up to 64 candidates when necessary. A flooded airfield can be omitted. Both neighbours retain the same road and rail passes. The finished tile still has to pass the usual grade, water and connectivity checks.

### From street surveys to rendered junctions

[StreetFrontage](Native/EstuaryKit/StreetFrontage.swift) compares local road widths, bearings, block depth and the surviving routes around each parcel. It can retire a redundant return, close a missing section of collector, combine closely spaced tees, or round a two-arm bend. New alignments must clear the terrain, existing streets and rail reserves. The network receives the curved centrelines before it plans regional connections. A block that loses its frontage can reuse lots along surviving streets. Recreation sites can try a smaller footprint when an approach clips a corner, subject to the same minimum dimensions, obstruction and slope checks.

After moving a junction, the planner checks both ends of the affected streets again. A long residential frontage can keep its original bearing while the final metres curve to a new tee. [StreetTriangles](Native/EstuaryKit/StreetTriangles.swift) identifies redundant diagonals between crowded junctions. The diagonal can disappear only when the other two sides provide a short route and the diagonal has no protected building frontage. A pointed residential return can instead end in a turning court. Trees favour the inland side of waterside courts.

[StreetCrossing](Native/EstuaryKit/StreetCrossing.swift) can replace a cluster of angled approaches with a single crossing and two side junctions. [StreetTerminus](Native/EstuaryKit/StreetTerminus.swift) counts homes on partial blocks when deciding how to end a street. [HomeFrontage](Native/EstuaryKit/HomeFrontage.swift) measures each approach against the remaining curb. Changes in carriageway width can extend across several terrain segments so the pavement and centre line follow the whole transition.

[BridgeAlignment](Native/EstuaryKit/BridgeAlignment.swift) checks whether a bridge beside a recreation ground can continue across open land to a junction that already leads to an avenue. It retains the cross street, converts the former park lane to a path and removes its curb from the lot survey. The through approach carries the collector width to the avenue. [MountainAccess](Native/EstuaryKit/MountainAccess.swift) looks for safe access points along long mountain roads. Each new tee uses an existing profile sample, with at least 300 m between junctions on the pass. The joining road must fit the 7% grade limit and stay clear of waterways and other transport corridors.

A short triangular route into a bridge can force a right turn immediately followed by a left. When the opposite edge already carries a public walk, the planner tests a shorter curved collector along that edge with continuous sidewalks. It preserves both end junctions and the deck. It declines the change if the old streets serve lots, the bend would conflict with another route or a terrain check fails.

[StreetMouths](Native/EstuaryKit/StreetMouths.swift) uses connected arms, their widths and their approach angles to open the sidewalks on the correct sides of each intersection. The Metal road materials carry those cutbacks on each short terrain segment. When two junctions overlap, the opening can continue onto the next straight segment of the same width. Its length decreases by the distance travelled along connected street segments, with a separate cut for each curb. A grade-separated crossing leaves the street below intact. [RoadsideTrees](Native/EstuaryKit/RoadsideTrees.swift) checks tree trunks and crowns against the completed road, rail and building footprints before baking the distant city.

The review app supplies camera poses and records preferences. World generation reads neither the feedback database nor the comparison images. To check a change, replay the reported location, then run a fresh batch with no batch seed. Keep the printed batch seed so the same set of worlds can be compared after the next change.

### Street traffic and crossings

In a metropolis, choose **Destinations → Watch a nearby crossing** once the streets have loaded. The clock keeps running while the camera holds above the road. Use Space to freeze a signal phase, scroll to change height, or drag to look across the junction. Choose a different light in the Lighting menu. The Model Reference window has its own lighting selector.

[TrafficJunctions](Native/EstuaryKit/TrafficJunctions.swift) uses the final surveyed arms and curb setbacks. Wide intersections get signals. Smaller ones use priority streets with side-road stops or an all-way stop. Footpaths, short approaches and overlapping roads without a shared node do not receive signals. The 60 s signal cycle gives each direction 24 s of green, 3 s of amber and 3 s of clearance. Pedestrians on selected zebra crossings walk during the perpendicular green.

[RoadTraffic](Native/EstuaryKit/RoadTraffic.swift) schedules left-hand through traffic on straight metropolitan road runs. Vehicles brake, dwell at stop signs, wait for protected gaps, and clear both walks before conflicting traffic enters. Their height follows the graded road strips. Each lane has a repeatable schedule, so pause, seeking and changing the camera do not advance a separate simulation. The eight models use detailed wheels, glass and lamps up close and simplified silhouettes at medium range. Individual vehicles are culled at 1.25–4.3 km slant distance depending on resolution and zoom.

The schedules reserve time instead of sensing live queues. Routes end before dead ends, bends and tile seams. Turning, lane changes, interacting with other road networks and continuous trips between regions remain open. Reference port and airport vehicles keep their authored paths. At cruising altitude the aerial renderer combines street and building illumination over the pixel footprint.

For a repeatable set of close and overhead views, run the following after building the Mac app.

```sh
ESTUARY_SEED=93180043 ESTUARY_LIGHTING=night .native/Estuary.app/Contents/MacOS/Estuary --streets .native/crossings
```

### Capture an intercity flight

```sh
bash tools/build-mac.sh
app=.native/Estuary.app/Contents/MacOS/Estuary
ESTUARY_SEED=93180043 ESTUARY_PAIR=0,0,1,0 "$app" --journey .native/intercity
ffmpeg -framerate 24 -i .native/intercity/Flight-%04d.jpg -pix_fmt yuv420p -c:v libx264 -crf 17 .native/intercity.mp4
```

This example flies from Kingsfield to Dunmere. Omit both environment variables to scout a new world. The optional pair gives adjacent tile coordinates `x1,y1,x2,y2`. The camera eases along one continuous airborne path while the renderer loads and evicts tiles. The capture writes 1,920 frames for an 80-second time-compressed flight. Set `ESTUARY_FRAMES=15` for a quick survey. `cameras.json` contains the flight track. The separate `road.json` contains a connected road path between town centres, in east/south metres. The command fails if it cannot verify the connection, including after a survey retry changes a town.

The [local review app](tools/review/README.md) compares matched cameras in the browser. Each vote or note updates a private SQLite database and prioritizes cameras for the next native replay. Run `tools/review/open.command` on a Mac after registering a set. An offline HTML comparison remains available for sharing.

### Replay a flight or a failure

```sh
app=.native/Estuary.app/Contents/MacOS/Estuary
ESTUARY_SEED=853347809 "$app"
ESTUARY_SUBJECT=anywhere "$app" --explore .native/unfiltered
ESTUARY_SEED=853347809 ESTUARY_SUBJECT=town "$app" --survey .native/northmere
tools/sweep-worlds.sh --plans 16384 --tiles 128 --regressions
tools/sweep-worlds.sh --replay 911549083 553 -553
```

[WorldSweep](tools/WorldSweep.swift) counts each kind of facility in the finished tiles, including sites with measured neighbours, street-front hotels, planted approaches, low-rise variants and separate school and hospital entrances. It checks the separation and direction of the extra entrances. It checks that hospitals have collector frontage and compares distances between sites of the same kind, including pairs on opposite sides of the town and metropolitan planning areas within a tile. Schools of different levels must also be at least 460 m apart.

The native capture modes log the world seed, aim, tile indices and validation results. `--survey` saves the first, middle and last views. `--explore` writes 192 full HD frames for an eight-second pass at 24 fps. A fresh seed is chosen unless one is provided. To replay these flights, set both environment variables.

| ESTUARY_SUBJECT | ESTUARY_SEED | Camera |
| --- | --- | --- |
| coast | 3450153905 | Metropolitan waterfront |
| city | 193191903 | Downtown and commuter rail |
| town | 853347809 | Northmere and its fields |
| mountains | 2660494992 | Snow line |
| airport | 4029975910 | Terminal approach |
| anywhere | 2612334771 | Open water |

[WorldSweep](tools/WorldSweep.swift) exercises the same native generator without a GPU. Half the fresh draws are unfiltered and the others seek populated sites when possible. It reruns the settlement survey, checks the completed tile and compares every edge height with the original geography. The [workflow](.github/workflows/world-sweep.yml) runs shorter checks on relevant pushes and pull requests and a larger daily batch. It preserves replay commands and failure logs. Add a failing seed and both tile indices to the regression list before changing the planner. Random sweeps provide evidence for the sampled cases, with no guarantee for all inputs.

### Checks from the procedural release

Four local batches of 16,384 surveys and 144 fresh bakes covered 65,536 random planning cases and 576 random full tiles. Each batch also ran the six regression tiles then in the suite. All 600 bakes passed publication, one on its second survey. Maximum measured grades were approximately 6.99% on roads and 2.99% on rail. The retry is now a seventh regression case. Reproduce a batch with `--seed` and one of the following batch seeds.

| Batch seed | Fresh bakes | Retries | Warnings | Rejected tiles |
| --- | ---: | ---: | ---: | ---: |
| 16747612148698015849 | 144 | 1 | 0 | 0 |
| 6310485225744253118 | 144 | 0 | 0 | 0 |
| 1801026832593080721 | 144 | 0 | 0 | 0 |
| 15824317228218037881 | 144 | 0 | 0 | 0 |

[ExplorationTests](Native/Tests/ExplorationTests.swift) renders a sea-only tile and verifies a populated tile regenerates byte-for-byte after eviction. [WildSeamTests](Native/Tests/WildSeamTests.swift) compares independently built terrain and infrastructure at a planning-region corner. [BranchServiceTests](Native/Tests/BranchServiceTests.swift) compares the clocks and positions of train cars passing from a terminating branch to the next square.

The four consecutive unfiltered flyovers used `ESTUARY_SUBJECT=anywhere` with seeds `4241397839`, `2248145559`, `4003454202` and `3355866405`, in that order.

### Streaming and eviction

[Cruise.swift](Native/EstuaryKit/Cruise.swift) stores the aircraft in double-precision metres east and south. Each 32.768 km square has a local Metal origin. A serial background worker prioritises visible squares within a 13.8 km horizontal horizon, keeps a 3.4 km margin for turns and looks up to 22 seconds or 12 km along the velocity vector. The candidate set stays inside a 3 × 3 neighbourhood. A turn or jump supersedes queued work. Eviction removes the cache's strong reference, while submitted commands retain the memory they still need. Revisit a coordinate to regenerate the same scenery. Inputs are bounded to ±10¹² m on either axis.

Adjacent regions choose a shared crossing independently of the order in which they load. Secondary north–south links use a subset of dry passes. If a direct approach is infeasible, the planner can branch from a previously surveyed road or try another town survey. Terrain heights, normals, colour and development use world coordinates at the boundary.

### City scale and terrain

[The scale study](research/MetroScale.md) compares published built-up areas, satellite imagery and three independent calibration checks. A 163.84 km square planning region spans 25 streaming squares. The [regional growth pass](Native/EstuaryKit/RegionalGrowth.swift) settles job centres over four generations, favouring accessible terraces and weighing terrain and water on links to earlier centres. Independent satellites can grow away from a main corridor. Outside the reference destinations, neighbouring regions compete for growth. A large city can give way to a county or a market town. The nine references are Chicago, Los Angeles, San Francisco Bay, Seattle, Tokyo, Osaka, Sydney, Melbourne and New York. Their coastlines and street plans are fictional. The reference area guides development potential before streets, slopes and parcels are evaluated.

[![Before and after, Tokyo-scale streets](previews/MetroSurveys.png)](previews/MetroSurveys.png)

The left plan shows a defect in the former grid. The same sine waves and smooth displacement field affected whole rows of intersections. On the right, [CitySurvey.swift](Native/EstuaryKit/CitySurvey.swift) partitions the land into districts. An old route can cut a district in two. Local surveys choose their own bearings, sometimes taking a cue from the terrain or an earlier route. The planner splits a street wherever another street meets it, so a continuous line can receive many T-junctions. A planned cross street may pass through several blocks. Narrow paths can connect neighbouring park parcels. Gold shows wider roads, mint shows local streets and paths. Each plan spans 3.072 km.

[UrbanFabric.swift](Native/EstuaryKit/UrbanFabric.swift) checks each proposed block against terrain and existing reservations before drawing it. Groups of plots share a building line and a range of frontage widths. A few sites combine earlier grants, with workshop bays or setbacks on later buildings. A short terrace can share a single building model. The fixed settlements have more detailed building components. [AvenueSurvey.swift](Native/EstuaryKit/AvenueSurvey.swift) fits later streets to the existing at-grade avenue, removes duplicate carriageways and preserves the far curb of a T junction. After the graph is joined, its crossings determine pavement openings and gaps in the avenue trees. Some sites remain isolated when the only approaches would violate grade, land or clearance checks.

[BoulevardCircle](Native/EstuaryKit/BoulevardCircle.swift) fits a traffic island and a continuous road between the arms of a wide junction. The routing graph follows the ring. Earlier land titles keep their bearings, subject to a clearance check against the widened road. Where the approaches are too short, too steep or too close together, the junction stays open.

[StreetFold](Native/EstuaryKit/StreetFold.swift) can bring an overshooting local road back to a junction in a single bend when the two redundant corners have no branches. [ParkWalks](Native/EstuaryKit/ParkWalks.swift) looks for a narrow wedge where a lane beside a park duplicates a collector. A walk can replace the lane only if the other lots keep their frontage and a short road route remains between its ends. Park gates can extend to meet the new footpath.

[StreetGreenway](Native/EstuaryKit/StreetGreenway.swift) checks earlier in the street survey for a short local street running alongside a collector. It measures the land left between the sidewalks at both ends and requires less than 14 m at the wider end. At the narrow end, the entire path and a 30 cm verge must clear the sidewalk even if the road widens to an arterial. Both junctions must keep vehicle access. A direct return can take up to 2.1 times the original length. On a staggered block, four existing streets can carry the detour, capped at 310 m and 3.8 times the original length. The planner protects those links from later conversions in the same pass and keeps industrial loading frontage open. Even a short overlap with a factory or freight district on the opposite lot line can keep a vehicle lane. Residential frontage can face the footpath. [GreenwayVerge](Native/EstuaryKit/GreenwayVerge.swift) fits grass between the final walk and the collector sidewalk, within the former road reservation. It skips pieces that cross other paving, reserved sites or sharp changes in grade.

[TurningCourt.swift](Native/EstuaryKit/TurningCourt.swift) looks for residential streets and warehouse lanes in procedurally generated metropolitan districts. Once station drives and bridge approaches are in place, it checks which sides of each block have buildable frontage. A short road can end at the last row of lots. Before removing a return leg, the planner finds and protects a nearby route between the original junctions. It leaves dense centres, park boundaries, district exits and tile seams alone. Homes get a round turning area and warehouses get a wider T for reversing trucks. [PavementSetbacks.swift](Native/EstuaryKit/PavementSetbacks.swift) fits the building footprint against the final carriageway, sidewalks and turning area. The sweep checks each turning area for one street entrance and a route to a regional road. This check does not require every street in the world to connect across every mountain or inlet.

[ConnectorGeometry.swift](Native/EstuaryKit/ConnectorGeometry.swift) checks the width of the road corridor and the angle of each new arm. Short gaps between local surveys can close with a two-lane street. The bridge survey follows collector streets up to 420 m or 16 segments inland, penalising tight turns and dead ends. A tidal span can carry four lanes through to existing main streets on both banks. Other spans can still serve smaller streets.

[MountainPass.swift](Native/EstuaryKit/MountainPass.swift) searches from multiple exits when the nearest links and contour routes have failed in a district with more than 300 km of streets. It compares potential passes on a coarse terrain grid and rounds the bends. The detailed route profile then checks grade, water, railway clearance, obstacles and construction cost. The search has a fixed work limit, so some isolated districts can remain.

[RailOverpasses.swift](Native/EstuaryKit/RailOverpasses.swift) measures the road detour between facing junctions across a railway. It compares potential travel saved against construction cost and the extent of approach widening. A tight ramp can be checked against the track bed at metre intervals across the deck before it is accepted. [RailOverpassTests.swift](Native/Tests/RailOverpassTests.swift) checks two trips on opposite sides of the Northford freight line. [ThroughStreetTests.swift](Native/Tests/ThroughStreetTests.swift) reconstructs Metal pavement endpoints and compares them with the routing graph.

[FarCity.swift](Native/EstuaryKit/FarCity.swift) rasterises the accepted streets, trees and low roofs of dense tiles into a coverage and material map. [World.metal](Native/Assets/World.metal) blends this into the terrain in the distance, keeping tall buildings in 3D through the haze. The map uses at most 9 MiB per square and shares its lifetime. Distant footprints overhanging a tile boundary can be clipped. The engine currently allocates detailed geometry for the whole resident square.

### Commuter rail

[MetroRail.swift](Native/EstuaryKit/MetroRail.swift) searches for a dry transfer site near jobs and aims successive stops towards population and employment centres. Each alignment has gently bending approaches, level platforms and a 2.85% grade budget. The two services cross at different levels. Each has two tracks, separate five-car trains, dwell times, turnbacks and platforms at both ends. On constrained terrain the planner tries other sites before omitting an infeasible line. Each commuter system stays within its core streaming square. Regional services can continue across squares.

**Destinations → Cruise — rail stations** holds the view while trains move. Drag to look around, use the scroll wheel to change height and press **5** to leave the station. On seed 1847 all nine reference profiles have two lines. [PublicSpaceTests.swift](Native/Tests/PublicSpaceTests.swift) measures 8.40–17.34 route km and 8–18 stations per commuter network, counting the interchange once. A seed that cannot support a line keeps the overview camera. The port now joins the regional corridor. Northglass retains its separate high-country line.

### Intercity and freight rail

Use **Destinations → Intercity and freight** for the quayside, original elevated line, yards, stations and bridge. On the default seed choose **Cruise harbor** in the same submenu for the western freight port. Press **5** to resume flight. The seed 1847 route adds 32.57 km between the existing port tracks, North Yard, Belrive and Reedbank. The port lead serves the loading apron between the dock stacks and industrial sheds. The freight track splits into four double-ended sidings at each yard. A pair of diesels takes nine container wagons through the loading road. Seven-car passenger trains use a separate track.

[RegionalRail.swift](Native/EstuaryKit/RegionalRail.swift) surveys after street grading and marsh restoration. An inland terminal needs 450 m of dry, nearly level ground. Where that fails a shorter passenger platform or elevated station can fit. An industrial yard can also occupy a separate reach with a wharf where the deep-water survey allows. The planner skips infeasible stops. Coastal yards follow local contours, with a sloped apron leading down to the quay and a moored coaster when the berth has enough depth. [RoutePlanner.swift](Native/EstuaryKit/RoutePlanner.swift) charges tenfold for tunnels and water, fits the profile between fixed levels and budgets the shorter inside rail on turns. Open-water decks use the same 24 m datum as highway bridges. [RailWorks.swift](Native/EstuaryKit/RailWorks.swift) uses the accepted track positions for both the rendered rails and rolling stock.

[StationForecourt](Native/EstuaryKit/StationForecourt.swift) places waiting shelters and benches beside passenger halls at ground level. Two 17 m pedestrian ramps rise 98 cm to the platform. Trees in the planters can grow above buried retaining walls. Track alignments and rail grades are independent of these ramps.

Regional rail uses east–west trunks and branches. Moving trains coordinate over a bounded search of up to 64 connected tiles in either direction. Longer continuous lines can lose timetable synchronisation. Each pair of adjacent squares independently selects its pass on shared terrain. The approach heading, level and timetable agree on each side. If the last climb is infeasible, the planner retries from an earlier hub. A proposed branch with one pass must reach a terminal. A promised crossing that cannot be served fails validation. [RailService.swift](Native/EstuaryKit/RailService.swift) interpolates car positions in metres and schedules platform dwell times. These are visual services with no signals, cargo economy or passenger simulation.

[StationStreets.swift](Native/EstuaryKit/StationStreets.swift) connects passenger drop-off lanes separately from the loading circuit around freight sheds. A short unpaved approach can be upgraded to the next collector. The generator tries the original town streets and then the metropolitan graph. Where both choices conflict with occupied land or engineering limits, an entrance can still lack a street connection.

Only passenger entrances increase development pressure. The effect is strongest inside 110 m and fades smoothly to zero by 900 m in straight-line distance. The nearest stop controls the boost, so transfer stations never double it. The detailed towns retain their existing grants, mills, older buildings and protected uses. Metropolitan blocks can pick up more shopfronts, apartments and occupied lots within the airport height limits. [RegionalRailTests.swift](Native/Tests/RegionalRailTests.swift) checks both rendered and surveyed grades, switches, train paths, water clearance and a moving handoff between two squares.

### Airports

[Fly a Window Seat turnaround and rerun the fleet audit](research/WindowSeatAirportOperations.md). Each airport has two widebody gates on passenger concourses and two more at a dedicated satellite. Dispatch tries the concourse first. The host can request a mixed fleet, exclude closed gates or taxiways and replay the reserved times from short final to departure.

[AirportCores](Native/EstuaryKit/AirportCores.swift) builds framed skylights into the roof of curved passenger halls. The panes share the same mesh as the surrounding roof so the two surfaces stay together at a distance.

In **⌘B → Sites**, select an airport, then **Jump to → Departure queue** or **Short final**. Use **Dusk** to inspect the lights, **Flow** to reverse traffic and **Variation** to adjust magnetic north. The [airfield operations guide](research/Airports.md#airfield-operations) covers the taxi network, runway reservations and how to export an interactive route map for all 15 airports.

[Compare 23 designs and open the component inventory](research/Terminals.html). The [airport study](research/Airports.md) and [eight new layouts](research/TerminalArchitecture.md) connect the models to satellite views, airport diagrams and real dimensions. The gallery includes 15 airport families, three rail termini, three container terminals and two cruise ports.

| [Bay arc](previews/Terminals/airportBay-gates.jpg) | [Starfish](previews/Terminals/airportStar-gates.jpg) |
| --- | --- |
| ![Curved halls around a parking loop](previews/Terminals/airportBay-gates.jpg) | ![Five copper wings meeting at a rooflight](previews/Terminals/airportStar-gates.jpg) |
| [An offshore airport](previews/Terminals/island-shore.jpg) | [The bridge to the mainland](previews/Terminals/west-bridge.jpg) |
| ![Two runways offshore](previews/Terminals/island-shore.jpg) | ![Road and rail approach](previews/Terminals/west-bridge.jpg) |

The [island survey](Native/EstuaryKit/AirportReclamation.swift) compares potential mainland sites with shallow coastal shelves. The city generator weighs the number of flat parcels, local relief and development pressure against fill depth and distance from the centre. A candidate needs a dry mainland landing, space for the island and an open channel. The airport road graph crosses the water on the same grades as the model. The airport train and bridge vehicles are static. City demand approximates development pressure at planning time.

The [four coastal layouts](research/Terminals.html#offshore) use the same [seawall outlines](Native/EstuaryKit/AirportShoreline.swift) at street and flight scale. The survey compares the two ends of the coastline and tries mainland crossings of 3.8–5.4 km. Parallel places the outer runway on a detached island with four taxiway bridges. Grid turns the coast around two intersecting pairs. Offset leaves a long inlet between two runway peninsulas. Diagonal carries an outer runway along a narrow spit.

To see the generated site at tile (5, 30), run the following after building the Mac app. The first command captures eight views. Set `ESTUARY_COLUMN=-45 ESTUARY_ROW=31` for Boulevard, `ESTUARY_COLUMN=-55 ESTUARY_ROW=59` for Starfish or `ESTUARY_COLUMN=-26 ESTUARY_ROW=-64` for Fan, and choose a separate output directory for each capture. The second records an 18-second pass as 432 frames at 24 fps.

```sh
ESTUARY_SEED=1847 .native/Estuary.app/Contents/MacOS/Estuary --island previews/Terminals
ESTUARY_SEED=1847 .native/Estuary.app/Contents/MacOS/Estuary --island-flight .native/island-flight
```

| [Rotunda](previews/Terminals/airportRotunda-gates.jpg) | [Twin courts](previews/Terminals/airportCourt-gates.jpg) | [Three wheels](previews/Terminals/airportWheels-gates.jpg) |
| --- | --- | --- |
| ![Oval ring and parking court](previews/Terminals/airportRotunda-gates.jpg) | ![Garden courtyards](previews/Terminals/airportCourt-gates.jpg) | ![Round satellites](previews/Terminals/airportWheels-gates.jpg) |
| [![Four crossings](previews/Terminals/airportRotunda-grid.jpg)](previews/Terminals/airportRotunda-grid.jpg) | [![Two oblique crossings](previews/Terminals/airportCourt-diagonal.jpg)](previews/Terminals/airportCourt-diagonal.jpg) | [![One outlying runway](previews/Terminals/airportWheels-offset.jpg)](previews/Terminals/airportWheels-offset.jpg) |

In **⌘B → Sites**, search for **Airport**. The eleven large designs offer **Reclaimed island** and **Runways** controls. Choose **Parallel**, **Grid**, **Diagonal** or **Offset**. Select **Compare** and **Top** to keep the default plan beside the variation. The [crossings gallery](research/Terminals.html#fields) shows the three intersecting patterns on the three rings. The crosswind strips are clear of moving traffic while the main pair is active.

| [Regional](previews/Terminals/airportLocal-gates.jpg) | [Crescent](previews/Terminals/airportArc-gates.jpg) |
| --- | --- |
| ![Two compact fingers](previews/Terminals/airportLocal-gates.jpg) | ![Curved apron with eleven bays](previews/Terminals/airportArc-gates.jpg) |
| [Piers](previews/Terminals/airportPiers-gates.jpg) | [Satellites](previews/Terminals/airportHub-gates.jpg) |
| ![Two halls with two fingers each](previews/Terminals/airportPiers-gates.jpg) | ![Three halls and two double-sided concourses](previews/Terminals/airportHub-gates.jpg) |

Press **6** for the airport near Wheatland. The seven layouts have one to four runways and one to three passenger halls. All have rail or metro platforms, a hotel, parking, covered transfers, taxis, coach bays and a rental centre. Aircraft, freight vans and public vehicles follow scripted ground paths. Airport trains are static and their portals do not join the regional rail network.

The three eight-second passes in `--ring-flight` record the ring airports in their streamed metropolitan regions at 24 frames per second.

### Railway and marine terminals

| [Railway terminus](previews/Terminals/railGrand-detail.jpg) | [Container terminal](previews/Terminals/deepwater-detail.jpg) | [Cruise terminal](previews/Terminals/cruisePair-overview.jpg) |
| --- | --- | --- |
| ![Grand station](previews/Terminals/railGrand-detail.jpg) | ![Two container berths](previews/Terminals/deepwater-detail.jpg) | ![Cruise ships and passenger courts](previews/Terminals/cruisePair-overview.jpg) |

In **⌘B → Sites**, search for **Airport**, **Rail**, **Container** or **Cruise**. Airport views offer **Field**, **Gates** and **Station** camera targets. Choose **Compare** to compare seeds on equal plots. [RailTerminus](Native/EstuaryKit/RailTerminus.swift) builds two, four or eight tracks. [MarineTerminal](Native/EstuaryKit/MarineTerminals.swift) builds three freight quays and two passenger quays. These eight complete sites are reference assemblies. In the world, the existing railway termini use the clock detail and working wharves use the new quay cranes.

Regenerate the gallery images from the built app at the documented seed.

```sh
ESTUARY_SEED=1847 .native/Estuary.app/Contents/MacOS/Estuary --terminals previews/Terminals
ESTUARY_SEED=1847 .native/Estuary.app/Contents/MacOS/Estuary --ring-flight .native/ring-flight
```

[Research and measurements](research/Next/README.md) includes roof coverage and height measurements from the survey build before public spaces and commuter rail, across three seeds, followed by proposed tests of street connectivity, plot history and skyline continuity.

### Reference measurements on an M3 Max

The seed 1847 release check covers 1,048.576 km in 32 eastbound steps. With the integrated street plans, roofs and façades, the three resident squares peaked at 390.7 MiB and the four-way crossing used 460.0 MiB. The fixed route has a separate 118.7 MiB buffer. The earlier site model build measured 336.8, 398.8 and 115.9 MiB respectively. These are measurements of scenery buffers, excluding CPU temporaries, render targets, commands in flight and driver overhead. Generation time is independent of display frame rate. See [CruiseTests](Native/Tests/CruiseTests.swift) and [CompassTests](Native/Tests/CompassTests.swift) for two-axis boundary comparisons, corner reversals, eviction, long jumps and deterministic replay.

## Terrain and transport

[RoutePlanner.swift](Native/EstuaryKit/RoutePlanner.swift) samples the same terrain triangles used for rendering. For each regional link it compares the direct line with routes that follow contours, approach from a different town junction where available, or take a longer climb. It rounds bends before measuring horizontal distance, slope and cost. It also reserves existing streets and the winning routes as it goes. This is a bounded search and can miss a cheaper alignment outside its search corridor.

| Constraint | Planning rule |
| --- | --- |
| Ordinary ground | 1 cost unit per metre |
| Water crossing or tunnel | 10 units per metre |
| Roads | Maximum 7% grade |
| Rail | Maximum 3% grade |

The planner adds costs for tall supports and substantial earthworks. It treats cuts deeper than 4 m as tunnels. Each candidate must meet its junctions at their original height and clear crossings within the grade limit. The inherited port and Northglass tracks are level. The port extension follows a surveyed 3% alignment. Both the native generator and the port authoring tools check the limits. The optional browser preview uses a smaller search on its separate terrain mesh.

A short flooded segment on a long road now triggers the search for alternatives even if the direct route looks inexpensive overall. [RouteTests.swift](Native/Tests/RouteTests.swift) checks the rendered grades, detours, unavoidable crossings and the default route’s open-water distance.

A town can also change its exit. If a route crosses over 90 m of water in the first or last 1.8 km, the planner tries the adjacent sides of the town. A new exit must reduce both water distance and total cost, including an allowance for travel within town. [LakeApproachTests](Native/Tests/LakeApproachTests.swift) checks that the pass still connects when the exit moves.

## Water crossings

![Metal view of the tug beneath the central crossing](previews/Channel.jpg)

Four upper crossings provide 22.14 m of vertical clearance over the water. Two downstream shipping spans provide 62.02 m. Both figures measure the gap to the **underside** of the deck. The approaches climb from inland junctions. The tug and motor yacht use the openings between the piers. A regional road crossing open water rises on a viaduct, and the two island districts exchange passengers by ferry.

## Use EstuaryKit in an Apple host

Add this checkout as a local Swift package and link the EstuaryKit product. The package includes the workshop and port asset and the Metal source. The public API accepts an existing Metal device, camera and frame clock. Create the scene and pipeline once, away from the render loop.

```swift
import EstuaryKit
import Metal

let scene = try EstuaryScene(device: device, cruiseSeed: worldSeed)
let renderer = try EstuaryRenderer(scene: scene, format: .bgra8Unorm)
```

Pass a UInt32 world seed and retain one stream per flight. The cruise initializer uploads only reusable meshes and the terrain material from the asset library. It skips the authored port, its street layout and the entire tour bake. `EstuaryCruise(scene:)` defaults to procedural generation. Use `generation: .reference` only for the earlier benchmark generator. Pass the aircraft position in metres and velocity in metres per second, east then south. The default camera looks out the side of the aircraft. A custom camera supplies a local offset from the aircraft. On a cold start or a jump, keep the previous drawable until the visible regions are ready. The earlier east-only overload remains available.

```swift
let stream = EstuaryCruise(scene: scene)
let velocity = SIMD2<Double>(180, -170)
try stream.prefetch(east: startEast, south: startSouth, velocity: velocity)

// In the host render loop
let ready = try renderer.encodeCruise(stream, command: commandBuffer, target: renderPass,
                                      east: eastMetres, south: southMetres, seconds: elapsed, velocity: velocity)
if ready {
    commandBuffer.present(drawable)
    commandBuffer.commit()
}
```

For reference tours, use `EstuaryScene(device:seed:profiles:)` and `renderer.encode` with the tour camera. To compare a different settlement size at the same location, pass a profile when creating the scene. Profiles are art direction for the catchment, independent of time. The original port remains fixed. The twelve generated towns accept overrides by name.

```swift
let largerTown = SettlementProfile(population: 85_000, density: .compact)
let variant = try EstuaryScene(device: device, seed: 1847, profiles: ["Wheatland": largerTown])
let northFork = variant.creekCamera(seconds: 8)
```

Use a single-sample colour attachment matching the chosen format and a depth32Float attachment cleared to 1. The renderer draws its own sky and scenery. The host submits the buffer and may composite a cabin or wing in another pass. Supply a custom `WorldCamera(eye:azimuth:tilt:fov:)` for window-seat views. Eye coordinates are metres east, up and south. Azimuth starts at north and increases clockwise in radians. Positive tilt looks down in radians. Vertical field of view is in degrees.

### Live lighting

Set [EstuaryLighting](Native/EstuaryKit/Lighting.swift) on the render thread before each frame. Both renderers start in `.daylight`. The Mac viewer also accepts `ESTUARY_LIGHTING=day`, `dusk` or `night`. Lighting changes reuse the meshes, tile cache and traffic clock.

```swift
var sky = EstuaryLighting.dusk.blended(with: .night, fraction: 0.4)
sky.direction = SIMD3(0.45, 0.21, -0.87) // east, up, south, toward the light
sky.windows = 0.75
sky.streetlights = 1
renderer.lighting = sky
renderer.trafficDensity = 0.8
```

The renderer normalises the direction. Light below the horizon contributes no direct illumination. Set RGB `direct`, `ambient`, `horizon` and `zenith` for custom skies. The independent gains are `windows`, `buildings` (entrances and floodlights), `streetlights`, `vehicles`, `brakeLights`, `signals` and `airfields`. Zero disables a channel and one gives nominal output. Traffic signals, brake lights and airfield guidance lights stay enabled in daylight. Emission uses the actual window, lens and pavement masks. Local spill is approximate, with at most twelve headlight pairs illuminating nearby road surfaces. `trafficDensity` selects a stable fraction of scheduled metropolitan lanes from 0 to 1. The frame's `seconds` drives road users and signals.

For a host with its own atmosphere, set `renderer.rendersAtmosphere = false` to get lit RGB including emissions, a transparent sky and the same detailed depth. For high-altitude scenes use `EstuaryFlight(scene: scene, output: .litSurface)` and set `flight.lighting` identically. It includes emission in RGB and preserves the unscaled night mask in alpha. The older `.surface` keeps that mask separate from RGB. Apply the host's haze once. Window Seat's standalone Cruise uses this approach and converts its east, up, north light direction by negating the last component. Scheduled flights keep their own geographic scenery.

### City level of detail

Both renderers accept [`EstuaryCityDetail`](Native/EstuaryKit/CityDetail.swift) at initialization and through their `cityDetail` property. Change it on the render thread between requests. Each camera can use its own setting. Existing clients default to `.automatic`.

| Policy | `EstuaryRenderer` | `EstuaryFlight` |
|---|---|---|
| `.automatic` | Budgets mesh tiers by altitude, zoom and resolution. | Uses the compact city map and skyline. The existing `foregroundLots` option enables a projected-size filter for the finer map. |
| `.full` | Retains all generated city mesh tiers and prevents the transition to mapped buildings. This can be expensive in a dense city. | Keeps the finest aerial roof, street and skyline detail available inside the city coverage area. |
| `.adaptive(fullThrough:fadeBy:)` | Tapers small fixtures first, then larger details, then mapped buildings. | Blends fine lot markings into the neighbourhood map. Projected size continues to protect prominent towers at a distance. |

```swift
// Detailed scene. Keep every city tier through 500 m.
let renderer = try EstuaryRenderer(scene: scene, cityDetail: .full)
renderer.cityDetail = try .adaptive(fullThrough: 500, fadeBy: 4_000)

// Aerial scene. A plane at 20,000 ft already has 6,096 m of vertical separation at sea level.
let aerial = try EstuaryFlight(scene: scene, cityDetail: .adaptive(fullThrough: 7_500, fadeBy: 13_000))
aerial.cityDetail = .automatic  // Restore the original budget on the next request.
```

Both distances are measured from the camera in **three dimensions**, in metres. Use finite values with `0 <= fullThrough < fadeBy`. Invalid settings throw `EstuaryCityDetail.ConfigurationError.invalidDistanceRange`. In the detailed renderer the three additive mesh tiers and the final transition to mapped buildings each take a quarter of the interval. Colour and shadow passes evaluate each instance origin, even for objects in the same draw. Skyline geometry and buildings without a coverage map remain visible. Filtering, frustum culling, the shadow-map budget, independent woodland and traffic limits, and the outer visibility fades still apply.

Full quality is specific to the renderer. Choose `EstuaryRenderer` for individual 3D buildings and street fixtures. Its policy changes what gets drawn from resident tiles. `EstuaryFlight` keeps representative aerial footprints and sparse skyline shapes. It streams finer maps in the background and releases them on the next request when the policy or camera no longer needs them. Terrain, existing city maps and towers remain available during the change. Use `prepare` after changing settings for a fully settled offline frame. The normal city fade still ends at 15.4 km horizontally in Flight, and detailed Cruise still ends at 13.8 km.

### High-altitude flight

For procedural flights at 21,000–40,000 ft, create [EstuaryFlight](Native/EstuaryKit/EstuaryFlight.swift) with the cruise scene. It owns a bounded stream of curved terrain, filtered city maps and sparse towers. It needs no street-level tiles. If switching from a detailed stream, call `stream.suspend()` to drop its cache. Releasing the detailed renderer also frees its shadow texture. Use the detailed renderer for close approaches, individual buildings, ground traffic and street routing.

```swift
let flight = try EstuaryFlight(scene: scene, output: .daylight, maximumRange: 150_000)
try flight.prefetch(east: startEast, south: startSouth, velocity: velocity, camera: camera)

// Each frame. Hold the last drawable during a cold start or long seek.
if let frame = try flight.encode(command: commandBuffer, target: renderPass,
                                  east: eastMetres, south: southMetres,
                                  velocity: velocity, camera: camera) {
    // frame.elevation gives approximate ground or water height under the eye.
    commandBuffer.present(drawable)
    commandBuffer.commit()
}
```

With `.automatic`, pass `foregroundLots: true` to draw finer roads, roof footprints and shade near the aircraft. This optional map adds up to 4 MiB plus a 4 KiB page table per developed tile before Metal alignment. Its contribution tapers over 6–12 km horizontally and 9–18 m per pixel. [Matched 20,000 ft measurements](research/FlightHorizon/Optimization.md#foreground-and-weather) compare memory, scenery and host GPU time.

The same single-sample colour and D32 target formats apply. Flight clears its own depth to zero. Forward metres equal `frame.depthScale / depth` for positive depth. Use `.surface` for a compositor that needs lit RGB before haze and an approximate emission mask in alpha. Store both attachments, apply weather and the horizontal `frame.fadeStart...frame.fadeEnd` once, and treat zero depth as no surface. The range is based on camera altitude above datum, capped by `maximumRange` (20–150 km). `flight.statistics.bytes` counts resident tile products and shared indices. `flight.suspend()` releases tile products. Use the blocking `prepare` only for offline renders.

Set `ESTUARY_AERIAL=1` when running the Mac viewer to start at 35,000 ft. Descending below 5,200 m switches to the detailed stream. Climbing back to 6,000 m returns to the aerial view. These are discrete handoffs and a cold stream can take time to load. [Flight measurements and replay instructions](research/FlightHorizon/Optimization.md) cover the memory breakdown, detail transitions, limitations and benchmark commands. The [flight horizon study](research/FlightHorizon/README.md) compares eight matched cabin views and identifies which experiments still apply.

This project is separate from Window Seat. The package exposes a renderer and a local coordinate system. Connecting it to a flight mode, placing the camera relative to the cabin and testing performance on target devices are host work. There is no tvOS app in the project.

```sh
swift test -c release
bash tools/check-apple.sh
.native/Estuary.app/Contents/MacOS/Estuary --check .native/frames
```

Use `--rail .native/rail-stills` to inspect the regional network, or `--rail-flight .native/rail-frames` for 24 fps sequences timed to arrivals. The default seed also supports `--freight-port .native/harbor-frames` for a 168-frame approach from the water.

Use `--commons .native/commons-stills` for the fixed and streamed recreation sites plus the stations on the first commuter line. The `--outings .native/outings` pass renders 168 frames at 24 fps for each of eight chosen views if available. The capture log lists the actual sites and timestamps follow train arrivals.

Run `--evolution .native/evolution` for six ten-second, 1080p approaches at 24 fps. The order is Tokyo scale, original port, Chicago scale, Seattle scale, Reedbank and New York scale. The first camera matches the start of the metro crossing. `path.tsv` records world and camera coordinates, orientation, field of view and clock for matching different builds. Use `--proof .native/proof` to sample five frames per site.

Run `--scout .native/scout` to capture 18 inspection frames. Use `--districts .native/districts` for six ten-second approaches at 1920 × 1080 and 24 fps. [Passes.swift](Native/Mac/Passes.swift) fixes the paths and timestamps. Assemble the sequences in order 00, 08, 02, 04, 12, 01 for the original port, Reedbank, Lake Orra, Northglass, Cape Meridian and Wheatland. [UrbanPlanTests.swift](Native/Tests/UrbanPlanTests.swift) checks access with a closed bridge, clipping, property lineage, overlapping footprints and repeatability.

Use the Mac executable with `--compass .native/compass-stills` to inspect all nine metros, four airports, the corner crossing and the original towns. The modes `--crossing`, `--turn` and `--airfields` each write 288 full HD frames at 24 fps. The `--turn` path crosses a four-square corner at six seconds.

The tests need a Metal device. The last command writes 31 inspection frames, including the port, Reedbank and a cruise boundary. Use `--cruise .native/film` to capture 1,152 frames over 96 km at eight times the default cruise speed. Use `--approaches .native/film` for two 12-second clips of those locations at 24 fps. Use `--creek .native/film` to capture 1,008 frames along the north fork. Use `--flight .native/film` to capture 1,440 world frames and 432 crossing frames at 24 fps. The one-minute world preview accelerates the complete route.

- [Layout.swift](Native/EstuaryKit/Layout.swift) defines population bands, density, job centres, road cross sections and frontage rules.
- [Woodlands.swift](Native/EstuaryKit/Woodlands.swift) places trees with a shared clearance mask. [Creeks.swift](Native/EstuaryKit/Creeks.swift) defines the courses, widths, pools and grades of the streams.
- [PortGround.swift](Native/EstuaryKit/PortGround.swift) reads the port’s surveyed lots and roads so the native floodplain can grow around them.
- [Landscape.swift](Native/EstuaryKit/Landscape.swift) generates relief, moisture, aridity and snow fields, the indexed mesh and the terrain-aware camera path.
- [Settlements.swift](Native/EstuaryKit/Settlements.swift) grows connected street networks, tests lot fit, assembles the building kit, grades county roads and schedules local transport.
- [Scene.swift](Native/EstuaryKit/Scene.swift) combines the Swift world with the [port and mesh kit](Native/Assets/Port.esk). [Renderer.swift](Native/EstuaryKit/Renderer.swift) submits instanced geometry, shadow and colour passes using [World.metal](Native/Assets/World.metal).
- [App.swift](Native/Mac/App.swift) owns the desktop window and controls. EstuaryKit itself imports no desktop UI code.

## Optional web preview

Open **[Estuary.html](Estuary.html)** in a WebGL 2 browser. The independent JavaScript preview has additional lighting, reflections, pedestrians, fleet tracking and camera tools. The two engines share a route, geography and building kit. The new settlement profiles, curving neighbourhoods, road tiers, mountain forests and creeks are native features. The web preview retains its independent port layout. Continuous cruise and the regional layout changes require the native renderer. Use **World flight** for the regional circuit and **Flyover** for the river city. Choose the number beside Estuary to regenerate the browser world, including its port. The [illustrated atlas](Atlas.html) also works offline.

| Control | Action |
| --- | --- |
| T, [ or ] | World flight, previous town or next town |
| 9 | Channel view |
| 1 to 8 | Region, Skyline, Quays, Railway, Freight, Gardens, Street, Fleet |
| Left / right arrows in Fleet | Switch between eight vessels |
| Drag | Look around |
| Scroll or pinch | Approach or pull back along the view |
| Double-click | Fly toward a ground point |
| Right-drag or Shift-drag | Pan |
| W A S D | Fly forward, left, back or right |
| Q / E | Lower or raise the camera vertically |
| Shift while flying | Triple the speed |
| Space | Start, pause or resume the flight |
| Click compass | Face north |
| P / H / ? | Save a clean PNG, hide controls or show help |

Use the Day, Dusk and Night controls at the same viewpoint to compare shadow length, windows, street lighting and reflections. For repeatable viewpoints append `?seed=1847&view=2&light=1&clean` to the viewer URL. View and light indices in URLs begin at zero. Valid seeds run from 1 through 4294967295.

| [Quays at dusk](previews/Quays.jpg) | [Garden streets](previews/Gardens.jpg) | [Night](previews/Night.jpg) |
| --- | --- | --- |
| ![Quay](previews/Quays.jpg) | ![Gardens](previews/Gardens.jpg) | ![Night](previews/Night.jpg) |

## The harbour

The **Fleet** menu follows a cruise ship, container ship, passenger ferry, harbour tug, sailing yacht, motor yacht, runabout or skiff. Pick the vessel by name or use the arrows. Camera movement releases the tracking view. Try <code>?view=7&boat=0&light=1</code> for the 238 m liner at dusk or <code>?view=7&boat=2</code> for the ferry.

| [Seeded container load](previews/Cargo.jpg) | [Cross-river ferry](previews/Ferry.jpg) |
| --- | --- |
| ![Container ship and cranes](previews/Cargo.jpg) | ![Ferry serving the central quays](previews/Ferry.jpg) |

Two large ships stay alongside their terminals. A double-ended ferry spends 43 seconds crossing and 10 seconds at each landing. Ten smaller craft follow scheduled routes. Marinas mix launches, skiffs, runabouts and furled sailing boats. The two large ships stay moored. The movement is illustrative, with no navigational decision model.

## Flight atlas

The separate [interactive atlas](Atlas.html) pairs 12 landscape studies with 12 district families. Choose a city to see what carries over into a fictional settlement. Switch between **Origins**, **Expansion** and **Today** for the district diagrams. Landscape entries link to compatible districts and NASA imagery. **Flight paths** groups the landscapes into four sample journeys.

- The [landscape study](research/Landscapes.md) covers terrain, drainage, protected ground, seasons and evidence of earlier land uses. Its [profile data](research/landscapes.json) includes placement constraints and what should stay visible across viewing distances.
- The [district study](research/Layouts.md) draws from 24 cities. Its [district data](research/layouts.json) records growth steps, building decisions, ranges to try and six possible regions. Four families can start with the existing massing. Eight call for new architecture.
- [src/siting.mjs](src/siting.mjs) exposes a compatibility lookup and an experimental site check. A candidate still needs the family-specific geometry and access checks. The atlas diagrams illustrate the design studies. The generated districts implement a specific selection of their rules.

## Central port asset

The separate browser generator at seed 1847 places 3,976 primary buildings on 596 blocks and their surrounding country lanes. Its 890 junctions and 1,494 street segments span about 225 km, including six river crossings. An elevated railway runs 4.35 km on a reserved strip. The 129,853 static instances include shops, houses, sheds, trees, bridges, cranes, civic buildings, lamps, station structures and street furniture. Only a subset is active for any one camera.

The port sits in the central valley. Its history is implicit in the placement rules. A west-bank market retained narrow lots beside the old wharves. Inland offices consolidated parcels around that original centre. The opposite bank kept its brick mills and gained a rail corridor and a downstream freight terminal. Detached homes, gardens and groves thin out into fields and hamlets. The [design notes](DESIGN.md) connect the reference builds to these choices.

## Optional workshop and web tools

Use Node 20.18 or newer to edit the port and web preview. The scripts use only built-in modules. The Blender stage has already run. Rebuild it when changing the kit.

```sh
npm run art
npm run build
npm run export
npm run scene
npm test
```

- [art/Estuary.blend](art/Estuary.blend) contains 45 separate, editable objects and a packed noise texture. [art/foundry.py](art/foundry.py) constructs their geometry with Blender, assigns surface groups and exports triangles and a tileable texture. [art/fleet.py](art/fleet.py) builds nine of these objects from reusable hull, cabin, railing, mast and crew components. Its meshes use metres at the waterline. Display scales keep them alongside the other parts on the Blender workbench. The generator is the source of truth. Running the art command overwrites the blend and exports. Preserve hand edits in another file before regenerating. Tested in Blender 5.3.1. Set `BLENDER` to the application executable if it lives outside the default location.
- [tools/native.mjs](tools/native.mjs) rebuilds the checked-in port asset with the original city generator, sampled harbour tracks and the latest Blender geometry. Run this after changing the harbour or art. The Swift package builds from the resulting file.
- [src/plan.mjs](src/plan.mjs) owns the river, survey lines, destinations and street graph. [src/world.mjs](src/world.mjs) assembles the parts and records exportable building volumes.
- [src/render.mjs](src/render.mjs) and [src/shaders.mjs](src/shaders.mjs) handle instancing, distance selection, terrain, shadows, façades, reflections and day/night lighting. [src/motion.mjs](src/motion.mjs) and [src/flight.mjs](src/flight.mjs) sample vehicles, walkers and the camera by elapsed time.
- [src/marine.mjs](src/marine.mjs) shares berth placement between the docks and the ships. The camera and motion renderer sample the same clock. [tests/fleet.test.mjs](tests/fleet.test.mjs) checks mesh bounds, terminal timing and sampled clearances across 50 worlds.
- [src/atlas/plates.mjs](src/atlas/plates.mjs) draws the research diagrams. [tests/atlas.test.mjs](tests/atlas.test.mjs) verifies city coverage, site screening, references between catalogues and illustrated growth stages. The build command regenerates both offline pages.
- [tests/world.test.mjs](tests/world.test.mjs) checks topology and pavement clearance across 49 seeds, kit geometry, detail counts, playback, repeatable exports and the flight path. The tests do not compare GPU pixels.

## Window Seat exchange

The sibling Window Seat checkout is independent. The default export is [exchange/1847/ESTY.wsb](exchange/1847/ESTY.wsb). It uses the native WSB1 building format and the fictional key ESTY. It has 5,906 rectangular volumes, including separate levels of stepped towers. The viewer uses metres east, up and south. The exporter reverses south to match the native east and north convention. All positions are relative to a fictional local origin. No live airport or geographic registration is implied.

[exchange/1847/routes.json](exchange/1847/routes.json) holds the matching graph, widths, block rings, bridge elevation profiles, rail alignment and riverbanks. This companion schema is specific to Estuary. It needs a separate reader in Window Seat. The building pack alone carries no roads, sloping roof meshes, textures or moving objects.

```sh
node tools/export.mjs 2026
node tools/check-swift.mjs /path/to/window-seat 2026
```

The second command reads the existing FootprintPack decoder from the supplied checkout and compiles it with temporary stand-ins for its rendering types. It verifies that the decoder accepts the pack and rejects a truncated copy. It writes nothing to Window Seat. This checks format compatibility only. An in-flight integration would also need a geographic placement, terrain and airport exclusions, a road overlay and a native performance budget.

## Current scope

The fixed route loads at startup and remains in memory. Cruise streams additional terrain in any direction. Large regions have a regular planning cadence and the 13.8 km atmospheric horizon limits long-distance visibility. Geometry is culled by distance and tile. Clusters of repeating buildings, stylised vegetation and abrupt detail transitions are visible at low altitude. Metropolitan traffic uses timed through routes. Illustrative traffic in the original reference scene can overlap. The large ships remain at their berths. Free flight follows terrain but can enter structures. The optional web preview has a separate renderer and clock.
