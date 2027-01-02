# What to borrow from real highway networks

**Give a job centre good access while keeping through traffic out of its busiest blocks.** In a fictional city, measure access along the trip from an exit to an employment district and back to a usable entrance. A tower beside a viaduct can still be a long drive from it.

These are placement ideas for EstuaryKit. [MetroScale](../../Native/EstuaryKit/MetroScale.swift) already provides fictional Chicago, San Francisco Bay and Tokyo regions among its nine reference scales. The European examples can inform any seed with suitable land and travel patterns. They would require no new named city profiles.

## San Francisco and the Peninsula

| What exists | What to try in Estuary |
| --- | --- |
| US 101 serves the bayside corridor between San Francisco and San José. I‑380 links it to I‑280. For terminal parking, SFO directs drivers from either direction of I‑280 to I‑380 east, then US 101 south, then the airport exit. [SFO regional map](https://planning.flysfo.com/wp-content/uploads/2025/06/2021-0430-CAC-II-FINAL-REPORT.pdf#page=10) and [driving directions](https://www.flysfo.com/passengers/parking/international-hourly/from-280) | Start with a trunk along a chain of jobs and a service interchange for the airport. Add an inland parallel route only if it serves a second catchment or bypasses a real bottleneck. Test the full sequence of freeway transfer, second transfer, exit, landside distributor and terminal access. |
| At Alemany, US 101 and I‑280 meet above a web of local streets. The city documents how this divides adjacent neighbourhoods. The elevated connector toward Islais Creek has two lanes each way. [SFMTA's street study](https://www.sfmta.com/projects/alemany-interchange-bike-lanes-project) and [SFCTA corridor survey, segments 4–6](https://www.sfcta.org/sites/default/files/2023-11/_04-2Q970K_PSR-PDS_Final_20191018.pdf#page=8) | Locate the interchange just outside the densest blocks. Keep a busy transfer on a dedicated flyover. Trace surface paths, sidewalks and cross streets through the reservation before accepting pier positions and ramp terminals. |
| I‑280 ends at a signal at Fifth and continues as King Street. Elsewhere, Van Ness Avenue carries US 101 and bus rapid transit. [SFCTA existing conditions](https://www.sfcta.org/sites/default/files/2023-11/_04-2Q970K_PSR-PDS_Final_20191018.pdf#page=8) and [SFMTA Van Ness](https://www.sfmta.com/projects/van-ness-bus-rapid-transit) | Store the route number separately from the access rules of each section. Allow a spur to end at a boulevard on the edge of the core. Reserve the transition, deceleration and queue space before adding signals or frontage. |

## Other North American patterns

**Chicago · carry the grid across.** In Oak Park the Eisenhower Expressway shares a trench with rail. Streets cross overhead. Harlem and Austin have unusual median ramps. Farther east the highway rises over South Central Avenue. Near downtown, the three-level Jane Byrne interchange links I‑290, I‑90/94 and Ida B. Wells Drive. Its reconstruction included ten local bridges. [IDOT corridor study, §3.4](https://idot.illinois.gov/content/dam/soi/en/web/idot/documents/idot-projects/district-1/i-290-eisenhower/appendix_e1.pdf#page=32) and [IDOT interchange account](https://idot.illinois.gov/about-idot/stay-connected/idot-blog/chicago-s-jane-byrne-interchange-project.html)

Try a continuous open cut on dry land and keep the cross streets near their original grades. Let the motorway rise where the terrain changes. Only selected arterials get ramps. Treat median exits as a separate lane-routing case.

**Twin Cities · allow a partial connection.** As opened in 2016, the [Hwy 610 extension at I‑94](https://www.newsline.dot.state.mn.us/archive/16/Dec/28.html) provided westbound 610 to westbound 94 and eastbound 94 to eastbound 610. A suburban bypass can work with this directional pair. List every permitted movement explicitly and test the detour for omitted turns.

**Phoenix · distinguish the bridge from its traffic rules.** At [I‑17 and Happy Valley Road](https://azdot.gov/adot-blog/yes-it-was-2020-progress-still-made-along-phoenix-area-freeways), signals take crossroad traffic onto the opposite side of the bridge so it can turn directly onto the freeway. Choose a conventional diamond until both crossovers, signals and turn paths can be simulated. The freeway itself keeps its usual driving side.

## European patterns

**London · separate orbital and radial trips.** The [London Orbital meets the M4 at junction 15](https://nationalhighways.co.uk/media/tutjbry0/r16-london-orbital-and-m23_acc.pdf#page=86). At [junction 30](https://nationalhighways.co.uk/media/j0fn5wle/m25-j30_a13-corridor-enhancement-five-year-post-opening-evaluation.pdf#page=8), a three-level roundabout links the M25 and A13. Between Heathrow and central London, the [M4 runs above the A4 in Brentford](https://nationalhighways.co.uk/roads-and-travel/road-projects/south-east/a4-great-west-road-under-the-m4-in-brentford-west-london/). Try an outer arc between intercity approaches. Extend a radial over an existing avenue only where the lower road, junctions and footways can coexist with the supports.

**Rotterdam · follow freight inland.** The [A15](https://www.rijkswaterstaat.nl/wegen/wegenoverzicht/a15) connects the Maasvlakte and Rotterdam's industrial belt with inland markets. [Waalhaven](https://www.portofrotterdam.com/en/setting/location-options/waalhaven) combines motorway access, shipping and freight rail. Reserve a truck route from an industrial collector behind the quays to the outbound trunk. Confirm a real yard or wharf and a reachable gate before committing the spur. Coastline alone earns no freight traffic.

**Amsterdam · split local and through lanes.** The [Zuidasdok project](https://www.rijkswaterstaat.nl/wegen/projectenoverzicht/a10-zuidzuidasdok-betere-bereikbaarheid-amsterdam-en-noordelijke-randstad) calls for four through lanes and two local lanes per direction on the A10 Zuid, plus a tunnel near Amsterdam Zuid station. This is the planned arrangement. Try parallel collector roads where several busy exits would force weaving. Size them from local demand and available space.

## East Asian patterns

**Tokyo · join a ring to an airport corridor.** The [Central Circular Route meets the Bayshore Route at Ōi](https://www.shutoko.co.jp/news/press-update/press/2015/01/19-shinagawa0307/), offering access to Haneda. The [Bayshore Route is partly recessed at the airport](https://www.shutoko.co.jp/activities/database/route/). At [Ōhashi](https://www.shutoko.jp/ss/tech-shutoko/jyusyou/jyu28.html), a covered double loop connects tunnel and viaduct across roughly 70 m of height difference. In a dense crescent of job centres, try an arc between radials and a low approach outside the airfield. Treat the double loop as a bespoke structure. A generic ramp should fail if it cannot gain enough height.

**Hong Kong · give a constrained waterfront a bypass.** The [Central–Wan Chai Bypass](https://www.hyd.gov.hk/en/information_corner/hyd_factsheets/doc/e_bypass.pdf#page=1) puts 3.7 km of a 4.5 km link in tunnel. The [Transport Department's routes](https://www.td.gov.hk/en/cwb/index.html) to the convention centre use Expo Drive eastbound and Lung Wo Road westbound. On a narrow developed shore, test a parallel bypass with staggered ramps to surface distributors. Verify access to the same waterfront destination from both approaches. A submerged crossing would need a dedicated tunnel model.

## Two checks for every layout

1. **Trace the lanes.** [RoadTraffic](../../Native/EstuaryKit/RoadTraffic.swift#L174) currently keeps left, matching the stop bars. Use that convention across connected regions. In a mirrored test, reverse the lateral offsets, turn paths, ramp sides, markings and signal conflicts together. A change of city profile should never reverse a carriageway.
2. **Check the exit after the entrance.** [FHWA's interchange review](https://highways.dot.gov/field-offices/missouri/interchange-design-promptlist) highlights weaving between consecutive cloverleaf loops. If entering and exiting traffic would have to swap lanes in too little space, try a separate collector road, a directional ramp or a different site. A correct overhead silhouette can still leave an impossible trip.
