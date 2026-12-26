# How cities fit the land

A passenger can read the age of a city from the places where streets change direction. An inland grid stops at a former quay. Houses still face a lane behind a new boulevard. A ferry keeps running even after a bridge connects the larger centres.

The 24 references below suggest **12 reusable layout families**. Apply them at district scale. One town can start at a harbour, acquire a station district and later replace a warehouse strip with apartment courtyards. Draw its geography and transport destinations first. Let the city grow through a few ordered decisions, then show the completed result on the first frame.

[Machine-readable layout rules](layouts.json) · [Landscape references and rules](Landscapes.md)

## What to build first

**Four families can be tested with the existing buildings.** A surveyed grid, a pair of meeting grids, linked high streets and basin corridors give four different silhouettes from the same kit. All need new street generation rules. The other eight need additional building types for their characteristic street and roof patterns to read clearly.

| First investment | What it unlocks |
| --- | --- |
| Frontage on any street edge, with a local tangent and an inward depth | Shops can turn corners, old routes can meet a survey and buildings can face diagonal streets. |
| Attached façade bays, blank party walls and a footprint with corners and voids | A single kit supports lane houses, courtyard wings, terraces, wedge buildings and shops along boulevards. |
| Terminals with connected entrances at pavement, platform and deck level | A ferry, station or shared podium becomes a genuine destination. Walking access can influence lot values. |
| Foundations that follow sampled elevations | Stepped streets, exposed lower floors, retaining walls and uphill entrances keep their relationship to the terrain. |

The central port [plan generator](../src/plan.mjs) uses a two-bank survey, a fixed rail strip, four-corner blocks and frontage along the two edges of constant Z. The [scene builder](../src/world.mjs) assembles individual houses and podiums. The [Swift regional generator](../Native/EstuaryKit/Settlements.swift) adds twelve district types. For deeper modelling, keep the single network shared by the renderer and traffic sampler while allowing faces with any number of edges. Record the edge, entry point, use, accessible travel modes and build era on each parcel.

## Use the same ground across a whole flight

1. **Set the terrain first.** Find contiguous dry areas, ridges, passes, channels, natural landing sites and usable crossings. Apply seasonal cover or aridity separately. A sandy edge can coexist with a hilly coast. Treat active sand, marsh and open water as exclusions for normal foundations.
2. **Place early destinations.** Choose a few markets, crossings or landings served by that landscape. Join them with feasible paths. Retain those paths as the oldest street layer. Keep a chain of low settlements where there is no plausible reason for a metropolis.
3. **Add successive generations.** Survey one extension, open a rail or freight route and replace selected plots where accessibility improved. Retain the old lot lines elsewhere. Assign roof and material palettes by build era and local supply. An old mill reused as a market should keep its roof and loading court.
4. **Resolve every connection.** Split intersections at grade. Distinguish bridges, rail decks, paths and streets by level and mode. A road ends at another route, an occupied facility, a real turnout or a matched continuation in the neighbouring tile. For islands, test the full journey through paired terminals. A passenger ferry can connect people without connecting vehicles.
5. **Make the plan independent of the camera.** Derive a stable ID from the world seed, settlement, era, district and parent parcel. Each shared crossing has one owner. Generate with an overlap large enough for the longest local connection and render only the owned portion. Road widths, parcel identity and roof silhouettes stay fixed when the aircraft crosses a tile boundary or revisits the area.

| View | What should survive |
| --- | --- |
| Cruise | Settlement footprint, forest and field boundaries, rail and trunk corridors, harbour basins, the gap between towns and the main lights at night |
| Approach | Distinct survey bearings, junctions and bridges, station centres, courtyard openings, roof groups, active channels and working yards |
| Low pass | Bay widths, back lanes, stairs, shared walls, service doors, terminal entrances and the seam between old and new construction |

## Twelve district families

The references in each table describe observed patterns. All dimensions, terrain choices, generation steps and kit recommendations are design proposals. Each city is indexed once for clarity. Its example supplies one ingredient for a fictional district.

