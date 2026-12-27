# A city that survives a turn

A passenger should be able to pick out a tower beside a river, turn away, and find both in the same place when they return. Three things have to agree for that to work. The regional plan decides what exists, the street and parcel records establish where it belongs, and the renderer decides how much of it to draw.

## First experiment — preserve the skyline above the roof texture

The first cruise pass removed entire 1,024 m batches of buildings at 11 km horizontal range. [UrbanFabric.swift](../../Native/EstuaryKit/UrbanFabric.swift) now separates towers and buildings over 44 m. [Renderer.swift](../../Native/EstuaryKit/Renderer.swift) keeps these skyline batches to 14.6 km, beyond the 13.8 km haze limit in [World.metal](../../Native/Assets/World.metal). The next step is to preserve the pattern of ordinary roofs and streets as their geometry leaves the view at 11 km.

**A scale check.** Aim a 1080-pixel-high camera with a 54° vertical field of view from 3.2 km above flat terrain at a point 11 km away horizontally. At that point, the shader mixes in about 43% sky. Enough contrast remains for the loss of a whole group of buildings to be visible.

| Feature | Projected extent | Proposed distant representation |
| --- | ---: | --- |
| 220 m tower | 19.65 px | Keep the silhouette, including its setbacks and crown |
| 10 m house | 0.89 px tall | Bake the occupied roof area and colour into a block texture |
| 7.4 m road across the view | 0.68 px wide at most | Filter the road's coverage into the terrain texture |

These are projections, independent of measured frame rate or visible popping. With horizontal range `x`, altitude `a`, focal length `f = 540 / tan(27°)` and the optical axis aimed at the base, vertical height `h` projects to `f x h / (x² + a² − a h)`. The maximum transverse width is `f w / sqrt(x² + a²)`. A low but broad warehouse can still resolve clearly. Test its projected footprint too.

