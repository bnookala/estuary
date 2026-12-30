# A longer horizon for standalone Cruise

> **Historical experiment, December 2026.** This report records the original two-pass design and its recommendations at Estuary `ee55897`. [Read the audit](README.md) for what shipped, what to rerun and how to interpret the measurements. References to “current” below describe the original baseline.

**Follow-up** · [EstuaryFlight implementation, measured GPU time and memory](Optimization.md). The original experiment below keeps full city geometry. The follow-up replaces it at altitude.

[Compare eight matched cabin views](Compare.html) · [35,000 ft before](captures/Clear35000-before.jpg) · [35,000 ft after](captures/Clear35000-after.jpg) · [Raw measurements](results/)

**Use two independent distances.** Keep detailed geometry local. Render a curved, seeded land and water surface underneath it. In clear air, start the last fade at 8 times smoothed height above ground and end at 14 times, capped at about 85 and 150 km. Let Window Seat own the atmosphere. The first production priority is reducing the resident *near* city data. The full five-square opening stream already takes 975 MiB of GPU buffers.

The original local research prototype ran outside the package. The follow-up adds an opt-in renderer to EstuaryKit. Window Seat and its dependency pin remain unchanged. Tests used Estuary `ee55897` and Window Seat `26e07e8`. Both the change from the pin `d9666a2` and the subsequent main update `56cd326` concern street and lot detail. The relevant rendering, streaming, geography and hydrology sources match the pin. Measurements belong to the tested worktree.

## What changes in the window

![The new clear-air view at 35,000 ft](captures/Clear35000-after.jpg)

At 35,000 ft the 13.8 km boundary sits roughly 38° below level. It wipes out most of the Opening view, even though the physical horizon is about 369 km away. A 150 km surface extends to roughly 4.7° below level. Earth's curvature accounts for about 1,766 m of drop there. The remaining gap to the sea horizon is small enough to blend into the atmospheric background.

The [projection sweep](results/Coverage.tsv) counts pixel centres inside the rounded outer pane whose rays intersect curved sea level and fall inside the fade endpoint. It excludes the wing, terrain relief, trim antialiasing and clouds. Mean clarity averages `exp(−0.000012 × slant) × (1 − smoothstep(start, end, horizontal))` over **all** sea-hitting rays, including zeroes. This is the host's clear-air weight, before any additional loss from the current image inversion. Only the current and capped 8–14× cases were rendered through the cabin.

| Opening pose | Current coverage | Proposed fade | Proposed coverage | Mean clarity, current → trial |
|---|---:|---:|---:|---:|
| 21,000 ft | 43.04% | 51–90 km | 94.17% | 24.65 → 71.28% |
| 35,000 ft | 17.14% | 85–149 km | 95.57% | 3.94 → 62.49% |
| 40,000 ft | 10.36% | 85–150 km | 94.54% | 1.32 → 59.23% |

At 35,000 ft, **6–10×** reaches 91.31% with 60.89% mean clarity. This is a useful constrained-device setting, reaching 107 km with only 45 intersecting source squares at Opening. **10–18×** reaches 97.75% with 63.12% mean clarity, requiring 137 squares out to 192 km against 89 for 8–14×. That buys only 0.63 percentage points of mean clarity. At 40,000 ft, leaving 8–14× uncapped adds 21 km and 0.46 points. Zoomed Day and Night see no coverage benefit beyond 6–10× in these poses. Prioritize better urban sampling there.

The capture harness uses the camera height above datum as an approximation. The undeveloped surface under these poses is around 60 m above datum. A production policy should subtract a low-pass estimate of local elevation, clamp the terrain budget and limit changes over time. A sudden mountain, hole in the cache or single high tower must not pull the horizon toward the seat. Below flight altitudes, hand back to the existing close camera policy.

## Why moving one constant fails

* [Cruise.swift](../../Native/EstuaryKit/Cruise.swift) checks only the surrounding 3 × 3 squares. The two-axis call requires every intersecting square inside 13.8 km, predicts up to 22 seconds ahead and retains turn guards. Missing one square can hold the entire frame. At the Day origin, a 149,352 m disk intersects 83 squares. Even just 83 × 513² × 28 bytes of terrain vertices is 583 MiB. There are also indices, water, city, forest, transport and CPU data.
* [Renderer.swift](../../Native/EstuaryKit/Renderer.swift) already uses projected size for fixtures. At 21,000 ft and higher, levels 1–3 have zero local range even at maximum internal zoom. Level 0, global water, actors, trees, skyline batches and the 3072² shadow pass still cost work. Patch centres stop at 15.4 km. [World.metal](../../Native/Assets/World.metal) clips at 26 km and bakes in a 9.4–13.8 km fade. Leaving its exponential extinction alone transmits only 1.55% at 85 km.
* The host separately decodes 5/26,000 m depth, switches to analytic sea over 12.6–13.8 km, tries to undo baked airlight, and fades 6.9–13.8 km before returning pure haze. Both sides must change together. Changing the package alone cannot fix these screenshots.

