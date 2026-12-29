# Flying a generated airport with Window Seat

Build Window Seat using its pinned EstuaryKit revision. The integrated audit also needs an Estuary checkout at that same revision. In the Mac app, choose **Flight settings → Cruise → Airport turnaround → Nose gear**. The replay begins on final approach and continues through touchdown, a turn at the gate, pushback, the departure queue and climb. Scheduled geographic flights keep their mapped airports.

## Dispatch limits

The 777-9 remains the design aircraft for all airport families. Both tips stay horizontal on the runway. The host starts a 20-second fold at `runwayVacated`, once the reference passes 42 m beyond the runway edge. At `extendTips`, the aircraft has 20 seconds of stationary hold remaining before `lineUp`. The scheduler checks the entire swept disc for the route, including the horizontal tips, and reserves the space even during a folded taxi.

Each layout has two 81.2 m widebody gates on the main passenger concourses. Dispatch tries these gates first, in seeded order, and checks arrival, pushback and departure before reserving one. A closure, prior assignment or unusable route can send the aircraft to one of two satellite gates. Explicit gate requests still have to pass every check. Use `Stand.mainTerminal` to distinguish the concourses from the dedicated satellite and `Stand.contact` to identify any gate with a bridge.

Use `EstuaryAirport.nearest(seed:east:north:for:)` to filter the search by aircraft. A stand passes `accepts(_:)` only when its class matches and the painted limits allow at least 4 m per side. The A380 needs 87.75 m and uses the two 90 m bays on a large site. The scheduler checks both routes with its own wheelbase, all 11 axle centres and a 46 m protected radius. A blocked route or a compact field can reject a request. The host keeps the chosen aircraft.

The port bridge targets the main-deck L1 sill. The A380 loader uses a modelled 3.30 m bulk sill. The native handrail needs extra space next to the closed fuselage, so the belt sits farther outboard than the browser’s open-hatch rig. Both follow the same service sequence.

## Prior 14-aircraft baseline

**168 of 168 layouts passed** the fleet audit with Estuary `02c0e36` and Window Seat `051b49d`. The additional seed sweep dispatched all 10,368 default turns across 1,920 banks. The release airport and Cruise tests passed 72 of 72 cases.

| Check | Measured result |
|---|---|
| Survey | 62,708 named routes, 8,466 contact gates, 336 heavy positions and 44 offshore layouts |
| Native clock | 8,539,598 poses on 3,360 turns, including 4,520 taxi crossings of other runway centrelines |
| Ground traffic | 4,895 overlapping ground intervals, 96.48 m minimum horizontal separation between references |
| Stand clearance | 15.96 m minimum between compatible parked outlines and 6.43 m minimum beside compatible straight through traffic |
| Steering and tug | 41.89° maximum steering demand against a 42° limit, 43.74° maximum browser tow angle |
| Signs | 567 of 567 sharp scheduled turns in the reference banks matched an approach-facing arrow, including 251 reverse approaches |
| Wing pairs | Zero overlap flags across 1,579,535 concurrent 10 Hz samples screened for the 196 ordered fleet pairings |
| Host rendering | 131,399 wheel-pair samples on pavement over 14 native mixed-traffic turns. The regional 787 queue camera retained the pavement and pushback replay matched after unload and resume. |

## What changed since the first audit

- The heavy satellite has 81.2 m bays on a 110 m pitch at compact fields. At large fields it has 90 m bays on a 120 m pitch. The narrowbody bays are 44.66 m wide. The widebody feeder is 36 m wide and connects to shared routes. Wingtip clearance uses the extended 777-9.
- [Aircraft profiles](../Native/EstuaryKit/AirportAircraft.swift) use the host catalogue, reference offsets, wheel pair positions and measured L1 targets. [Motion](../Native/EstuaryKit/AirportMotion.swift) follows the main axle through curved junctions. When a direct tow would face the wrong way, dispatch looks for a side exit or tries another gate.
- [Pavement](../Native/EstuaryKit/AirportSurfaceMap.swift) follows real clipped surfaces, shoulders and flared junctions. Each proposed track is sampled at intervals of at most two metres between recorded positions. The wheels must remain on paving, and reclaimed sites require land or a taxi bridge under each wheel. The aircraft uses the highest wheel contact with a 2 cm allowance and blends small changes in level. The renderer includes the overhang of long surfaces when checking the camera frustum.
- [Traffic](../Native/EstuaryKit/AirportTraffic.swift) reserves a complete turn on a shared half-second clock. The normal ground separation is 96 m between aircraft references. A runway reservation also protects low traffic within 122 m of its centreline and 56 m beyond each end. A crossing locks that runway. Queue and hold times are explicit on the shared clock. Each aircraft uses its own braking and acceleration profile.
- The gate sequence covers the marshaller, stop signal, chocks, bridge at the port sill, baggage service and bridge withdrawal. The tug attaches to the nose gear. After push the crew has 18 seconds to detach and clear the taxi path. The host uses its own aircraft, ground equipment and traffic models in place of the scenery actors.

