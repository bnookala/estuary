# Estuary

Estuary is a standalone Swift and Metal scenery engine for fictional flights. Its [Swift package](Package.swift) exposes **EstuaryKit** for a host such as Window Seat. A Mac viewer runs the engine locally. The package and app work offline. Neither requires a web view, Node, Blender or a map service.

![Estuary from the south bank in Metal](previews/Skyline.jpg)

## Fly on the Mac

With Xcode selected, run these commands from this checkout.

```sh
bash tools/build-mac.sh
open .native/Estuary.app
```

The app starts a continuous **6 minute 4 second** circuit. It descends over each centre and climbs across the terrain between them. Open **Destinations** in the menu bar to inspect any town. For a different landscape and street plan, run `ESTUARY_SEED=2026 .native/Estuary.app/Contents/MacOS/Estuary` or build with `bash tools/build-mac.sh 2026`.

| Mac control | Action |
| --- | --- |
| 1 | Start the world flight from the selected town |
| 2 | Fly the 102-second port approach |
| 3 | Watch the tug reach the bridge in twelve seconds |
| 4 | Fly the 42-second north fork approach over the forest at Col du Lys |
| 5 | Start or resume the streamed eastbound cruise at 250 m/s |
| Left / right arrows | Previous or next town |
| Space | Pause or resume time |
| Minus / plus | Change speed from half to four times normal |
| Drag or scroll | Look around or move along the view direction |
| W A S D, Q / E | Fly freely, descend or climb. Hold Shift for triple speed |

## Fixed route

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
| Cape Meridian | Rocky coast | Towers share podiums on a narrow shelf |

| Azhar | Northglass | Cape Meridian |
| --- | --- | --- |
| ![Courtyards](previews/Azhar.jpg) | ![Snow country](previews/Northglass.jpg) | ![Coastal towers](previews/Cape.jpg) |

## Growing over generations

Each town starts with a few local destinations. The older market, railway settlement or ferry landing draws narrow plots and short frontages. Later subdivisions follow different bearings and larger plots occasionally replace a pair of older lots. Detached homes, gardens, workshops, mature trees and fragments of older streets survive between the busier centres. The engine computes this history when it builds the scenery. It does not run a population or traffic simulation.

Reedbank informed the lot fitting and street hierarchy. The resulting towns keep their local forms, including Northglass’s rail line, Azhar’s courtyards, Cape Meridian’s podiums and the lanes that follow the bends at Col du Lys. The original port has six centres on the two banks. Its bridges, waterfront, landmark tower and rail corridor remain recognisable. The port’s authoring rules live in `src/plan.mjs` and the compiled asset is bundled with the native engine.

## Reading the landscape

| [Wheatland](previews/Wheatland.jpg) | [Alder Fell](previews/Alder.jpg) | [Col du Lys](previews/Col.jpg) |
| --- | --- | --- |
| ![Small town surrounded by fields](previews/Wheatland.jpg) | ![Clustered upland streets](previews/Alder.jpg) | ![Hillside roads](previews/Col.jpg) |

The **Destinations** menu shows the fictional catchment population, size class and density for each town. Fields and farm lanes reach into Wheatland. In Northglass, stations concentrate jobs and housing at three separate centres. In the uplands, shops line a main road and lanes branch off at different points on either side. Read the [layout notes and map references](research/SettlementLayouts.md) for the population bands, road hierarchy and land uses.

| Port outskirts | Reedbank |
| --- | --- |
| [![Shelterbelts and farmland beyond the old street survey](previews/Floodplain.jpg)](previews/Floodplain.jpg) | [![Market districts separated by a planted road](previews/Reedbank.jpg)](previews/Reedbank.jpg) |

![Forested creek and hillside town](previews/Creek.jpg)

At seed 1847 the native generator produces 11,605 building volumes, 4,286 town and fringe street segments, 12 streams and 581,062 forest conifers beyond the original port asset. One building may contain several volumes. The GPU draws terrain patches and progressively adds roofs, façades, entrances, tree crowns and roadside details as the camera approaches.

## Continuous cruise

![A new wetland town on the streamed route](previews/Cruise.jpg)

Press **5** to follow an eastbound corridor. The flight starts at 250 m/s, with speed and pause controls. Press **1** or select a destination to leave the corridor. Mouse and keyboard free flight belong to the fixed route. Cruise uses the same native town and landscape generators, with a new seed per region for the towns and a shared coordinate system for the terrain. Each region chooses one or two of the eleven mainland layouts. The authored port and ferry islands stay on the fixed route.