## What the experiment renders

[Horizon.swift](prototype/Horizon.swift) and [Horizon.metal](prototype/Horizon.metal) run outside the package. Each 32,768 m square uses the original seed and world-space Double coordinates. It samples WorldGeography, Hydrology, MetroScale and provisional SettlementAtlas towns. It streams **no additional CruiseBake cities**. Heights follow the wet surface or bed, with the tangent-plane correction `−r²/(2R)`, R = 6,371 km. The original close renderer supplied full detail. At the time, a generated copy of its shader omitted the last application of haze. The composite mixes close colour and depth into the far surface over 9.1–13.4 km. It ignores the close layer outside that disk, including any global sea quad.

* **Terrain.** Store 12 bytes per sample at 128 m inside a 42 km tile-distance guard and 256 m outside. Draw indexed grids at 128, 256 or 512 m. Vertical focal length in pixels is `targetHeight / (2 tan(verticalFOV / 2))`. The first two transitions end at `clamp(32 × focal, 15000, 36000)` metres slant and twice that distance. Morph during the final 35% of each interval. This targets roughly 4–6 projected pixels per interval before clamping. Use the survey gradient for lighting. Snap edge vertices to the shared pitch and quantize the Double eye to 1/64 m before forming Float deltas.
* **Water.** Use a separate R8 mask at 64 m inside and 128 m outside. The extra inner samples fade to the common 128 m lattice by 36 km. The first pass tied water to mesh vertices and visibly broke rivers. Decoupling the mask and smoothing normals raised the opening far cache from 25.5 to 43.1 MiB and serial cold work from 2.54 to about 4 seconds. Narrow tributaries can still disappear.
* **Settlements.** Density, jobs, growth corridors and towns drive surface colour, illustrative block patterns and an emissive mask. These are approximate. They omit exact roads, accepted building silhouettes, airport grading and river diversions around pads. The zoomed view shows the change to softer blocks, especially at night. One of 63 provisional towns in the surveyed disk fails the flood probe. The full generation process may also retry sites.
* **Limits.** The scratch implementation builds all headings to 150 km even when visibility is shorter. Preparation is synchronous for measurement. The old close projection stays flat inside the transition, with up to about 14 m of curvature mismatch. Its output still contains directional daylight. These are experiments for flight cameras, unsuitable as the default for surface views.

## Measured cost

Apple M3 Max, optimized Swift, seed 93180043. [Bench.swift](prototype/Bench.swift) alternates variants on one prepared stream, waits for each command to finish, drops five warmups and times 30 frames per mode. Numbers are median / p95 milliseconds of **scenery GPU time only**. CPU encoding excludes commit and wait. The cabin, clouds, wing and display are additional work.

| View | Stock | Combined | Far alone | Combined CPU | Far draws / triangles |
|---|---:|---:|---:|---:|---:|
| Opening 21k, 1080p | 8.01 / 8.65 | 9.50 / 9.96 | — | 0.85 / 0.94 | 31 / 966,656 |
| Opening 35k, 1080p | 6.43 / 7.14 | 7.81 / 8.61 | 1.60 / 2.20 | 0.69 / 0.81 | 31 / 966,656 |
| Opening 35k, 720p | 6.13 / 6.31 | 6.82 / 6.98 | 0.76 / 0.78 | 0.66 / 0.70 | 31 / 475,136 |
| Day 21k, 1080p | 10.34 / 11.32 | 11.27 / 12.11 | — | 0.91 / 1.05 | 5 / 557,056 |

[Full timings](results/Bench.txt). An earlier run before the edge fix measured 6.44 → 8.96 ms at 35k. Budget roughly 1.4–2.5 ms extra on this Mac until longer tests establish variance. The far-only timing omits the close render. That image loses close street and roof detail. No sustained frame-rate or mobile timing claim follows from these samples.

