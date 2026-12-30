# Airports from the window

From a few kilometres up, the most legible details are relationships. A long strip has a narrower companion taxiway. The large pale aprons between taxiways and buildings have to accommodate aircraft turning around. The passenger side has a very different roofline and road pattern from the freight side. This is the organising principle behind Estuary’s fictional airports.

[Compare the 23 models and open the component inventory](Terminals.html) · [Jump to the Google Maps satellite study](Terminals.html#maps)

[![Three passenger terminals, two satellites, three runways and four rail tracks](../previews/Terminals/airportHub-plan.jpg)](../previews/Terminals/airportHub-plan.jpg)

## Ground detail at window height

The [Georgia airport pavement survey](https://www.dot.ga.gov/InvestSmart/Aviation/GAAirportsDocuments/Atlanta-PUJ.pdf#page=34) and [FAA pavement photographs](https://www.faa.gov/documentLibrary/media/advisory_circular/150-5320-17/150_5320_17_complete.pdf#page=25) informed the sealed joints, replacement panels and irregular fractures. The [Birmingham runway photograph](https://www.gov.uk/government/news/aaib-report-se-mao-runway-excursion-birmingham-airport) shows the concentration of rubber near touchdown. The [airfield mowing photographs](https://www.airport-technology.com/contractors/apron_clean/trilo/) informed the alternating swaths in the infield.

[World.metal](../Native/Assets/World.metal) measures distance from the nearer threshold of each active runway. The darkest streaks follow the wheel paths alongside the aiming marks and thin out along the rollout. At gates, oil and tyre marks follow the stop position and the direction of the lead-in. These patterns represent past use and stay in place when a host animates the aircraft and bridge. They do not accumulate during playback.

[AirportGround](../Native/EstuaryKit/AirportGround.swift) keeps the original survey widths for routing. It draws the gate wear 1 mm above the supporting slab, the lead-in 3 mm above it and the stop bar 4 mm above it. A line can step up onto a higher taxiway. [AirportGrain](../Native/EstuaryKit/AirportGrain.swift) generates a single 512 × 512 texture with ten mip levels for the renderer. Reusing this tile at several scales keeps the detail tied to the ground as the camera moves. The distant flight atlas retains the airport plan and omits the fine wear.

Mainland grass follows the terrain through the perimeter fence. The mowing stripes fade over about 105 m. The colour, dry patches and blade texture blend into the surrounding terrain over about 360 m, with small variations that break up straight edges. The aerial map uses the same nominal distance and draws roads and buildings over the grass. On reclaimed islands the seawall still defines the exact edge of the grass.

## Airfield operations

The [Window Seat operating guide](WindowSeatAirportOperations.md) covers the shared traffic clock, 15 aircraft variants, widebody aprons, marshalling, closures and the fleet audit. The Estuary viewer uses the same schedule with a lightweight airliner mesh.

Open **Window → Model Reference → Sites** and select an airport. **Jump to → Pushback** follows a jet from its stand. Try **Departure queue** on Starfish with seed 1847 to see one jet wait while another turns onto 27L. Use **Short final** to approach the other runway. Pause, orbit or zoom in to inspect the boards, and choose **Dusk** or **Night** in the lighting picker. **Flow** switches the active direction. **Variation** changes magnetic north without moving the pavement.

After building the Mac app, these commands create an offline, interactive map of the 15 airport families for a chosen seed. It includes the native plans, flight samples, named routes and close-ups. Select a passenger gate on the map or in the list. Gray squares mark service parking. Select the runway by its landing or takeoff designator. **Taxiways** toggles the lane names and one-way arrows. **Watch departure queue** appears when the schedule has a longer wait at the second position.

```sh
ESTUARY_SEED=1847 .native/Estuary.app/Contents/MacOS/Estuary --airport-ops .native/airfields
node tools/airport-operations.mjs .native/airfields .native/Airport-operations.html
open .native/Airport-operations.html
```

### From the gate to the runway

[AirportNetwork](../Native/EstuaryKit/AirportNetwork.swift) records the stand lead-ins and taxiway centrelines in local metres. It retains the path across a runway even where the paint stops. The builder splits the lines at junctions and names continuous runs. A one-way segment runs from `a` to `b`, including after a closure. The planner searches arrivals and departures separately at each runway end and rejects hairpin turns.

On the large fields, traffic runs east along the central apron collector and west on the parallel beside the inner runway. Crossovers let aircraft switch routes before reaching the next runway feeder. Traffic for the widebody satellite enters the gate row beside maintenance and leaves by the western feeder. The long Delta and Orchard piers have a separate passing lane 108 m from the pushback line. On compact fields, the pier courts have paired lanes 100 m apart, the crescent has five exits across the apron, and the satellites have paired passages. The regional and crescent layouts use one-way lanes past the main widebody gates and keep the outer connections reversible.

Zoom in with **Taxiways** enabled to see yellow one-way arrows. On the four-pier field, compare **Arrival** and **Departure** at an inner gate. The teal route follows the U at the back of the court on one leg. Both legs use the same direction past the gate.

Call `route(stand:runway:reverse:arriving:)` on the assembled network for the ordered points between the stand entrance and runway. Use `routeNames` with the same arguments for the signs in travel order. The aircraft parks nose-in and pushes back onto that path. An arrival rolls out to the far exit and follows its path back to the stand. The map shows the planned path and the scheduled flights separately. Selecting a route never changes another aircraft's clearance.

[AirportTraffic](../Native/EstuaryKit/AirportTraffic.swift) generates a repeating schedule when the field is built. A regional field has three turns per cycle, the other compact fields have four, and a large airport has six when all slots are available. Each flight has a stand, a straight final, flare, rollout, taxi in, gate stop, pushback, taxi out, queue, hold, line-up, takeoff and climb. On a single strip the two streams share the runway. On parallel strips the runway nearest the terminal handles departures. The others receive arrivals. Transverse runways are available for route planning and stay inactive for takeoffs and landings.

The scheduler checks aircraft positions twice a second and reserves runway occupancy for final approach, rollout, line-up, departure and taxi crossings. It shifts arrivals or delays a pushback to avoid a conflict. During the tow, the 18-second tug release and the first 96 m clear of release, the scheduler also checks for aircraft facing each other within 300 m along the same line. Passing on a separate lane remains possible.

The queue sits 132 m of taxi travel before the hold. The first aircraft stops with its reference 123 m from the runway centreline, leaving 48 m to the painted bar at a square approach. The 777-9 nose is about 12.7 m short of that bar. The [FAA traffic procedures](https://www.faa.gov/air_traffic/publications/aim_html/chap4_section_3.html) inform the sequence. The spacing and timing are simulation choices. The schedule is deterministic and uses one flow per cycle. Weather, wake categories, external pilots, radio clearances and live rerouting are outside the model. Detailed world scenes and the Mac viewer animate the aircraft. The distant flight atlas retains static coverage.

### Markings, signs and lights

[AirportSigns](../Native/EstuaryKit/AirportSigns.swift) uses the [FAA marking and sign conventions](https://www.faa.gov/air_traffic/publications/aim_html/chap2_section_3.html). The local runway angle and field rotation give the true bearing. Subtract the east-positive variation, round to the nearest ten degrees, and display 01 through 36. A westbound set reads **27L, 27C, 27R** left to right from the approaching pilot's perspective. The same physical strips read **09R, 09C, 09L** in that order from the other end. The fictional world starts at zero variation. A host can supply `magneticVariation` in radians on the field plan. The viewer accepts degrees.

Yellow on black identifies the current lane. Black on yellow gives turn directions. White on red identifies the runway at a hold. Two solid and two dashed yellow lines span the connector, with the solid lines toward the waiting jet.

[AirportLights](../Native/EstuaryKit/AirportLights.swift) places green taxiway centrelines and blue edges around intersections, directional thresholds and ends, runway centreline and edge lights, touchdown bars and four-light approach slope indicators. The available ground before the perimeter road or seawall limits the approach bars. The [FAA lighting guide](https://www.faa.gov/air_traffic/publications/atpubs/aim_html/chap2_section_1.html) describes the colour changes and viewing directions.

[Route coverage](../Native/Tests/AirportNetworkTests.swift) includes 80 compact layouts and 88 large layouts on land and offshore. [Traffic tests](../Native/Tests/AirportTrafficTests.swift) compare both flows, intersecting occupancy times, ground separation and replay boundaries. [Sign tests](../Native/Tests/AirportSignsTests.swift) match physical boards to route names and runway ends. [Light tests](../Native/Tests/AirportLightTests.swift) check colour, spacing and support.

## Road loops, open wings and islands

[Eight airport plans](TerminalArchitecture.md) compare the arrangement of roads, passenger buildings and contact gates. The four public loops put a garage, hotel or shuttle inside the roads. The other four plans explore a Y, a garden junction, a radial roof and two linked halls. [Open the same-scale plans](Terminals.html#cores) to compare the footprint independently of camera angle.

[![Two runway islands and their channel](../previews/Terminals/island-shore.jpg)](Terminals.html#offshore)

## Four ways to meet the water

The [coastal comparison](Terminals.html#offshore) holds seed **1847** fixed. Each airport takes a shoreline idea from a different satellite view. Terminal buildings and runway patterns can be chosen independently in the model viewer.

| Procedural airport | Shoreline study | What changes at the water | Bridge | Enclosed land |
| --- | --- | --- | ---: | ---: |
| [Terraces · (5, 30)](../previews/Terminals/island-field.jpg) | [Haneda](https://www.google.com/maps/@35.536,139.798,14z/data=!3m1!1e3) | A 4,230 m runway sits on its own island. [Four taxiway bridges](../previews/Terminals/island-channel.jpg) and a maintenance crossing span 690 m of water. | 4.2 km | 18.65 km² |
| [Boulevard · (−45, 31)](../previews/Terminals/west-field.jpg) | [San Francisco](https://www.google.com/maps/@37.618,-122.376,14z/data=!3m1!1e3) | The two pairs of intersecting strips project on perpendicular headlands. A narrow inlet shelters the maintenance apron. | 4.2 km | 17.51 km² |
| [Starfish · (−55, 59)](../previews/Terminals/star-field.jpg) | [Sydney](https://www.google.com/maps/@-33.9552,151.177,14z/data=!3m1!1e3) | Unequal tips cap two runway extensions. The water reaches well inside the airfield between them. | 4.8 km | 17.73 km² |
| [Fan · (−26, −64)](../previews/Terminals/fan-field.jpg) | [Hong Kong](https://www.google.com/maps/@22.3165,113.918,14z/data=!3m1!1e3) | The outer runway projects beyond a deep inlet. A diagonal runway meets the opposite end. | 4.2 km | 17.75 km² |

The earlier rectangular platform measured 5,570 × 4,370 m, or 24.34 km². The first three sites keep their original mainland junctions. At these sites the area inside the seawalls falls by 23%, 28% and 27% respectively. These measurements exclude bridges, breakwaters and the maintenance landing. They describe plan area only. Water depth and the slope of the underwater works also affect fill volume.

The [seawalls](../Native/EstuaryKit/AirportShoreline.swift) follow the runway thresholds, parallel taxiways, freight yards and fuel farm. A survey compares the distance to land at the two ends of the field. This steers the choice of layout and changes the setbacks of the exposed quays. The terrain grid, close-up grass surface and flight renderer use the same polygons. An 8 m distance texture keeps inlets visible between samples of the 512 m flight grid.

The road and railway share a bridge. Its 590 m ramps rise 16 m at each end, a 2.71% grade. The road graph follows the ramps, with a fork at the mainland. The rail portals imply onward connections. Bridge traffic and the train are static. Lengths in the table measure the bridge between abutments. A neighbouring headland can be closer to the airport. The detached runway uses 63 m taxiway decks inspired by [Haneda’s engineering drawings](https://www.jpci.or.jp/NR/pdf/42.pdf#page=4). The number of decks and the 690 m channel belong to the fictional site.

The [terrain survey](../Native/EstuaryKit/SettlementAtlas.swift) scores 54 potential sites on land. Relief limits the options in valleys. High demand raises the cost of using scarce flat land. The [offshore survey](../Native/EstuaryKit/AirportReclamation.swift) then checks water depth, distance to the city, clearance from headlands and the grade at a possible bridge landing. [Island works](../Native/EstuaryKit/AirportIsland.swift) add the cap, stepped seawalls, maintenance dock, breakwater, viaduct and rail portals. These are scenery choices. Soil settlement, shipping lanes, flood engineering and historical land acquisition are outside the model.

## Reading the maps

These maps are visual references from different publication dates. Use current official charts for navigation. Each city contributes a reusable feature, independent of where it appears in the procedural world.

| Metro and source | Pattern visible in the reference | Use in Estuary |
| --- | --- | --- |
| [Chicago O’Hare · FAA diagram](https://aeronav.faa.gov/d-tpp/2611/00166ad.pdf#page=1) | Long parallel runways, a much denser web of taxi links, and distinct cargo aprons | Stagger the ends of the strips. Include diagonal exits and transverse connectors. |
| [Los Angeles · FAA diagram](https://aeronav.faa.gov/d-tpp/2508/00237ad.pdf#page=1) | Paired runway directions and dedicated western aircraft maintenance space | Keep the heavy maintenance hangars out of the terminal precinct, with wide clear fronts. |
| [San Francisco · FAA diagram](https://www.faa.gov/air_traffic/publications/media/AIP_Basic_dtd_3-21-24_POST.pdf#page=1061) | Multiple boarding areas fan out around the airport entrance inside a constrained site | Bend a concourse into a series of shallow angled bays. Gates follow each bay’s outward normal. |
| [Seattle–Tacoma · FAA layout](https://www.faa.gov/sites/faa.gov/files/airports/planning_capacity/profiles/SEA-Airport-Capacity-Profile-2018.pdf#page=1) | Three parallel strips with the terminal and service areas concentrated on one side | Let the apron, passenger loop and service road stack behind a runway pair. |
| [Tokyo Haneda · Ministry of Land, Infrastructure, Transport and Tourism, p. 2](https://www.mlit.go.jp/common/001885216.pdf#page=2) | Three passenger terminals and distinct freight areas beside runways of different lengths. The four strips shown range from 2,500 to 3,360 m long and are 60 m wide. | Vary strip length and use separate passenger and cargo aprons. Place trucks on the back of the cargo sheds. |
| [Osaka Kansai · airport map](https://www.kansai-airport.or.jp/en/map) and [operator’s dimensions](https://www.kansai-airports.co.jp/en/business/airports-kix/) | Two airport islands with 3,500 and 4,000 m strips. Terminal 1 stretches 1,672 m across its main building and wings. | Give large terminals kilometre-scale reach. Break the long roofs into repeated vaults and skylights. |
| [Sydney · Airservices Australia diagram](https://www.airservicesaustralia.com/aip/current/dap/SSYAD01-187_26NOV2026.pdf#page=1) | Separate domestic and international precincts, multiple runway directions and long connecting taxiways | Allow separated satellite concourses with clear movement routes along both faces. |
| [Melbourne · Airservices Australia diagram](https://www.airservicesaustralia.com/aip/current/ersa/FAC_YMML_26NOV2026.pdf#page=1) | Crossing runway axes and many opportunities to hold short of a runway | Place hold markings and signs at runway approaches. Preserve broad grass infields between strips. |
| [New York JFK · FAA diagram](https://aeronav.faa.gov/d-tpp/2601/00610AD.PDF#page=1) | Multiple terminal groups and ramps around a central landside system | Vary pier lengths, size gates for different aircraft, and separate public traffic from the apron. |
| [Newark Liberty · FAA data](https://www.faa.gov/air_traffic/publications/atpubs/aip_html/part3_ad_2.0_new_jersey.html) | One oblique runway crosses two longer parallel runways near one end | Place the shorter runway and its taxiway on their own bearing and clear the exit lights around both intersections |

## From the satellite views to the kit

At [Kansai](https://www.google.com/maps/@34.435,135.24,15z/data=!3m1!1e3), a thin concourse widens at the arrivals hall. The station fits alongside the entrance. At [O’Hare](https://www.google.com/maps/@41.978,-87.905,15z/data=!3m1!1e3), several different piers share a road loop. The [airport hotel](https://www.flychicago.com/ohare/servicesamenities/amenities/pages/hotel.aspx) connects to the terminals and the Blue Line. In the model, follow a passenger from the platform, over the car lanes by covered bridge and into a numbered hall. The hotel and the long-stay garage have their own road access.

[Seattle](https://www.google.com/maps/@47.4488,-122.3094,15z/data=!3m1!1e3) shows three parallel strips of different lengths, with curved connecting pavement around large grass islands. Its [runways](https://portseattle.org/page/sea-airport-basics) provide scale for the staggered trio. [Los Angeles](https://www.google.com/maps/@33.942,-118.415,15z/data=!3m1!1e3) shows how much clear space a maintenance hangar needs outside the doors. [Haneda](https://www.google.com/maps/@35.5497,139.7842,15z/data=!3m1!1e3) places its passenger access corridor between busy aprons. These examples led to the separate passenger, freight and maintenance precincts.

[San Francisco](https://www.google.com/maps/@37.6165,-122.3881,15z/data=!3m1!1e3) informed the angled gate faces. [JFK](https://www.google.com/maps/@40.645,-73.783,14z/data=!3m1!1e3) and [Sydney](https://www.google.com/maps/@-33.938,151.17,14z/data=!3m1!1e3) show the extent of taxi routes between independently shaped buildings. [Melbourne](https://www.google.com/maps/@-37.669,144.838,15z/data=!3m1!1e3) shows several ages of pavement, broad infields and a crossing runway. Estuary also varies the pavement at crossings. The model uses original geometry throughout. No map images or map services are bundled.

| [Crescent apron](../previews/Terminals/airportArc-apron.jpg) | [Rail transfer and hotel](../previews/Terminals/airportHub-transfer.jpg) |
| --- | --- |
| ![Bridges and stand lines follow the curved concourse](../previews/Terminals/airportArc-apron.jpg) | ![Two parked trains beside the café, taxis, glazed bridge and hotel](../previews/Terminals/airportHub-transfer.jpg) |

## Rings and crossings

[Compare nine combinations in the gallery](Terminals.html#fields). The gate layout and runway layout are independent choices on the larger plot. All three plans put the public entrance to the south and the hangars and freight apron to the east. The charter apron moves to fit the remaining space beside the transverse runway.

| [Rotunda](../previews/Terminals/airportRotunda-gates.jpg) | [Twin courts](../previews/Terminals/airportCourt-gates.jpg) | [Three wheels](../previews/Terminals/airportWheels-gates.jpg) |
| --- | --- | --- |
| ![Oval and garage](../previews/Terminals/airportRotunda-court.jpg) | ![Four garden sectors](../previews/Terminals/airportCourt-court.jpg) | ![Spokes and lantern](../previews/Terminals/airportWheels-court.jpg) |
| 1,276 × 652 m oval, 41 gates | Two 490 m rings, 24 gates each | 308, 342 and 308 m satellites, 53 gates |
| ![Grid crossing](../previews/Terminals/airportRotunda-crossing.jpg) | ![Oblique crossing](../previews/Terminals/airportCourt-crossing.jpg) | ![Offset crossing](../previews/Terminals/airportWheels-crossing.jpg) |

**Parallel.** Two 4,230 m and 3,670 m strips have 618 m between their centre lines. The detached island version increases spacing to 1,398 m. The terminal and runway controls in the model viewer are independent.

**Grid.** In [San Francisco’s satellite view](https://www.google.com/maps/@37.6165,-122.3881,14z/data=!3m1!1e3) each parallel runway crosses both members of the other pair. The [central garage](https://www.google.com/maps/@37.618,-122.385,16z/data=!3m1!1e3) sits inside a loop of roads and terminals. Estuary wraps that arrangement into a continuous oval. The [FAA layout](https://www.faa.gov/sites/faa.gov/files/airports/planning_capacity/profiles/SFO-Airport-Capacity-Profile-2019.pdf) also shows the staggered threshold positions.

**Diagonal.** [Newark](https://www.google.com/maps/@40.705,-74.163,15z/data=!3m1!1e3) uses runway 11/29 across the two 04/22 strips. Its [FAA runway data](https://www.faa.gov/air_traffic/publications/atpubs/aip_html/part3_ad_2.0_new_jersey.html) informed the 69° angle. Here a 2,100 m runway and its taxiway cross the main pair near their western ends.

**Offset.** At [JFK](https://www.google.com/maps/@40.645,-73.783,14z/data=!3m1!1e3) both 13/31 strips cross 04L/22R, while 04R/22L sits beyond the runway ends. The [FAA data](https://www.faa.gov/air_traffic/publications/atpubs/aip_html/part3_ad_2.0_new_york.html) distinguish two crossings from four. Estuary preserves this relationship inside a more compact site. The three satellite hubs also borrow the idea of an underground connection from [Charles de Gaulle Terminal 1](https://www.parisaeroport.fr/docs/default-source/groupe-fichiers/presse/2014_03_25-presse-dp-pcg_airport_40th_anniversary_en.pdf#page=5).

[AirportRings.swift](../Native/EstuaryKit/AirportRings.swift) sweeps the glazing and roof profile around a closed curve. Gates are spaced by distance along the wall so they stay apart at the ends of the oval. The wall normal sets the aircraft heading. A taxi lane follows the curve 126 m outside it. Raised walks lead into the [parking court](../Native/EstuaryKit/RotundaCourt.swift).

[AirportCrossings.swift](../Native/EstuaryKit/AirportCrossings.swift) defines the four large-field runway patterns in metres. The pavement, numbers, threshold markings, exits and taxiways rotate together. At each intersection [the pavement builder](../Native/EstuaryKit/AirportPavement.swift) cuts the secondary surface to the actual outline of the primary runway, including at oblique angles. The two headings share a level deck. Both sets of markings and tyre streaks stop 6 m before the crossing. Taxiway holds flank the crossings. Only the two long parallel runways have moving aircraft in these configurations.

## Road and apron separation

Each [frontage](../Native/EstuaryKit/AirportFrontage.swift) sets the length of its passenger loop. The station and hotel lifts set the gaps in the coach bays. The [Crescent wing](../Native/EstuaryKit/AirportCrescent.swift) uses the same angles for the glass wall, the 33 boarding bridges and their entry points on the taxi lane.

The [three central loops](../Native/EstuaryKit/AirportCoreRoads.swift) have different approach splits, parking ramps and internal roads. The two [forked terminals](../Native/EstuaryKit/AirportBranchDrive.swift) place the transport building or garden inside the turning ends. [Starfish](TerminalArchitecture.md#starfish-at-the-kerb) extends the hall to the city side of the apron before admitting road traffic.

## Generator

On land, the host grades and rotates a **4,700 × 2,380 m** rectangle for compact sites or **5,400 × 4,200 m** for the 11 large designs. The local X axis follows the main runway pair. The entrance lies at the midpoint of the +Z edge. The city road, terminal loop and bridges share that axis. [AirportLayout.swift](../Native/EstuaryKit/AirportLayout.swift) schedules the halls, fingers, gate positions, runway lengths, exits, hangars and freight buildings. [Airports.swift](../Native/EstuaryKit/Airports.swift) assembles the plan once for the viewer or instantiates it in a flight, where it adds moving vehicles. [AirportInterchange.swift](../Native/EstuaryKit/AirportInterchange.swift) builds the street and station side from the same seed.

The following compact-site counts apply to seed **1847**. A terminal has its own check-in hall. A finger, satellite or gallery is part of a terminal. A runway exit includes a threshold link or angled turnoff. A connecting taxi route between the parallels is a separate feature.

| Family | Passenger terminals | Runway dimensions in metres | Parallel taxiways / exits | Contact / remote stands | Concourse design |
| --- | ---: | --- | --- | --- | --- |
| [Regional](../previews/Terminals/airportLocal-gates.jpg) | 1 | 2,450 × 45 | 1 / 4 | 14 / 8 | Two short fingers, a 518 m frontage |
| [Crescent](../previews/Terminals/airportArc-gates.jpg) | 1 | 3,900 × 60 | 1 / 8 | 33 / 4 | One tapered vault with 33 radial stands, three links and a 580 m check-in hall |
| [Piers](../previews/Terminals/airportPiers-gates.jpg) | 2 | 3,900 × 60 and 3,020 × 45 | 2 / 16 | 36 / 12 | Two piers per hall, with round outer lounges and broader inner end bays |
| [Satellites](../previews/Terminals/airportHub-gates.jpg) | 3 | 3,900 × 60, 3,020 × 45 and 3,350 × 45 | 3 / 26 | 41 / 4 | Two separate concourses and five gates on the centre hall |

On compact sites the longer primary strips vary from 3,600 to 3,900 m. The taxiway pavement is 25 m wide with a 3 m shoulder on each side, comparable to the widths illustrated in the [FAA’s historical design table](https://www.faa.gov/documentLibrary/media/Advisory_Circular/AC_150_5300_13_CHG17_consolidated.pdf#page=57). The runway number uses magnetic heading rounded to tens of degrees. Left and right swap at the opposite threshold, and centre stays centre. The three-runway example fits a compact 333 m centre spacing. The kit makes no claim of independent simultaneous runway operations or compliance with flight standards.

The original terminal counts above exclude the two new widebody gates on the dedicated satellite. Pier tips vary with the seed. Each satellite has seven or nine gates per face. A gate starts at an exposed wall and grows outward. Its bridge, nose stop, wing stripes, carts and aircraft use the same direction, even on the arc. Some stands remain empty. A 38 m airliner mesh has windows, wings, tail, undercarriage and engines. The larger aircraft are scaled interpretations of this airframe.

### Passenger and support facilities

| Family | Train platforms | Covered transfers | Hotels | Short-stay lots / garage complexes | Hangars / cargo sheds / warehouses |
| --- | --- | ---: | ---: | --- | --- |
| Regional | 96 m shuttle | 1 | 1 | 2 / 0 | 2 / 2 / 2 |
| Crescent | 120 m metro | 2 | 1 | 2 / 1 | 3 / 3 / 3 |
| Piers | 168 m express | 2 | 2 | 4 / 2 | 4 / 3 / 4 |
| Satellites | 168 m express and 120 m metro | 2 | 2 | 6 / 3 | 4 / 4 / 5 |

Each island has two tracks. The deck stays level above the distribution road before descending to a portal inside the plot. The trains are parked scenery. Regional rail routing and station calls remain separate. The satellite headhouses suggest an underground transfer. The model does not build the tunnel or interior rooms.

Each airport also gets a planted station café court, taxi rank, covered coach bays, crossings, a rental centre with fleet parking, a coach depot, a control tower, radar, rescue garage, fuel storage, marked freight courts, perimeter fencing and patrol roads. Cars, coaches and freight vans follow fixed loops. Aircraft use the generated schedule. The model omits passenger simulation and fuel dispatch.

[AirportTests](../Native/Tests/AirportTests.swift) check component counts, seed variation, runway designations, gate separation, deterministic emission, plot containment, motion and speed. [AirportInterchangeTests](../Native/Tests/AirportInterchangeTests.swift) check station and parking counts, train placement, bridge clearance and continuity from platform to portal.