[Cruise.swift](Native/EstuaryKit/Cruise.swift) keeps a 32.768 km wide corridor in a moving window of three squares. A serial worker prepares upcoming terrain, streets, buildings, vegetation and Metal buffers away from the render loop. When the aircraft changes squares, the oldest square falls out of the cache. Metal retains submitted resources until their last command buffer finishes. The generator uses double-precision distances and the renderer keeps positions local to each square. Returning to a region reconstructs it from its coordinate and seed.

The current camera fades scenery into haze at 13.8 km. A new forward square is requested 32.768 km from its nearest edge. At 250 m/s that leaves about 76 seconds before it can appear. Both neighbours stay available for reversals. Cruise supports movement along one axis. A turning route would need a two-dimensional set of visible and predicted regions. A higher, clearer view would also need cheaper distant terrain and skyline levels.

A release-build test on an M3 Max advanced 1,048.576 km in 32 steps. For seed 1847 the 33 sampled centre squares averaged about 166 ms each to generate and the three resident scenery buffers peaked at 69.4 MiB. The fixed viewer scene retains a separate 111.8 MiB Metal buffer. These counts exclude temporary CPU storage, render targets, command buffers in flight and driver overhead. They measure generation and cache size, independent of the display frame rate. See [CruiseTests.swift](Native/Tests/CruiseTests.swift) for boundary comparisons, release checks and replay.

## Terrain and transport

[RoutePlanner.swift](Native/EstuaryKit/RoutePlanner.swift) samples the same terrain triangles used for rendering. For each regional link it compares the direct line with routes that follow contours, approach from a different town junction where available, or take a longer climb. It rounds bends before measuring horizontal distance, slope and cost. It also reserves existing streets and the winning routes as it goes. This is a bounded search and can miss a cheaper alignment outside its search corridor.

| Constraint | Planning rule |
| --- | --- |
| Ordinary ground | 1 cost unit per metre |
| Water crossing or tunnel | 10 units per metre |
| Roads | Maximum 7% grade |
| Rail | Maximum 3% grade |

The planner adds costs for tall supports and substantial earthworks. It treats cuts deeper than 4 m as tunnels. Each candidate must meet its junctions at their original height and clear crossings within the grade limit. The existing port and Northglass railways are level. Both the native generator and the port authoring tools check the limits. The optional browser preview uses a smaller search on its separate terrain mesh.

In the original seed, the road to Reedbank enters from the west, and the Wheatland road turns inland at Lake Orra. The regional roads between towns now cover about 97 km, including about 314 m over open water. The six port bridges, local streets and narrow streams are outside this figure. The previous regional network covered about 81 km with 5.9 km over open water. [RouteTests.swift](Native/Tests/RouteTests.swift) checks the rendered grades, detours, unavoidable crossings and the default route’s open-water distance.

## Water crossings

![Metal view of the tug beneath the central crossing](previews/Channel.jpg)

Four upper crossings provide 22.14 m of vertical clearance over the water. Two downstream shipping spans provide 62.02 m. Both figures measure the gap to the **underside** of the deck. The approaches climb from inland junctions. The tug and motor yacht use the openings between the piers. A regional road crossing open water rises on a viaduct, and the two island districts exchange passengers by ferry.

## Use EstuaryKit in an Apple host

Add this checkout as a local Swift package and link the EstuaryKit product. The package includes the workshop and port asset and the Metal source. The public API accepts an existing Metal device, camera and frame clock. Create the scene and pipeline once, away from the render loop.

```swift
import EstuaryKit
import Metal

let scene = try EstuaryScene(device: device, seed: 1847)
let renderer = try EstuaryRenderer(scene: scene, format: .bgra8Unorm)

// For each frame, with a host-owned render pass and command buffer
let camera = scene.camera(seconds: elapsed)
try renderer.encode(command: commandBuffer, target: renderPass,
                    camera: camera, seconds: elapsed)
```

For continuous flight, create one stream per route. Pass the aircraft’s accumulated eastward distance in metres and its signed speed. The default camera looks out the side of the aircraft. A custom camera can supply a local offset. Keep its south coordinate close to the centre of the corridor. On a cold start or a large jump, keep the previous drawable until the visible regions are ready.

```swift
let stream = EstuaryCruise(scene: scene)
try stream.prefetch(east: startEast)

// In the host render loop
let ready = try renderer.encodeCruise(stream, command: commandBuffer, target: renderPass,
                                      east: eastMetres, seconds: elapsed, velocity: speed)
if ready {
    commandBuffer.present(drawable)
    commandBuffer.commit()
}
```