* The far cache at Opening has 97 guarded squares, 43.08 MiB including shared indices and allocated mask textures. The prototype also uses a scratch BGRA8 + D32 pair, 15.82 MiB at 1080p or 7.03 MiB at 720p before alignment. Existing host surfaces and the 36 MiB sun map are separate. These figures exclude CPU structures, pipeline storage, in-flight retention and temporary generation allocations.
* A serial cold fill took 4.16 s. Moving 32 × 1,024 m east required 14 builds, 655 ms total and 45.57 MiB peak cache. The worst synchronous step was **164 ms**. At 251 m/s that path takes 131 s, so the mean work is modest but its bursts cannot run on the render thread. The isolated cabin capture took about 8.7 s through first Opening, overlapping far preparation with near work.
* The five existing guarded near tiles held **974.91 MiB** in Metal buffers alone. The origin and east neighbour took 8.60 and 9.61 s to generate, respectively, on the serial worker. In a moving cold start, the east neighbour becomes necessary after about 10.3 s of travel. Holding simulation time while cold matters. The current host replay does that. The near guard, device and generation variance leave little margin.
* Those same five buffers contain 444.27 MiB of level 1–3 instance payloads. Their packed FarCity maps total 28.60 MiB and skyline-tagged instances only 71,488 bytes. This is a promising storage split. These two subsets alone omit terrain, towns, airport, roads and vegetation. Extracting them after full baking still pays the original CPU and peak allocation costs.

## Continuity checks

[Survey results](results/Survey.txt) cover the 85 squares intersecting 150 km at Day. All 75,924 shared-edge samples agree on hydrology, density, jobs and corridor. There are 236 bearing disagreements at zero occupancy only. The origin has 14,986 wet samples missed by sea level alone. Of 9,251 river samples, 8,936 lack a strong geographic river prior. A watershed prior cannot replace the drainage survey.

| Pitch | Mean absolute height error | Estimated p99 / max in pixels | Wet coverage MAE in percentage points |
|---|---:|---:|---:|
| 128 m | 0.24 m | <0.07 / 1.85 | 0.52 |
| 256 m | 0.68 m | <0.19 / 3.77 | 1.75 |
| 512 m | 1.73 m | <0.47 / 7.66 | 3.91 |
| 1,024 m | 4.64 m | <1.25 / 11.92 | — |

The reference is ungraded, 64 m wet surface or bed. Height comparisons cover 17.11 million samples at 13.8–150 km, estimating error as height difference × 1,000 px / slant at 35k. This omits off-axis projection and occlusion. Coverage compares mean wet area inside aligned 512 m blocks on whole squares. For zoom or steep ridges, use measured per-patch maximum height residual as a second refinement trigger.

[Metal seam probe](results/Continuity.txt) at 35k crossed east 16,384 m by ±1 m at 40° and 66° vertical FOV. Collinear T junctions initially left up to two clear-depth pixels per frame. Edge stitching removed them. All 7,152,560 required rays in the four initial frames had valid hits by the conservative 135 km test. Returning with upgraded tiles retained reproduced depth exactly and RGB within one code. Full eviction and rebuild reproduced every tested channel exactly. During 2 m motion about 6.3% of raw pixels changed by more than two codes. This includes normal parallax and silhouette changes. Continuous-flight shimmer and repeated altitude or zoom changes still need evaluation.

[Cabin replay](results/Cabin.txt) used the actual unrolled B789 aft-right cameras, weather, wing and glass in a local harness. Day, Resumed and Replay PNGs were byte-identical. Night darkened, Jump changed the scenery and the scheduled flight ran between Jump and Replay. The comparison page uses JPEG copies. iOS 17 and tvOS 17 device targets compiled the Swift prototype against the Estuary module and both Metal shaders. Runtime measurements are Mac-only.

## Original production proposal

