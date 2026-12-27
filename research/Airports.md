# Airports from the window

From a few kilometres up, the most legible details are relationships. A long strip has a narrower companion taxiway. The large pale aprons between taxiways and buildings have to accommodate aircraft turning around. The passenger side has a very different roofline and road pattern from the freight side. This is the organising principle behind Estuary’s fictional airports.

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

## Generator

The host selects a graded plot, its orientation and an entrance toward the city. The local coordinate system covers 4,700 by 2,380 metres. The runway designation uses the strip's world heading rounded to tens of degrees. Left and right swap at the opposite threshold.

| Family | Runways | Passenger side |
| --- | --- | --- |
| Piers | 3,600–3,900 m plus 3,020 m | Four fingers with gates on both sides, a larger end stand and eight remote parking positions |
| Satellites | 3,600–3,900 m plus 3,350 m | Two separate double-sided concourses with 36 stands in total |
| Crescent | 3,600–3,900 m | Eleven adjoining angled bays connected to the main hall by three corridors |
| Regional | 2,450 m | Two short piers, smaller frontage, fewer hangars and surface parking |

A gate starts at a wall and builds outward, so the bridge, nose stop, safety stripes, carts and parked aircraft agree even on the curved concourse. Some stands remain empty. The reusable 38 m aircraft mesh has its own windows, swept wings, tail, undercarriage and engines. Scale and colour vary per instance. Larger aircraft are scaled interpretations of this same airframe.

The airport shares the scene's native instancing, visibility and motion buffers. Aircraft accelerate from taxi speed, roll down each runway, slow for the turn and return along a parallel taxiway. Public coaches and cars circulate around a covered transfer island. A van uses the truck court behind the cargo buildings. Separate service vehicles circulate inside the maintenance and cargo aprons. These are repeated visual motions. No takeoff, approach, separation control, passenger simulation, magnetic variation, crosswind runway or reclaimed-island construction is assumed. The generator borrows features across all nine areas without replicating any exact airport.

The airport tests check deterministic geometry, alignment of data for Metal, mesh availability, plot containment and speed bounds at every animation sample, including the loop boundary. A second check exercises all four families with five seeds each. It fits conservative circles around the airframes, tests spacing between stands, checks moving aircraft against those envelopes and verifies that public and service traffic stay in separate zones. These margins are visual design checks, independent of operational aviation standards.