## Using the operating plan

Create an `EstuaryCruise` with `hostAirportTraffic: true` for host rendering. Keep the returned [EstuaryAirport](../Native/EstuaryKit/EstuaryAirport.swift) for the life of a replay. The immutable bank survives tile eviction. Use `EstuaryAirport.nearest` from a loading worker, or use `cruise.airports` for resident fields. Locations are Double metres east and north. Heading is true degrees clockwise from north. The magnetic variation applies to runway labels. The visual map and the driver share lane names, signed turns, stands, stop bars and runway IDs.

```swift
if let field = EstuaryAirport.nearest(seed: 1847, east: 0, north: 0),
   let bank = field.scheduled(aircraft: ["a20n", "b779", "b748", "a21n"],
                              serviceDelays: [1: 60], holdDelays: [2: 30]) {
    for flight in bank.flights {
        if let time = flight.time("holdShort"), let pose = flight.sample(at: time) {
            print(flight.aircraft, flight.gate, pose.taxiway, pose.clearance)
        }
    }
}
```

Use the same absolute seconds for every participant. Returning to a timestamp restores each actor and its reservations. The player supplies pause, seek and resume. Keep bridge endpoints in east, height, north order. Ground height comes from `pavementHeight(at:)` including the bridge, independently of the terrain below it. The stand and lane IDs are local to this generated site.

Draw an arrow from `a` to `b` wherever `EstuaryAirport.Taxiway.oneWay` is true. Direction belongs to the individual segment. A named taxiway may have reversible ends. Use the flight’s `inbound` and `outbound` instructions in their given order, since each can use different connectors even for the same gate and runway end.

To change a bank, request a replacement with the desired aircraft in order. Omit a cancelled flight. Use zero-based flight indices in `gateRequests`, `serviceDelays`, `holdDelays` and `missedApproaches`. A missed approach adds an approach, climbing circuit and rejoin before the landing. Specify all current exclusions in `closedGates`, `closedRunways` and `closedTaxiways`. Closing either end closes the strip and excludes crossing links. Dispatch reruns the graph search over the remaining links. A request succeeds as a whole or returns nil. Keep the old bank on failure.

The implementation plans a finite traffic bank before playback. Each aircraft needs its own compatible gate in that bank. A fifth widebody or a third A380 requires a later bank. Replanning creates a new timeline. There is no live handoff to a human pilot or controller during a turn. Crosswind strips remain available as surveyed geometry while the active traffic uses the primary direction.

## Reproduce the evaluation

From this checkout on macOS with Xcode, Node and Python 3, run the following against the trusted sibling Window Seat checkout.

```sh
swift test -c release --filter 'Airport|Cruise'
tools/airport-audit/run.sh "$(cd ../window-seat && pwd)"
open .native/window-seat-audit/audit.html
```

The runner reads the actual indexed GLBs, loads Window Seat's catalogue and browser helpers, and compiles its native AirportReplay with the engine. A failed acceptance check returns a nonzero status. The older distance-only reader and a triangle slice from the original Midfield wing strike are retained as controls. A failure to reproduce either earlier defect in those controls is itself an audit failure.

The test populations answer different questions.

| Population | Evaluation |
|---|---|
| 168 generated layouts | All compact stagger and runway length combinations, plus 11 hub families with four runway patterns on land and offshore. Check every surveyed stand and runway-end path in both directions, hold boards, named taxiways, contact markings and mixed-class apron separation. |
| 5 mixed banks per layout | Test the 14 broadly supported variants on all 168 layouts. Each of the 3,360 turns checks the browser equipment solver and native clock. Measure the closest point over each overlapping ground interval. |
| A380 and 777-9 | Add two mixed banks on each of the 88 large layouts, for 704 more turns. Exercise the A380 at both gates and in both traffic directions. Require rejection on all 80 compact layouts in either direction. Check 344 complete 777-9 tip cycles over the combined set. |
| 30 reference banks | Show all 15 families in both traffic directions. Test fleet substitutions at 10 Hz for simultaneous wing clearance, excluding the A380 at compact airports. This additional test does not grant a widebody permission to occupy a narrowbody bay. |
| 960 additional seeded fields | Vary rotation, geometry and assignment choices. Require a full default bank in each direction. |
| Native integration | Exercise the Window Seat app with its renderer, crew, real materials and aircraft rigs. Check pause and reload, blocked resources, the go-around and a queue where the renderer previously culled the taxiway. |

These checks measure the game models. They provide a reproducible set of fixtures and runtime checks for each proposed bank. They cannot prove that every possible world seed, custom closure or traffic request is feasible. The geometry checks use neutral indexed aircraft hulls, surveyed obstacle footprints and wheel pairs. Flexing wings, service equipment and people are animated, with time interlocks at the stand. This is not a continuous three-dimensional collision simulation of every moving part.

The [original integration audit](WindowSeatAirportAudit.md) records the historical failures and the reason for each check.