1. **Make the distant surface independently available.** Keep the existing public Cruise overloads compatible. Add an opt-in flight mode with a coarse 512 m base from WorldGeography, then asynchronously publish drainage, colour, water and finer terrain in view order. Keep a coarse ring behind the seat for turns. Separate queues and bounded in-flight uploads prevent far builds from blocking the near worker. Retain valid parents until children and shared edges are complete. Drop stale jobs after a seek. Fade to the actual guaranteed coverage, and allow a complete far surface to carry a missing near square. Preserve deterministic readiness for offline captures.
2. **Publish compact cities before admitting heavy geometry.** Split planning, validation and flight products from detailed façade and garden emission. Preserve accepted street alignments, surveyed water, town pads, airport and major-road footprints. The current FarCity map only covers eligible ordinary metropolitan draws with at least 8,192 instances. Decode its material and coverage nibbles into premultiplied colour before building mips. Keep a filtered light channel, rasterize arterial widths by covered area and retain separate sparse tower boxes. Never average packed indices. A flight-only generator must match accepted revisions, including retries. A density map can stand in until validation completes.
3. **Use screen size and local error.** For a feature normal to the view, estimate pixels as `metres × focalPixels / cameraZ`. Account for foreshortening with projected bounds or texture gradients. At the 35k Opening focal length of about 822 px, a 12 m roof at 13.8 km horizontal is about 0.57 px on axis. A 100 m tower at 50 km is still about 1.6 px. Start with 0.7–1.5 px for blending footprints into geometry, hysteresis on loading and longer retention for vertical silhouettes. Drive this from actual overscan render resolution and optical FOV. Retain the existing close path for descents or zoom. Fade out the 3072² shadow pass when its footprint misses the surface. Do not allocate it for far-only frames.
4. **Control memory before extending range on mobile.** Start profiling iOS and tvOS with 6–10×, a reduced target and compact near data. For a clear wide view on capable hardware try 8–14× capped at 150 km. Route pressure through the host's existing resolution controller. Shrink fine patches, then reduce the far endpoint after sustained pressure. Enforce byte limits on residents, upload staging and in-flight resources. Keep colour and depth consistent across LOD changes. Test the oldest supported devices under sustained load, with weather, zoom, turns, seeks and memory warnings. The measured 975 MiB near residency rules out treating the additive Mac demo as an affordable mobile design.

### Contract with Window Seat

| Owner | Required change |
|---|---|
| EstuaryKit | Offer a raw lit surface with no airlight and an explicit emissive mask. Supply frame metadata with active horizontal fade start/end, valid coverage, altitude datum, curvature radius, near scale, depth convention, clear value and a valid-frame indication. Expose the camera basis or projection and inverse. Preserve the current east/south Double origin and local eye offsets. |
| CruiseScenery | Retain the rolled lens fit and identical UV mapping for colour and nearest depth. Send actual target size, lens, velocity, smoothed AGL or elevation estimate, visibility and lighting inputs. For true relighting pass a common sun direction or export material and normals. The prototype still has a baked daylight sun. |
| Cabin.cruiseRange | With the prototype's D32 reverse infinite projection, clear to zero and accept greater depth. For a valid hit, use `5 / depth × length(aircraftRay)` in metres. Read real terrain before falling back to analytic sea or sky. Remove the old 26 km decode and 12.6–13.8 km sea switch. Use full-precision slant range for clouds and traffic. Test any 65,535 m log-distance encodings before extending them to this layer. |
| Cabin.cruiseSurface | Remove the old daylight inversion and the 13.8 km return. Apply weather extinction along the slant ray and the shared final fade in horizontal metres once. Restore local elevation for cloud shadows with `eyeMSL + ray.y × slant + horizontal²/(2R)`. Use consistent curvature in the atmospheric marcher. Fade surface and emissions together through fog and cloud transmission. |

For production use a single curved projection across all surfaces. A 5 m ordinary near plane with a 150 km finite far plane has roughly 268 m of forward distance per D32 step near its limit. Reversed floating-point depth avoids that quantization. Subdivide the existing flat, tile-wide sea quad before curving it. Limit near water, terrain and actors to their actual coverage and resolve the overlap against valid depth. The separate scratch pair is a straightforward experiment. A fused pass or tiled resolve is worth testing on Apple GPUs.

The current host's extinction converges to 12 × 10⁻⁶/m above 5,400 m even in changing weather. For clearer or murkier conditions integrate the lower haze layer separately and bound the endpoint by optical depth and ready coverage. At dusk and night use averaged light energy from roads and buildings, modulated by the solar clock. The prototype still combines the old near image-edge heuristic with distant density-based emission. Snow, small grid patterns and lighting can still shimmer.

## Replaying the study today

The [audit and run instructions](README.md) explain which measurements can be repeated. The original shader rewrite has been replaced by the renderer’s atmosphere switch. A new run measures the checked-out engine.

The cabin captures used an isolated copy of Window Seat’s native checks, shaders and app resources. The comparison holds the aircraft, seat, simulation instant and lens fixed within each set. [Cabin.txt](results/Cabin.txt) records the camera vectors and mappings. Its single-frame timings include startup and other host passes. Use the alternating benchmark for renderer comparisons.