### 1. Surveyed grid

A consistent street bearing ties together many districts. One older route or green strip interrupts the repetition.

| Reference and evidence | How to adapt it |
| --- | --- |
| **Chicago** · United States<br>Diagonal thoroughfares cut across an orthogonal network. Commercial centres formed where important streetcar routes met. [Encyclopedia of Chicago, planning history](https://www.encyclopedia.chicagohistory.org/pages/300003.html) · [University of Chicago, the grid](https://chicagostudies.uchicago.edu/grid) | Keep an early diagonal route through a later survey. Enlarge the junctions that actually draw traffic. |
| **New York** · United States<br>The Manhattan plan oriented its avenues along the island, giving its long blocks a consistent local bearing. [Museum of the City of New York, 1811 plan](https://thegreatestgrid.mcny.org/interactive-1811-plan) · [Museum exhibition](https://www.mcny.org/exhibition/greatest-grid) | Take a bearing from the longest connected piece of land, then trim the grid to the water and earlier settlement. |
| **Sapporo** · Japan<br>A broad central grid coexists with an underground pedestrian link between two stations in a snowy climate. [City of Sapporo, central grid](https://www4.city.sapporo.jp/global/english/studyabroad/charm/) · [Sapporo tourism, underground walkway](https://www.sapporo.travel/en/spot/facility/chikaho/) | Preserve the street network through winter. Add station stair heads, sheltered approaches and visible snow-clearing routes. |

**Where it fits**

Use a broad valley floor, open plain or low island. Stop the survey at broken ground, permanent channels and protected land. Try a short street pitch of 68–110 m and a long pitch of 110–250 m.

1. Fit the first avenue to the long axis of usable land or an older land division.
2. Lay out short cross streets and longer avenues. Keep an older diagonal if it still serves two centres.
3. Concentrate commerce at intersections of important routes. Give clipped ends a quay, square or through connection.

**Existing kit for the first pass**

Existing massing works at altitude. Add attached façades and service access before a street-level review.

| Reuse | Add later | New components |
| --- | --- | --- |
| Detached houses<br>Mixed-use podiums<br>Mid-rise apartments<br>Stepped office towers | Attached row houses<br>Small walk-up apartment blocks | Party-wall ends<br>Shared stoops<br>Rear garages<br>Covered station entrances |

### 2. Large blocks and inner lanes

A coarse public grid contains a finer network of service streets and residential or retail passages.

| Reference and evidence | How to adapt it |
| --- | --- |
| **Shanghai** · China<br>Lilong housing divided large street blocks into a main lane and branches serving rows of homes. [Journal of Urbanism, Shanghai lilong](https://www.tandfonline.com/doi/full/10.1080/17549170902833816) · [SmartShanghai, lane case studies](https://www.smartshanghai.com/articles/shanghai-life/walking-into-the-lanes-of-shanghai) | Keep through traffic on perimeter streets. Repeat narrow house bays side by side and give the lanes different public and residential roles. |
| **Melbourne** · Australia<br>New lanes threaded through the large blocks of the original Hoddle Grid as land was subdivided. [Public Record Office Victoria, Little Latrobe Street](https://prov.vic.gov.au/explore-collection/provenance-journal/provenance-2011/little-latrobe-street-and-historical) | Cut a few irregular service routes through an orderly street grid. Promote some to shopfronts over time. |

**Where it fits**

Choose settled ground with enough depth for two rows of lots. Leave canals and wet edges outside the building envelope. Start with a 4–8 m service lane and 2–4 m branches.

1. Reserve a deep block and identify its public entrances.
2. Cut a main passage between entrances. Branch to door courts or working yards and tag each route by access mode.
3. Choose a residential row pattern or a back-of-shop pattern. Promote a few well-connected lanes to retail.

**New building types needed**

A lane needs doors facing it. Detached suburban houses leave the passage looking like a driveway.

| Reuse | Add | New components |
| --- | --- | --- |
| Shop awnings<br>Brick material<br>Warehouse roofs<br>Small gables | Attached houses facing internal lanes<br>Deep shop-houses<br>Converted rear workshops | Lane gates<br>Blank party walls<br>Roof ridges across adjoining bays<br>Rear service doors |

### 3. Meeting street grids

Separate surveys meet at a former shoreline, an old road or the boundary of an earlier settlement.

| Reference and evidence | How to adapt it |
| --- | --- |
| **San Francisco** · United States<br>Differently sized surveys meet at Market Street. Some smaller streets stop there and leave triangular blocks. [San Francisco Planning, Better Market Street](https://sfmea.sfplanning.org/Appendix%206%20-%20Cultural%20Resources%20Supporting%20Material.pdf#page=127) · [General Plan, Market and Octavia](https://generalplan.sfplanning.org/Market_Octavia.htm) | Give two plats different bearings and pitches. Keep the diagonal seam as the main route and retain usable wedge sites. |
| **Boston** · United States<br>The Blackstone Block preserves an early street pattern. Back Bay was laid out on a regular grid with parks and boulevards. [Boston Landmarks Commission, Blackstone Block](https://content.boston.gov/news/new-chapter-blackstone-block) · [City of Boston, Back Bay](https://www.boston.gov/sites/default/files/file/document_files/2017/09/backbay_beaconhill.pdf#page=1) | Retain a short, irregular port network. Add a formal extension on adjacent ground with a park at the seam. |
| **Seattle** · United States<br>Early land claims left angled streets and triangular spaces close to the waterfront. [City of Seattle, land claims and plats](https://www.seattle.gov/documents/Departments/Arts/Downloads/Arts-Plans/EBSP.pdf#page=27) · [HistoryLink, early plats](https://www.historylink.org/File/2026) | Let a waterfront survey and an inland survey grow from separate origins. Join the two through a few generous streets. |

**Where it fits**

Find two buildable patches with different preferred directions. A former shore can divide the old core from later dry fill. Vary the two bearings by 12–43°. Test merging junctions within 9–18 m.

1. Grow each district from its own survey origin. Keep one continuous route on the seam.
2. Project minor streets to the seam. Match nearby junctions, form T-junctions for the rest and avoid two intersections only metres apart.
3. Use broad wedges for corner buildings and small ones for stairs, a planted square or a stop.

**Existing kit for the first pass**

Use small public spaces on wedges for a first pass. Add clipped corner buildings where the site is large enough.

| Reuse | Add later | New components |
| --- | --- | --- |
| Existing street blocks<br>Mid-rise apartments<br>Commercial podiums<br>Park benches and tree groups | Triangular corner shops<br>Narrow warehouses with a second street entrance | Angled end walls<br>Variable-width ground floors<br>Stepped plinths<br>Triangular paving |

### 4. Harbour towns and ferries

Settlements occupy sheltered inlets. A few inland connections and ferry routes hold the separate waterfronts together.

| Reference and evidence | How to adapt it |
| --- | --- |
| **Sydney** · Australia<br>Harbour inlets gave early access by water but complicated land travel. Ferries link several wharves to a common hub. [Dictionary of Sydney, transport](https://dictionaryofsydney.org/entry/transport) · [Transport for NSW, ferry connections](https://www.transport.nsw.gov.au/sites/default/files/media/documents/rww/projects/01documents/balmain-east/balmain-east-wharf-review-of-environmental-factors.pdf#page=85) | Grow small centres at sheltered landings, connect them inland on the ridges and test ferry trips before adding a bridge. |
| **Auckland** · New Zealand<br>Two harbours pinch the isthmus. Cones, lagoons and other volcanic landforms influenced its development. [Auckland Regional Council, urban form](https://knowledgeauckland.org.nz/media/1393/brief-history-of-aucklands-urban-form-arc-apr-2010.pdf#page=5) | Protect high points, route a trunk through a saddle between catchments and link smaller landing towns to it. |

**Where it fits**

Require a protected landing and a navigable route to another terminal. Leave exposed beaches and tidal flats free of deep-water docks. Begin with landing towns 0.9–3.6 km apart and a 20–55 m deep terminal square.

1. Place landing towns on different inlets with buildable ground behind the quay.
2. Run a collector along each headland toward a saddle or inland centre. Compare the overland detour with a ferry trip.
3. Pair ferry terminals and add a bridge only where an accessible pair of banks leaves room for the shipping channel.

**New building types needed**

Reuse the small ferry stops at outlying settlements. Give the main interchange space for passenger transfers and a street connection at each end of the route.

| Reuse | Add | New components |
| --- | --- | --- |
| Ferry stops and quay ramps<br>Detached homes<br>Port sheds<br>Market frontage | Multi-berth ferry interchange<br>Hillside duplex<br>Marina workshop | Linked waiting halls<br>Sheltered transfer decks<br>Bus bays<br>Stepped foundations |

### 5. Hillside terraces

Contours carry streets. Steeper shortcuts connect lower workshops and upper squares on foot.

| Reference and evidence | How to adapt it |
| --- | --- |
| **Lisbon** · Portugal<br>The rebuilt lower town fits a regular plan between older districts, including the irregular streets at Alfama. [UNESCO, Pombaline Lisbon tentative listing](https://whc.unesco.org/en/tentativelists/6226/) · [Lisbon municipality, Alfama](https://www.lisboa.pt/fileadmin/portal/temas/urbanismo/planeamento_urbano/PDM/1_alteracao/Baixa_Pombalina_Bases_Intervencao_Salvaguarda_vol_6.pdf#page=199) | Fit a formal replacement grid to the low ground and connect its ends to the surviving hillside lanes. |
| **Porto** · Portugal<br>The medieval hill settlement and harbour quarter developed at different heights above the Douro. [UNESCO, Historic Centre of Oporto](https://whc.unesco.org/en/list/755) | Place paired upper and lower centres. Carry goods along gentler approaches and people up short stair links. |

**Where it fits**

Require a usable bench and a route into a larger network. Keep steep faces, ravines and exposed ridges open. Try 5–13 m of elevation change between contour streets, with stair links at 55–145 m intervals.

1. Select a lower trade centre and an upper square on a bench.
2. Trace the longer vehicle route along contours. Where it must turn, reserve the bend before placing houses.
3. Split lots into stepped pads. Add a separate set of stair links across the contours and preserve views from landings.

**New building types needed**

A different foundation height is needed at each end of the frontage. Use a shared roof sequence with stepped bases.

| Reuse | Add | New components |
| --- | --- | --- |
| Roof hips and gables<br>Masonry materials<br>Market shops<br>Civic tower | Stepped attached houses<br>Split-level shops with uphill entrances<br>Quayside cellar warehouses | Retaining walls<br>Exposed lower storeys<br>Stair landings<br>Terrace railings |

### 6. Towers on a narrow shelf

Scarce flat ground pushes several towers onto a shared base, with transit and public spaces at different heights.

| Reference and evidence | How to adapt it |
| --- | --- |
| **Hong Kong** · China<br>Steep relief concentrates development on flat or reclaimed ground. Some complexes carry several towers over a commercial or transport podium. [Hong Kong Planning Department, hillside and waterfront](https://www.pland.gov.hk/studies/landscape/landscape_final/ch3.htm) · [Landscape types](https://www.pland.gov.hk/studies/landscape/notes/e_appendix.htm) | Draw a narrow inhabited shelf with dark, unbuilt slopes behind clusters of towers. Leave a low ferry apron between them. |

**Where it fits**

Require both a constrained buildable shelf and a major transit or employment anchor. Keep the enclosing slope legible. Test two to five shafts on each base, with two to six storeys in the base.

1. Route a trunk and a parallel pedestrian path through the shelf. Preserve an open corridor at the waterfront where present.
2. Assemble adjacent sites at transfer points. Keep delivery traffic on the lower side and plaza entrances on the upper side.
3. Cluster towers on supported pads. Leave view gaps, shorter buildings and isolated older plots between clusters.

**New building types needed**

The existing one-tower building recipe can supply shafts. Several shafts need one shared parcel and a vertical circulation model.

| Reuse | Add | New components |
| --- | --- | --- |
| Curtain walls<br>Tower setbacks<br>Roof plant<br>Elevated rail | Multi-tower residential podium<br>Transit concourse beneath shops<br>Terraced apartment slab | Linked lift cores<br>Deck gardens<br>Footbridges<br>Loading bays below the podium |

### 7. Linked high streets

Several old market centres remain visible after their housing districts grow together.

| Reference and evidence | How to adapt it |
| --- | --- |
| **London** · United Kingdom<br>The London Plan distinguishes a hierarchy of town centres and their associated high streets. [Greater London Authority, spatial development patterns](https://www.london.gov.uk/programmes-strategies/planning/london-plan/london-plan-2021/chapter-2-spatial-development-patterns) | Link former market towns, give each a short shopping street, and let new housing fill the spaces between them. |

**Where it fits**

Choose existing crossroads, shallow saddles or crossing approaches. In dry areas connect places with established water access. Try shopping frontages 4–10 m wide along a 110–430 m run.

1. Link two or more market, mill or bridge sites with a route that follows the land.
2. Keep shops on a short length of the old road. Split deep back lots into short terraces or courts.
3. Fill the gaps with newer housing on a different bearing. Preserve a few fields, commons and old paths at the seams.

**Existing kit for the first pass**

A working prototype can use existing market buildings. Attach narrow rows and shorten façade repetition for close views.

| Reuse | Add later | New components |
| --- | --- | --- |
| Market façades<br>Detached houses<br>Civic hall<br>Garden plots | Shop with flats above<br>Continuous terrace row<br>Covered market hall | Shared parapets<br>Party-wall chimneys<br>Rear passage entrances<br>Corner pub or shop bay |

### 8. Boulevards through old streets

A later avenue or former wall corridor crosses a finer network. Only the frontages along it are rebuilt together.

| Reference and evidence | How to adapt it |
| --- | --- |
| **Paris** · France<br>Major street extensions and new avenues reshaped established districts under Haussmann. [Ville de Paris, urban transformation](https://www.paris.fr/pages/haussmann-l-homme-qui-a-transforme-paris-23091) | Join a few destinations through existing blocks. Preserve side streets and realign only the rebuilt frontage. |
| **Taipei** · Taiwan<br>An avenue followed the line of the former city wall. Earlier shops and later eastward growth left distinct layers. [Taipei City Government, shophouses](https://www.gov.taipei/News_Content.aspx?n=F0DDAF49B89E9413&s=85565C3ECC0941EE&sms=72544237BBE4C5F6) · [City history](https://www.gov.taipei/cp.aspx?n=14D2637CBC4AAEC2) | Turn a former boundary into a wide movement corridor. Keep earlier shopping streets inside and add a newer centre beyond it. |

**Where it fits**

Use a dense pre-existing district on low-relief ground. Select two distinct destinations or an inherited boundary. Begin with a 23–46 m avenue and four to eight storeys facing it.

1. Pick a station, civic square, gate or bridgehead at each end. Reuse a former wall alignment where one exists.
2. Cut the corridor through the older fabric and split intersected streets. Keep unaffected back lanes and parcels.
3. Create a small square where several important routes meet. Match heights along the new frontage and retain older roofs behind it.

**New building types needed**

Wrap the street corner with an adaptable façade. Choose roofs and arcades by district history so different routes retain distinct identities.

| Reuse | Add | New components |
| --- | --- | --- |
| Shop podiums<br>Civic elements<br>Trees and lamps<br>Existing apartments | Continuous avenue apartment block<br>Wedge-shaped corner building<br>Arcaded shop row | Variable-angle corners<br>Shared cornices<br>Dormer or parapet sets<br>Colonnaded ground floors |

### 9. Courtyard blocks

Buildings form continuous street edges around a shared interior. Corner shape and rear development vary by district.

| Reference and evidence | How to adapt it |
| --- | --- |
| **Berlin** · Germany<br>Berlin’s older block edges include rear workshops, multiple courtyards and gaps left by later rebuilding. [Berlin Environmental Atlas, urban structure](https://www.berlin.de/umweltatlas/en/land-use/urban-structure/2010/map-description/) | Grow a street wall first, then add rear wings and reclaim selected interior spaces as gardens or workshops. |
| **Barcelona** · Spain<br>The Eixample combines a repeated grid with clipped corners. Its buildings have changed within a persistent street framework. [Barcelona City Council, flexible urban forms](https://www.barcelona.cat/metropolis/en/contents/flexible-urbanisms) | Use consistent corner cuts across one expansion district. Vary how much of the courtyard is built over. |

**Where it fits**

Find a coherent flat expansion area. Shorten the final row where the grid reaches a slope or existing route. Try a centreline pitch of 85–165 m and 10–19 m deep perimeter wings.

1. Subdivide an expansion into blocks. Choose square, clipped or irregular corners once per planning district.
2. Inset the street edge to make a buildable perimeter around an open courtyard. Reserve at least one access passage.
3. Attach rear wings or workshops to selected plots. Remove a few interior buildings for later gardens.

**New building types needed**

Keep the courtyard empty in the coarse roof mesh. Use several connected wings so the opening also survives simplified export.

| Reuse | Add | New components |
| --- | --- | --- |
| Brick and stone façades<br>Balcony details<br>Shop entrances<br>Courtyard trees | Perimeter apartment wings<br>Chamfered corner buildings<br>Rear courtyard workshops | Through-building portals<br>Inner façades<br>Continuous roof corners<br>Attached rear wings |

### 10. Rail-linked centres

Several dense station districts sit along a continuous railway, with lower blocks between them.

| Reference and evidence | How to adapt it |
| --- | --- |
| **Tokyo** · Japan<br>Suburban railways and land development pushed growth outward along lines, with new concentrations around junctions. [World Bank, Tokyo metropolitan region](https://documents1.worldbank.org/curated/en/183801560943706394/pdf/Case-Study-on-Tokyo-Metropolitan-Region-Japan.pdf#page=14) · [World Bank, rail and land value](https://documents.worldbank.org/curated/en/468551468165570019/pdf/936860PUB00ISB0TransportDevLV0final.pdf#page=125) | Give rail interchanges overlapping concentrations of urban activity. Keep leafier, lower patches between routes. |
| **Fukuoka** · Japan<br>Tenjin and Hakata are close transit-linked centres. Renewal around Hakata Station also improves links to the older town. [Fukuoka City, transport and growth map](https://www.city.fukuoka.lg.jp/jutaku-toshi/kaihatsu/shisei/documents/leaflet_english.pdf#page=4) · [Hakata Connected](https://www.city.fukuoka.lg.jp/jutaku-toshi/kaihatsu/toshi/HAKATA_CONNECTED.html) | Pair two distinct anchors, one commercial and one rail-focused. Keep the existing fine-grained quarter accessible between development sites. |

**Where it fits**

Use an uninterrupted rail corridor, a pair of centres and enough room at each stop for a forecourt and connecting streets. Test 0.75–1.9 km between stops. Trace 350–780 m of walking distance from their entrances.

1. Connect existing destinations by rail. Add interchange stops where separate routes meet.
2. Trace walking distances from actual station entrances, including crossings and grade changes. Concentrate shops and taller buildings on the reachable sides.
3. Place fine-grained back streets beyond the forecourt and lower homes in the gaps. Reserve pedestrian links across the rail barrier.

**New building types needed**

The existing station canopy is sufficient for minor stops. Interchanges need entrances, transfer halls and walkable links on both sides.

| Reuse | Add | New components |
| --- | --- | --- |
| Rail viaduct<br>Trains and platform shelters<br>Shopfronts<br>Office towers | Station hall with multiple exits<br>Retail and office building over a station<br>Small mixed-use infill block | Exit stairs and lifts<br>Platform crossovers<br>Covered shopping streets<br>Concourse roofs |

### 11. Basin corridors and centres

A broad urban floor holds several centres connected by transit, arterials or former water routes.

| Reference and evidence | How to adapt it |
| --- | --- |
| **Los Angeles** · United States<br>Arterials and freeways connect several centres. Commercial activity gathers along the major roads. [City of Los Angeles, urban form](https://planning.lacity.gov/odocument/305ba2b2-9e26-436b-b6f7-5ad74e6731fa/GPF_FEIR_DEIR2.2_p1-40.pdf) | Space secondary centres along corridors with different catchments. Fill between them with lower neighbourhoods and occasional light industry. |
| **Mexico City** · Mexico<br>The central grid preserves earlier alignments while growth filled the surrounding valley. Canal cultivation survived at Xochimilco. [UNESCO, Mexico City and Xochimilco](https://whc.unesco.org/en/list/412) | Keep an older plaza and its streets within a broader basin network. Reserve a wet agricultural margin with its own canals. |
| **Osaka** · Japan<br>Rivers and canals carried goods. Several filled waterways subsequently became streets and green walks. [Osaka City, river history](https://www.city.osaka.lg.jp/kensetsu/page/0000010878.html) · [Osaka City profile](https://www.city.osaka.lg.jp/contents/wdu020/enjoy/en/overview/content_CityProfile.html) | Retain a few canals, convert others to linear parks or streets, and keep warehouse parcels aligned with their former banks. |

**Where it fits**

Choose broad connected ground. Map seasonal drainage, active channels, former water alignments and foothill passes before placing trunk routes. Start with centres 1.4–4.8 km apart and 70–160 m between local streets.

1. Seed independent centres at a plaza, freight transfer, old crossing or pass. Link them along feasible corridors.
2. Choose a dominant corridor history for each route, such as a market causeway, former canal or wide arterial. Retain active drainage.
3. Grow neighbourhood grids from separate centres. Put working yards at transfers, homes inside blocks and larger shops at major intersections.

**Existing kit for the first pass**

Choose one or two locally consistent frontage types. Existing sheds and houses can test the network before adding corridor-specific architecture.

| Reuse | Add later | New components |
| --- | --- | --- |
| Low houses<br>Warehouse sheds<br>Commercial podiums<br>Tanks<br>Garden plots | Courtyard homes around a plaza<br>Low commercial strips<br>Canal-side warehouses | Shaded shop galleries<br>Loading aprons<br>Parking courts<br>Canal parapets and service stairs |

### 12. Planned housing in parkland

Housing groups share schools, shops and green walks. A transit centre serves several groups.

| Reference and evidence | How to adapt it |
| --- | --- |
| **Singapore** · Singapore<br>Public housing towns combine precinct shops with larger town centres, schools, parks and coordinated pedestrian and transit networks. [Housing & Development Board, town design](https://www.hdb.gov.sg/about-us/our-role/plan-and-design-towns) | Assign facilities to groups of homes at several scales. Connect housing entrances directly to the town centre and transit. |

**Where it fits**

Use buildable terraces or a contiguous expansion area with a transit link. Protect watercourses and keep public paths on firm land. Group three to seven buildings around a court and test 300–750 m walks to services.

1. Reserve the station, school grounds, neighbourhood shops and continuous open space before placing homes.
2. Group slabs or point blocks around pedestrian courts. Keep service loops at the edge and connect every entrance to a footpath.
3. Replace a few older blocks near the station while retaining mature trees and established routes to schools.

**New building types needed**

Long residential roof lines, open ground floors and shared facilities distinguish a housing precinct from an office cluster.

| Reuse | Add | New components |
| --- | --- | --- |
| Apartment façades<br>Park trees<br>Play courts<br>Civic elements | Long residential slabs<br>Point apartment blocks<br>Neighbourhood school<br>Market and community hall | Open ground floors<br>Covered walkways<br>Shared lift cores<br>School courtyards |

## Six fictional regions across generations

| Geography | Successive districts | What remains in view |
| --- | --- | --- |
| **Mountain strait**<br>A short, sheltered coast beneath a steep ridge | Harbour towns and ferries → Hillside terraces → Towers on a narrow shelf | The landing predates the ridge road. Stairs still reach the old upper settlement after towers consolidate the limited low sites around the terminal. |
| **Great Plains junction**<br>A railway crossing and an older diagonal wagon road | Surveyed grid → Linked high streets → Rail-linked centres | A small grain town follows field lines. Shops line the older diagonal. Growth follows commuter stops once rail demand develops. Winter changes the ground and roof cover while roads stay fixed. |
| **Delta with working canals**<br>Dry levees along a tidal shipping channel | Basin corridors and centres → Large blocks and inner lanes → Planned housing in parkland | Settled banks carry deep merchant blocks. Active canals still reach freight sheds, a retired canal becomes a green walk, and new housing sits back from the marsh. |
| **Beach railway**<br>A chain of dune-backed settlements and a protected cove | Linked high streets → Rail-linked centres → Meeting street grids | A market road connects centres behind the dunes. Rail raises density at a few inland stops. New plats meet older streets at planted wedges, with footpaths to the sand. |
| **Dry basin capital**<br>A spring-fed market and a pass beyond a seasonal wash | Basin corridors and centres → Courtyard blocks → Boulevards through old streets | Early streets follow reliable water access. Compact courts line the plaza. A later avenue links it to the pass while the wash remains clear. |
| **Snowy river city**<br>A sheltered bench at a river crossing | Surveyed grid → Rail-linked centres → Courtyard blocks | The crossing sets the street direction. Rail adds a second centre. New courtyard wings shelter some walks while broad streets still connect both districts. |

## How to use the data

Use the `families` object in [layouts.json](layouts.json) as a catalogue. Match at least one `landforms` value and confirm the local condition in `terrain`. For a candidate's terrain ID, look up the suggested `anchors` value in [the landscape catalogue](landscapes.json) under `placement.attract`. Exclude `placement.exclude` from all overlapping landscapes before scoring by access, existing neighbours and settlement history. For example, an estuary favours `deep_quay` for a freight corridor and `bridge_landing` for a meeting of surveys. Keep both districts on firm ground outside the tidal flats. Then apply climate and shoreline rules. If no candidate fits, keep the land open or agricultural. The broad `geographies` list combines compatible forms and modifiers for browsing. Matching snow alone gives no reason to place a city.

Parameter ranges are starting points for synthetic variation. Choose a pitch or corner cut once per survey and let individual frontages vary within that frame. The same pitch should cross tile boundaries. Use `cities` to trace a design observation to its sources and `recipes` for examples of successive generations.

## Checks before shipping a new layout

- Fly the same route twice, reverse the load order of the tiles and seek to a later time. Compare road crossing coordinates, parcel IDs and door locations.
- Trace a household to a shop and a freight depot to the regional network. Check stairs, ferries, ramps and crossings by permitted travel mode.
- Overlay building footprints on pavement, waterways, rail clearances and dry-ground masks. Check both the corners and edges. A straight road chord can cross a cove even when both ends are on dry ground.
- Compare the roof and night-light maps at every detail level. Courtyards, dark ridges, dispersed villages and working harbour water should survive downsampling.
- Repeat on a narrow island and a broad plain with the same seed. The available land and transport anchors should force different street structures.
