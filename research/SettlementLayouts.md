# How a settlement takes shape

A passenger should be able to guess where the town began, where people work and which roads lead to the next valley. These are visual cues. Estuary generates the complete layout before the first frame. It has no population clock, demand model or traffic solver.

## Reading the map from the air

| Reference | What stood out | Design choice in Estuary |
| --- | --- | --- |
| [York, Nebraska, on Google Maps](https://www.google.com/maps/place/York,+NE/) | Close blocks cluster around the centre. The survey lines continue through fields well beyond the last dense street. Business sites stretch toward US 81 and I-80. | Wheatland keeps its short grid, a diagonal main road and a small group of sheds. Roads lead past rows of detached houses to farmyards with silos and shelter trees. |
| [Lincoln, Nebraska, on Google Maps](https://www.google.com/maps/place/Lincoln,+NE/) and [its central district](https://www.google.com/maps/@40.8136634,-96.7025764,5197m/data=!3m1!1e3) | The rail yard, university and downtown give neighbouring areas very different footprints. Curvilinear subdivisions sit within a larger framework of through roads. | Dense sites have several centres of activity. Local streets can end at a T, follow a bend or join an adjoining neighbourhood. Collectors survive across multiple blocks. |
| [Cities Skylines II zoning](https://cs2.paradoxwikis.com/Zoning) and [Paradox on zones](https://www.paradoxinteractive.com/games/cities-skylines-ii/features/zones-signature-buildings) | Row homes, apartments above shops, offices and production yards make different demands on a street. Industrial activity benefits from separation from housing. | Mix low-rise housing, commercial ground floors, office blocks and civic plots near centres. Put trees, parkland or fields between a freight yard and its neighbours. |
| [Cities Skylines II roads](https://cs2.paradoxwikis.com/Roads) and [Paradox on road tools](https://www.paradoxinteractive.com/games/cities-skylines-ii/features/road-tools) | The cross section tells you how a street works. Medians, planted edges, public transport and limited access each change its role. | Give each tier a distinct width and edge treatment. Put stops on collectors. Protect the rail alignment and avoid driveways on regional links. |

These are qualitative references. The numerical bands, road dimensions, distances and fictional names below are Estuary design decisions. No map imagery or street traces are shipped. Some wiki guidance dates to the game's early releases.

## Size and density are separate

The population describes the larger catchment. A 55.3 km square region compresses distances and represents only a selection of its buildings. A building can also have several parts, such as a podium and two towers. Counting those parts would give a misleading population estimate.

| Catchment | People | Typical cues |
| --- | ---: | --- |
| Village | Under 2,500 | A short high street, detached roofs, a landing or rural access roads |
| Town | 2,500–14,999 | A few blocks of shops, houses with yards and farm lanes or hillside streets |
| Small city | 15,000–49,999 | Several busy streets, civic plots and apartments |
| City | 50,000–199,999 | Office clusters, collectors and distinct neighbourhoods |
| Metropolis | 200,000 and up | Transit or employment peaks and a taller skyline where the geography allows it |

Dispersed, suburban, compact and dense settings change local concentration and height separately from the population. The centre and the edge use different measures. Proximity to a job or station cluster sets the intensity of a lot. A broader, irregular falloff decides whether a plot is occupied. Close to a road, scattered homes can extend well past a contiguous neighbourhood.

## Street connections

| Tier | Forms | Site access |
| --- | --- | --- |
| Local | 4.4 m farm road, 5 m lane, 6.4 m street | Homes, local entrances and farmyards |
| Collector | 10 m distributor, 14.6 m avenue | Mixed-use buildings, offices, schools, bus stops and industrial yard entrances |
| Arterial | 7.6 m country highway, 19.8 m divided avenue | Spaced connections and service streets |
| Highway | 24 m expressway | Regional movement with arterial approaches |

A surveyed town can lose through streets between blocks, turn a corner into a crescent or retain a narrow footpath through a long block. In Col du Lys, Alder Fell and Far Lanterns, neighbourhoods grow from separate points along a winding commercial street. Curves share exact junctions. Doorways face the local tangent. Lot placement checks adjacent bends and previously accepted plots. The two islands use a ferry connection.

The coast, snow belt and highlands retain different forms of vegetation. Trees thin with altitude, slope and access to open ground. Streams descend along seeded corridors to a widening pool or open water. Each one has a shallow channel, a gravel edge, grass, low plants and scattered broadleaf trees. These channels are authored around the settlements and varied by the seed. They do not model drainage or flooding.

These rules govern the twelve generated districts in the native engine. The original central port has its own authored asset and road layout.
