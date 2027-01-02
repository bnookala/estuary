# Highway trial · Round 6 revised

[Browse the gallery on this Mac](../../../.native/round6b/publish/gallery.html) · [Before and after](../../../.native/round6b/publish/compare.jpg) · [Original Round 6](Round06.md)

The [city streets](http://127.0.0.1:8794/?round=6fe0597e7e06a11b129e) and [original views](http://127.0.0.1:8794/?round=fcaf1fa4ba40f4b747b7) open directly in the local annotation tool. The gallery holds 95 matched pairs across 25 seeds, including 32 new close-ups. Five pairs stayed byte-identical, three quay views, one local metro view and one station view.

The two versions share a terrain and kit revision. A uses the original Round 6 trial at `67fa9b1`. B includes the new planners. Each of the original 63 comparisons reuses the previous candidate JPEG, at exactly the same position, lens, orientation and simulation time. The [additional cameras](Round06Details.json) were selected after the generators chose their sites. Each new pair was rendered twice, once per build. The gallery labels identical frames. Existing reviews keep their own votes and annotations.

## What to inspect

- **Unusual parcels.** [TrialPlaces](TrialPlaces.swift) solves for the largest inscribed circle inside the street setbacks of a triangular or sharply skewed block. The corner must have a real frontage, suitable ground, a compatible land use and enough flight clearance. Housing demand, jobs, transit and the available radius influence height. The new building may displace an earlier row of houses. Compare the room left at the acute end with the old arrangement. Entrances and eaves can project into the setback.
- **Public and service buildings.** Large uses compete for entire unassigned blocks. Occupied park and public grants take priority. City hall favours central sites. The garage uses the kit's stacked ramps, aisle and rooftop spaces. Postal and waste transfer facilities compete for industrial land. A primary catchment or a population threshold allows occasional larger attractions. The town count, size and street geometry are generated for each region. The trial limits each major landmark type to one per tile except towers and garages. It has no intermunicipal budget.
- **Streets and front gardens.** [Curb parking](TrialCurb.swift) uses spare pavement on sufficiently wide two-lane streets after checking intersection cuts, tapers and known driveways. The cars are stationary and add instance memory, about 8.5 MB in one dense tile. Low flowering plants and hedges follow the yard grade. The pedestrian network accepts shortcuts. [Cycle lanes](TrialPaths.swift) reserve 2.1 m per direction along qualifying corridors, changing the timetable's available road width. The routing graph uses street centrelines. It does not simulate riders or favour bike lanes over other legal streets.
- **Public transport.** A [light-rail feeder](TrialRailLight.swift) grows from the catchment of a metro stop, searches for underserved neighbourhoods, checks bridge clearance and reserves a depot. Its three-car trains move. Depot operations are static. [High-speed halls](TrialRailExpress.swift) serve existing regional express routes and schedules. The trial adds architecture, without a new high-speed track standard or speed profile.
- **Airports.** [Gate frontage](TrialAirForm.swift) responds to usable width, stand pitch, terminal depth, gate count, cross taxiways and the secure transfer aisles. A shallow frontage can take an open arc. Straight flanks add capacity. Where the entrance or cross aisle rules preclude that arrangement, separate lounges use raised bridges. Reclaimed airports keep their existing treatment. This is a visual study with no live gate or passenger routing for the new geometry.
- **Waterfront.** [Coast surveys](TrialWater.swift) test demand, shoreline length, water depth, curb access and navigable room. Compare the clock-tower passenger hall, cargo sheds and derelict pilings. Passenger boats and cargo handling are scenery.
- **Parks and recreation.** [Trailheads](TrialPark.swift) require access from the regional network and enough connected undeveloped ground. Preserve size and scenic score distinguish state and national park examples. Trails and campsites follow terrain. The driveway joins the street graph. Hiking loops are visual paths. [Zoos and fairgrounds](TrialAttractions.swift) vary habitat counts, cross aisles, wheel placement, stalls and dimensions with the parcel. Their paths still favour a central spine. [Racecourses](TrialRace.swift) need a continuous graded meadow with street access, spectator stands, a paddock and stables. Animals, rides and races are static studies.

## Verification and replay

All 190 full-size images and 190 thumbnails matched the local gallery through the Wi-Fi review server at publication. Across 95 highway traffic surveys, the revised build recorded 1,342 turns, 264 transfers and zero unmatched connections. This covers the rendered regions and does not establish network continuity for every possible world.

The airport survey sampled 780 regions. The 279 eligible mainland airports produced one to three runways, 13,650 gates and 561 public terminal groups. Of those groups 316 used rotundas, 143 ovals, 82 horseshoes, 19 arcs and one retained piers. Round lounges remain common. Reducing demand on the same site reduced capacity at all 279 airports.

The placement check covers 2,000 transformed parcels, three rejection cases, 1,792 assemblies, shared mesh offsets and five walking and cycling cross sections. The pedestrian shortcut is absent from driving and cycling paths. The review tests verify that the layout code is separate from the camera manifests. These are sampled checks and cannot rule out every collision or repeated layout.

Run in the isolated highway worktree. The replay recreates both builds and registers a separate set of ballots. The original Round 6 remains reproducible with argument `06`.

```sh
trial=research/Highways/Trial
python3 -B "$trial/test_review.py"
bash "$trial/check_places.sh"
bash "$trial/check_new_rail.sh" 65,0,0 86,0,1 196,0,1 351,0,1
bash "$trial/check_airports.sh" 1 780
bash "$trial/check_transfers.sh" 216,1,0 65,0,0 129,0,1 86,0,1 3,-1,1 351,0,1 196,0,1 {907..912}
bash "$trial/replay.sh" 06b
```
