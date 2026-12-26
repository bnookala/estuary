# Estuary

Open **[Estuary.html](Estuary.html)** in a WebGL 2 browser. The file contains the whole viewer, meshes and texture. It runs offline with no install or map service. Use **Flyover** for a 102-second loop that starts at 3,180 m, descends between the bridge pylons and climbs back above the city.

![Passenger liner at the lower harbour, seed 1847](previews/Liner.jpg)

Choose **Fleet** or press **8** to visit the waterfront. Open **[Atlas.html](Atlas.html)** separately for the illustrated landscape and city studies. Both files work offline. The source links in the atlas open online.

Estuary is an independent scenery generator for experimenting with what a passenger sees on approach. The fictional city is already occupied when the viewer opens. Choose the number beside **Estuary** to generate another city. Enter the same number again to revisit it.

## Explore

| Control | Action |
| --- | --- |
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

Two large ships stay alongside their terminals. A double-ended ferry spends 43 seconds crossing and 10 seconds at each landing. Ten smaller craft follow separate circuits between bridges. Marinas mix launches, skiffs, runabouts and furled sailing boats. The downstream lift bridges are shown closed to ships. Their decks stay down throughout the flight. This is scenery with scheduled motion. It models neither vessel navigation nor bridge operations.

## Flight atlas

The separate [interactive atlas](Atlas.html) pairs 12 landscape studies with 12 district families. Choose a city to see what carries over into a fictional settlement. Switch between **Origins**, **Expansion** and **Today** for the district diagrams. Landscape entries link to compatible districts and NASA imagery. **Flight paths** groups the landscapes into four sample journeys.

- The [landscape study](research/Landscapes.md) covers terrain, drainage, protected ground, seasons and evidence of earlier land uses. Its [profile data](research/landscapes.json) includes placement constraints and what should stay visible across viewing distances.
- The [district study](research/Layouts.md) draws from 24 cities. Its [district data](research/layouts.json) records growth steps, building decisions, ranges to try and six possible regions. Four families can start with the existing massing. Eight call for new architecture.
- [src/siting.mjs](src/siting.mjs) exposes a compatibility lookup and an experimental site check. A candidate still needs the family-specific geometry and access checks. The current 3D viewer continues to generate a single river region. The atlas diagrams are independent illustrations.

## What the city contains

The default seed, 1847, places 4,326 primary buildings on 668 blocks and their surrounding country lanes. Its 948 junctions and 1,624 street segments span about 233 km, including six river crossings. An elevated railway runs 4.35 km on a reserved strip. The 127,712 static instances include shops, houses, sheds, trees, bridges, cranes, civic buildings, lamps, station structures and street furniture. Only a subset is active for any one camera.

The map represents one valley. Its history is implicit in the placement rules. A west-bank market retained narrow lots beside the old wharves. Inland offices consolidated parcels around that original centre. The opposite bank kept its brick mills and gained a rail corridor and a downstream freight terminal. Detached homes, gardens and groves thin out into fields and hamlets. The [design notes](DESIGN.md) connect the reference builds to these choices.

## Work on the project

Use Node 20 or newer. The scripts use only built-in modules. The Blender stage has already run. Rebuild it when changing the kit.

```sh
npm run art
npm run build
npm run export
npm test
```

- [art/Estuary.blend](art/Estuary.blend) contains 39 separate, editable objects and a packed noise texture. [art/foundry.py](art/foundry.py) constructs their geometry with Blender, assigns surface groups and exports triangles and a tileable texture. [art/fleet.py](art/fleet.py) builds nine of these objects from reusable hull, cabin, railing, mast and crew components. Its meshes use metres at the waterline. Display scales keep them alongside the other parts on the Blender workbench. The generator is the source of truth. Running the art command overwrites the blend and exports. Preserve hand edits in another file before regenerating. Tested in Blender 5.3.1. Set `BLENDER` to the application executable if it lives outside the default location.
- [src/plan.mjs](src/plan.mjs) owns the river, survey lines, destinations and street graph. [src/world.mjs](src/world.mjs) assembles the parts and records exportable building volumes.
- [src/render.mjs](src/render.mjs) and [src/shaders.mjs](src/shaders.mjs) handle instancing, distance selection, terrain, shadows, façades, reflections and day/night lighting. [src/motion.mjs](src/motion.mjs) and [src/flight.mjs](src/flight.mjs) sample vehicles, walkers and the camera by elapsed time.
- [src/marine.mjs](src/marine.mjs) shares berth placement between the docks and the ships. The camera and motion renderer sample the same clock. [tests/fleet.test.mjs](tests/fleet.test.mjs) checks mesh bounds, terminal timing and sampled clearances across 50 worlds.
- [src/atlas/plates.mjs](src/atlas/plates.mjs) draws the research diagrams. [tests/atlas.test.mjs](tests/atlas.test.mjs) verifies city coverage, site screening, references between catalogues and illustrated growth stages. The build command regenerates both offline pages.
- [tests/world.test.mjs](tests/world.test.mjs) checks topology and pavement clearance across 49 seeds, kit geometry, detail counts, playback, repeatable exports and the flight path. The tests do not compare GPU pixels.

## Window Seat exchange

The sibling Window Seat checkout is independent. The default export is [exchange/1847/ESTY.wsb](exchange/1847/ESTY.wsb). It uses the native WSB1 building format and the fictional key ESTY. It has 5,139 rectangular volumes, including separate levels of stepped towers. The viewer uses metres east, up and south. The exporter reverses south to match the native east and north convention. All positions are relative to a fictional local origin. No live airport or geographic registration is implied.

[exchange/1847/routes.json](exchange/1847/routes.json) holds the matching graph, widths, block rings, rail alignment and riverbanks. This companion schema is specific to Estuary. It needs a separate reader in Window Seat. The building pack alone carries no roads, sloping roof meshes, textures or moving objects.

```sh
node tools/export.mjs 2026
node tools/check-swift.mjs /path/to/window-seat 2026
```

The second command reads the existing FootprintPack decoder from the supplied checkout and compiles it with temporary stand-ins for its rendering types. It verifies that the decoder accepts the pack and rejects a truncated copy. It writes nothing to Window Seat. This checks format compatibility only. An in-flight integration would also need a geographic placement, terrain and airport exclusions, a road overlay and a native performance budget.

## Current scope

The generator produces a finite river city with a common regional structure. It varies the shoreline, street spacing, block structure, uses, parcels and assets by seed. The built area occupies a flat floodplain with relief outside it. The most distant countryside is shaded terrain. The camera loads additional instances locally, while the CPU retains the regional plan and component list.

This is a visual simulation. Vehicles and pedestrians follow ambient routes. They can overlap and do not negotiate signals or queues. Train movements are illustrative. The camera guards the main building envelopes, though a free flight can still intersect props. Close views reveal simplified trees, vehicles, repeated architecture and procedural window textures. Fine details can pop at distance boundaries. These are useful targets for further work on street realism and mobile performance.
