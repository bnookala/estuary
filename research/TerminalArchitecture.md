# Eight ways to arrange an airport

Trace the access road in the [comparison gallery](Terminals.html). In Bay arc, drivers pass under a terminal to reach four parking decks. In Boulevard, seven terminals line a long loop around the shuttle. Bridges carry pedestrians above the cars. Aircraft turn in the gaps between piers on the opposite side.

Select a model to see its render or an airport code to open Google Maps. Figures describe the fictional layouts at seed **1847** on **5.4 × 4.2 km** inland plots. Each hall has its own check-in area. Gate totals include empty stands with boarding bridges. The [runway layout](Airports.md#rings-and-crossings) can vary independently.

| Model | Halls | Contact gates | What to look for | Satellite reference |
| --- | ---: | ---: | --- | --- |
| [Bay arc](../previews/Terminals/airportBay-gates.jpg) | 4 | 57 | Four sectors of [central parking](https://www.flysfo.com/to-from/parking/domestic-hourly) enclose a light well. Follow the forked pier to the central rotunda. The approach passes below the international hall between two short arrival loops. | [San Francisco · SFO](https://www.google.com/maps/@37.618,-122.385,16z/data=!3m1!1e3) |
| [Fan](../previews/Terminals/airportFan-gates.jpg) | 3 | 65 | Three round satellites face three straight piers. Each satellite has eight gates. A second road makes a smaller circuit around the hotel. A Y-shaped pier rises beyond the far end of the loop. | [Newark · EWR](https://www.google.com/maps/@40.6915,-74.1825,16z/data=!3m1!1e3) |
| [Midfield](../previews/Terminals/airportLake-gates.jpg) | 3 | 95 | The road turns around a faceted parking court. Long, glazed vaults cover parallel concourses of 803 and 1,118 m inspired by [O’Hare’s B and C concourses](https://www.flychicago.com/SiteCollectionDocuments/O%27Hare/Map/T1.pdf#page=1). | [Chicago · ORD](https://www.google.com/maps/@41.978,-87.905,15z/data=!3m1!1e3) |
| [Boulevard](../previews/Terminals/airportWest-gates.jpg) | 7 | 85 | Two levels of road surround the arched pavilion and parking. The ends of the six domestic piers vary in shape. A chequered roof spans the international hall. | [Los Angeles · LAX](https://www.google.com/maps/@33.944,-118.4085,16z/data=!3m1!1e3) |
| [Delta](../previews/Terminals/airportDelta-gates.jpg) | 1 | 72 | A 200 m [Sky Bridge](https://www.hongkongairport.com/en/media-centre/press-release/2022/pr_1616) serves a nine-gate satellite beside the Y. The separate 972 m [midfield concourse](https://www.hongkongairport.com/en/media-centre/press-release/2016/pr_1209) has 13 gates per side. | [Hong Kong · HKG](https://www.google.com/maps/@22.315,113.926,15z/data=!3m1!1e3) |
| [Orchard](../previews/Terminals/airportOrchard-gates.jpg) | 2 | 62 | A pair of angled concourses wrap around the 216 m garden court. The two check-in halls face a domed pavilion and pools inside an elongated loop. Palms and water recall [Doha’s indoor garden](https://www.qatarairways.com/en-lb/journeys/inspire/relax-area-at-hamad-international-airport.html). | [Doha · DOH](https://www.google.com/maps/@25.267,51.5955,15z/data=!3m1!1e3) |
| [Starfish](../previews/Terminals/airportStar-gates.jpg) | 1 | 79 | A copper roof rises 57 m at the centre. [Five aircraft piers](https://www.arup.com/globalassets/downloads/arup-journal/the-arup-journal-2020-issue-1.pdf#page=14) radiate from it. A 264 m stem extends beyond the apron to reach the drop-off lanes. | [Beijing Daxing · PKX](https://www.google.com/maps/@39.513,116.414,16z/data=!3m1!1e3) |
| [Terraces](../previews/Terminals/airportTerrace-gates.jpg) | 2 | 34 | The two concourses step out 44 m around a pair of road loops. Look for the [interterminal shuttle](https://www.taoyuan-airport.com/terminal_transit?lang=en), the first hall’s 15 vaults and the second hall’s 27 rooflights inspired by [Portland’s timber canopy](https://www.zgf.com/work/5683-port-of-portland-pdx-airport-main-terminal-expansion). | [Taipei · TPE](https://www.google.com/maps/@25.079,121.235,15z/data=!3m1!1e3) · [Portland · PDX](https://www.google.com/maps/@45.589,-122.596,16z/data=!3m1!1e3) |

## Starfish at the kerb

[![The five boarding arms and short check-in frontage](../previews/Terminals/airportStar-plan.jpg)](Terminals.html#branches)

The [Daxing satellite view](https://www.google.com/maps/@39.513,116.414,16z/data=!3m1!1e3) shows how the roof widens between piers at the entrance and then narrows again on the way to ground transport. The [architect’s project page](https://www.zaha-hadid.com/architecture/beijing-new-airport-terminal-building/) explains how the roof guides passengers towards the centre.

In [Estuary’s interpretation](../Native/EstuaryKit/AirportStar.swift), passengers walk from the two curved shoulders through a glazed spine to the kerb. The stem begins under the main roof and reaches 264 m towards the station. Covered walks connect it to the railway and hotel. A continuous fence follows the two planted courts back to the terminal walls.

[![Fenced gardens on both sides of the extended entrance](../previews/Terminals/airportStar-entrance.jpg)](../previews/Terminals/airportStar-entrance.jpg)

The [model checks](../Native/Tests/AirportBranchTests.swift) measure the entire road surface, including the turning heads. On both sites the asphalt starts over 40 m beyond the apron edge. The pedestrian kerbs have over 36 m of separation. These are visual setbacks chosen for this fictional layout. The real airport has its own geometry and operating requirements.

## What to compare on Google Maps

Open the satellite links under each image in the [gallery](Terminals.html#cores). Start with the road on the public side and follow the passenger route towards the first gate. Compare the ends of the piers, where the lanes fork, and the space between the road and the first aircraft. The models share a common approach direction and a small set of plots. Local geography, terminal history and construction phases in the satellite imagery vary.

[Haneda](https://www.google.com/maps/@35.5497,139.7842,15z/data=!3m1!1e3) informed the central access corridor in Terraces. The other seven layouts draw on the long central hall and narrow wings at [Kansai](https://www.google.com/maps/@34.435,135.24,15z/data=!3m1!1e3), the separate boarding buildings at [Paris Terminal 1](https://www.google.com/maps/@49.0133025,2.5419922,16z/data=!3m1!1e3) and the mixed pier ends in [Sydney](https://www.google.com/maps/@-33.938,151.17,15z/data=!3m1!1e3) and [Melbourne](https://www.google.com/maps/@-37.669,144.838,15z/data=!3m1!1e3). The [airport study](Airports.md#reading-the-maps) covers the remaining field and coastline references.

## An airport offshore

[Osaka Kansai · KIX](https://www.google.com/maps/@34.435,135.24,13z/data=!3m1!1e3) places the airport on islands with a [bridge to the mainland](https://www.kansai-airports.co.jp/en/business/airports-kix/). At [Tokyo Haneda · HND](https://www.google.com/maps/@35.542,139.797,14z/data=!3m1!1e3), [runway D combines reclaimed ground with a platform on piles](https://www.pa.ktr.mlit.go.jp/haneda/haneda/01-gaiyou/d-run/newsletter/pdf/english-report07.pdf#page=1) to leave room for river flow. Estuary’s [coastal survey](../Native/EstuaryKit/AirportReclamation.swift) looks for shallow water, a clear channel and a dry landing for the access bridge. The scenery omits tidal flow, soil settlement and runway control.


Compare [four shoreline designs](Airports.md#four-ways-to-meet-the-water) with the same buildings inland. In the [gallery](Terminals.html#offshore), choose **Airfield** for the shape of each island, **Inlets** for the runway ends, or **Coast** for the approach from the mainland. The seawalls respond to the runway layout independently of the terminal architecture.