[Chang et al., *Legible Simplification of Textured Urban Models*, §§7, 10–12](https://www.cs.tufts.edu/~remco/publications/2008/CGA2008-UrbanLegibility.pdf) reject merged buildings if too much newly filled empty space would be visible. They preserve distinct landmarks. Their informal review involved 14 experts and left free aerial dives for future work. For Estuary, group buildings within one street face, protect courtyards, parks, water and runways as cutouts, and draw important rooflines separately. Refine a group whenever its projected excess area exceeds the error budget. Blend the colour and shadow representations together.

[Bruneton & Neyret, *Real-time rendering and editing of vector-based terrains*, §§4.2, 5.1–5.3, 7](https://www-evasion.imag.fr/Publications/2008/BN08/article.pdf) derive clipped roads, elevation profiles and attached objects from their original curves. Their approach to large areas uses coarser precomputed textures. They leave mass building rendering open. Apply this to the **same road** at three scales. Retain one continuous centreline with distance along it, grade, width and layer. Bake its width into distant ground coverage, draw a draped ribbon nearer the plane and add markings and kerbs last. Preserve elevated bridge spans as geometry and mask underground sections. Sample stripe phase and tree spacing along the parent route to avoid restarts at tile edges.

## Second experiment — test ownership separately from replay

[Danihelka, Kencl & Zara, *Stateless Generation of Distributed Virtual Worlds*, §§4–6, 13–14](https://dcgi.fel.cvut.cz/home/zara/papers/DanihelkaEtAll-CG14.pdf#page=5) derive street crossings from an edge seed that either adjacent fragment can reproduce. They also report that matching street means did not reproduce the full distributions. Estuary already shares crossing points in [CruiseColumn](../../Native/EstuaryKit/Cruise.swift). Extend the shared record with approach tangent, width, elevation, grade, route class, bridge state and distance along the parent route.

The first pass through `UrbanFabric.emit` used one random sequence per block. A tile skipping a tree or building outside its bounds skipped later random draws for that feature too. Its next candidate could then differ from its neighbour’s. The update now seeds frontage rows, individual lots and grove trees independently. Identical replay of each tile alone would miss a remaining partition error.

* Extend the key with a stable planning-region identity. Give roofs, trees and façades separate random streams. The house owner now emits its garden tree even where the canopy crosses the tile boundary. Test this explicitly, since asking both the house and the tree to belong to the same tile can suppress a tree entirely.
* Resolve street width from a canonical edge and its two adjoining blocks. Include the neighbouring clearance and grade data needed by each feature in the overlap strip. Let exactly one owner emit a building. Clip long features at the boundary using their parent curve.
* Add a reference test to [CompassTests.swift](../../Native/Tests/CompassTests.swift). Emit a small continuous study area once, then repeat with forced splits through a tower, a grove and an arterial. Compare the union of IDs, outlines and clipped centreline lengths. Reverse generation order and shift the split by 37 m. Require zero duplicate or missing IDs and agreement within 1 cm in the same local frame.

## Third experiment — vary the distance between cities

[MetroScale.swift](../../Native/EstuaryKit/MetroScale.swift) currently owns one large centre per 163.84 km square and attaches later employment nodes to the nearest earlier one by planar distance. This can put a strong development corridor across an awkward bay. A flight at 250 m/s covers one region width in about 10 minutes 55 seconds. Repeating that spacing is a risk on longer routes.

[Galin et al., *Authoring Hierarchical Road Networks*, §§4–5, Fig. 19, Table 3](https://perso.liris.cnrs.fr/eric.guerin/download/pg2011.pdf) select connections using terrain-sensitive proximity and join shared route sections. Their Corsica comparison highlights missing coastal settlements and the value of fixed waypoints. The three 256² examples took 89–147 seconds on their setup. A complete regional path search would need a separate budget.

[Lu et al., *Yo’City*, §§3.3–3.6, 4.4](https://openaccess.thecvf.com/content/CVPR2026/papers/Lu_YoCity_Personalized_and_Boundless_3D_Realistic_City_Scene_Generation_via_CVPR_2026_paper.pdf) place expansions using attraction, separation and neighbourhood compatibility. Their evaluation measures agreement with prompts and perceived quality. It provides no guarantee of street continuity or geographic accuracy.

**Estuary trial.** Generate candidate anchors from a bounded area around every square. Rank competing anchors using dry land, harbour access, valley passes and spacing. Resolve ties by stable world ID so the same candidates win on both sides of a border. Allow empty regions, pairs of neighbouring cities, or an independent industrial satellite. Feed the existing nine profiles into the surviving sites. Score a short candidate list of links by land cost, water and excavation penalties, and reachable jobs. Use the actual feasible route to shape the development band. Keep the existing grade and clearance checks. Compare peak-to-peak distances, lengths of undeveloped gaps and the fraction of developed land reachable from a job centre across several headings. A repeated peak every 163.84 km on axis-aligned transects is a warning.

## Keep detail work off the flight deadline

[Losasso & Hoppe, *Geometry Clipmaps*, §§5–6.3](https://hhoppe.com/geomclipmap.pdf) update newly exposed strips from coarse to fine. When the budget runs out, the coarser surface remains available. Their transition bands address terrain and textures. Discrete buildings require their own consistency rule. [Steinberger et al., *On-the-fly Generation and Rendering of Infinite Cities on the GPU*, §4.1, Fig. 8](https://peterwonka.net/Publications/pdfs/2014.EG.Steinberger.ParallelRendering.pdf) retain building specifications after evicting detail and show generation spikes during fast camera rotations.

Split `CruiseTile` into a small persistent plan with terrain, roads, occupied blocks and landmark hulls, followed by optional detail pages keyed to the existing 1,024 m batches. In `EstuaryCruise.fill`, cover the visible horizon first, then prepare predicted pages and nearby detail. Keep a coarse version through a turn. Replace it only after the complete child set is resident. Allow a short delay before dropping recently visible pages. Account for both versions and outstanding Metal command buffers when measuring memory.

**Acceptance run.** Record identical paths at 3.2 and 10.5 km altitude over all nine profiles, including a four-way corner, a 180° reversal and a return after eviction. Compare against a full-detail reference with identical weather and time. Track skyline displacement in pixels, false roof coverage over protected gaps, frames without complete coarse scenery after warm-up, p95 and p99 frame time, and peak resident bytes. Start with a two-pixel p95 silhouette tolerance and zero missing coarse frames. These are proposed thresholds for the trial. Measure frame times separately from generation and JPEG recording.