To compare a different settlement size at the same location, pass a profile when creating the scene. Profiles are art direction for the catchment, independent of time. The original port remains fixed. The twelve generated towns accept overrides by name.

```swift
let largerTown = SettlementProfile(population: 85_000, density: .compact)
let variant = try EstuaryScene(device: device, seed: 1847, profiles: ["Wheatland": largerTown])
let northFork = variant.creekCamera(seconds: 8)
```

Use a single-sample colour attachment matching the chosen format and a depth32Float attachment cleared to 1. The renderer draws its own sky and scenery. The host submits the buffer and may composite a cabin or wing in another pass. Supply a custom `WorldCamera(eye:azimuth:tilt:fov:)` for window-seat views. Eye coordinates are metres east, up and south. Azimuth starts at north and increases clockwise in radians. Positive tilt looks down in radians. Vertical field of view is in degrees.

This project is separate from Window Seat. The package exposes a renderer and a local coordinate system. Connecting it to a flight mode, placing the camera relative to the cabin and testing performance on target devices are host work. There is no tvOS app in the project.

```sh
swift test -c release
bash tools/check-apple.sh
.native/Estuary.app/Contents/MacOS/Estuary --check .native/frames
```

The tests need a Metal device. The last command writes 31 inspection frames, including the port, Reedbank and a cruise boundary. Use `--cruise .native/film` to capture 1,152 frames over 96 km at eight times the default cruise speed. Use `--approaches .native/film` for two 12-second clips of those locations at 24 fps. Use `--creek .native/film` to capture 1,008 frames along the north fork. Use `--flight .native/film` to capture 1,440 world frames and 432 crossing frames at 24 fps. The one-minute world preview accelerates the complete route.

- [Layout.swift](Native/EstuaryKit/Layout.swift) defines population bands, density, job centres, road cross sections and frontage rules.
- [Woodlands.swift](Native/EstuaryKit/Woodlands.swift) places trees with a shared clearance mask. [Creeks.swift](Native/EstuaryKit/Creeks.swift) defines the courses, widths, pools and grades of the streams.
- [PortGround.swift](Native/EstuaryKit/PortGround.swift) reads the port’s surveyed lots and roads so the native floodplain can grow around them.
- [Landscape.swift](Native/EstuaryKit/Landscape.swift) generates relief, moisture, aridity and snow fields, the indexed mesh and the terrain-aware camera path.
- [Settlements.swift](Native/EstuaryKit/Settlements.swift) grows connected street networks, tests lot fit, assembles the building kit, grades county roads and schedules local transport.
- [Scene.swift](Native/EstuaryKit/Scene.swift) combines the Swift world with the [port and mesh kit](Native/Assets/Port.esk). [Renderer.swift](Native/EstuaryKit/Renderer.swift) submits instanced geometry, shadow and colour passes using [World.metal](Native/Assets/World.metal).
- [App.swift](Native/Mac/App.swift) owns the desktop window and controls. EstuaryKit itself imports no desktop UI code.

## Optional web preview

Open **[Estuary.html](Estuary.html)** in a WebGL 2 browser. The independent JavaScript preview has additional lighting, reflections, pedestrians, fleet tracking and camera tools. The two engines share a route, geography and building kit. The new settlement profiles, curving neighbourhoods, road tiers, mountain forests and creeks are native features. The web preview includes the revised port. Continuous cruise and the regional layout changes require the native renderer. Use **World flight** for the regional circuit and **Flyover** for the river city. Choose the number beside Estuary to regenerate the browser world, including its port. The [illustrated atlas](Atlas.html) also works offline.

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

The default seed, 1847, places 3,976 primary buildings on 596 blocks and their surrounding country lanes. Its 890 junctions and 1,494 street segments span about 225 km, including six river crossings. An elevated railway runs 4.35 km on a reserved strip. The 129,853 static instances include shops, houses, sheds, trees, bridges, cranes, civic buildings, lamps, station structures and street furniture. Only a subset is active for any one camera.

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

The fixed route loads at startup and remains in memory. Cruise streams additional terrain along the east-west corridor. Geometry is culled by distance and tile. Clusters of repeating buildings, stylised vegetation and abrupt detail transitions are visible at low altitude. Traffic follows illustrative routes and can overlap. The large ships remain at their berths. Free flight follows terrain but can enter structures. The native renderer uses daylight, with additional lighting modes and finer street animation available in the web preview.
