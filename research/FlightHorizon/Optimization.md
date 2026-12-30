# EstuaryKit at cruise altitude

> **December 2026 measurements.** These results describe the first EstuaryFlight implementation at `e0b799c`. See the [research audit](README.md) for later integration changes and the [matched cabin views](Compare.html) for the three rendering approaches.

[Scenery timings](results/FlightBench.txt) · [Memory traces](results/FlightMemory.txt) · [Depth checks](results/FlightContinuity.txt)

At the 35,000 ft opening, the new **EstuaryFlight** path reached 149.4 km with **30.2 MiB** of resident scenery and **1.28 ms** median scenery GPU time. The existing two-axis Cruise path used 975 MiB at 13.8 km and took 2.72 ms with the new shadow optimisation. The earlier [unmodified build](results/Bench.txt) took 6.43 ms with shadows in a separate run. These are local Mac measurements. The Window Seat measurements used a separate replay harness.

## iPhone and Apple TV

**Recommendation for standalone Cruise.** Validate a single `EstuaryFlight` stream on physical hardware first. Start with `.automatic`, optional lot maps off, and Window Seat's existing scenery resolution controller. Keep the cabin and weather in Window Seat. The host at `26e07e8` still constructs `EstuaryRenderer` and `EstuaryCruise`. Record which renderer is running before comparing results.

Three measurements should guide separate decisions.

* **GPU time.** At 35,000 ft on the M3 Max, [lowering scenery resolution](results/FlightBench.txt) from 1080p to 720p reduced median scenery GPU time from 1.28 to 0.66 ms. The tile cache remained 30.2 MiB. Start at 720p for the device comparison.
* **Memory.** A separate [moving Mac run](results/FlightMemory.txt) peaked at 42.1 MiB of cached scenery and 337.9 MiB of process footprint. Measure the whole player and an equivalent run without scenery to isolate the incremental cost. Track temporary allocations and resources held by frames in flight.
* **Streaming.** [FlightStream](../../Native/EstuaryKit/FlightStream.swift) waits for coarse coverage in all directions before returning a frame. Compare 90 and 150 km caps at 35,000 ft for cold starts, jumps and visible horizon quality. Both caps include the 86 km drainage region. Shortening the outer range primarily removes coarse tiles.

Run the same seed and camera path in Release on the least capable supported iPhone and Apple TV. Include dense cities, turns, zoom, tile crossings, jumps and background/resume. Repeat the flight at normal speed for at least 20 minutes. Check Window Seat's 30 fps target, p95 and p99 frame times, missed frames, peak footprint, thermal state and any sustained resolution loss. Test the optional fine map only after establishing the baseline.

**Deferred hybrid.** Revisit if close views still need actual 3D buildings and the devices show sustained headroom. Explore 512 m or 1 km geometry patches over the flight surface, with shared placement, depth and a bounded cache. Avoid loading a second complete city stream. The earlier hybrid cost estimates are unverified.

## Descent check

The 10,000 ft and 5,000 ft captures use the same clear daylight, position, lens and seat as the high-altitude opening. The seat is about 5 m above the aircraft datum. Both altitudes normally select detailed Cruise in the Mac viewer. The isolated cabin replay explicitly rendered all three variants. The extended horizon with a detailed foreground is the earlier, more expensive research prototype.

| Aircraft | Flight fade | Flight cache |
|---|---:|---:|
| 10,000 ft | 24.4–42.7 km | 18.8 MiB |
| 5,000 ft | 12.2–21.4 km | 18.8 MiB |

The close street grid and individual roofs make the largest difference at 5,000 ft. At 10,000 ft the extended horizon also brings the snow-covered ridge into view. [Capture log](results/Descent.txt) records single frames including the cabin. Use the separate repeated benchmark for timing comparisons.

## What stayed in memory

The detailed generator builds whole 32.768 km squares, including a guard for turns. At the opening five squares held **963,781 generated buildings**. One building can use several instances. A batch submission is also different from a visible pixel. A batch can cross a frustum boundary, lose its depth test or have its geometry shrunk by the shader.

| Opening payload | MiB | Reason |
|---|---:|---|
| Level 0 | 407.20 | Base building pieces, roads, trees and other instances |
| Levels 1–3 | 444.27 | Extra detail retained for a possible descent |
| Terrain | 64.63 | Vertices and index buffers |
| Inland water | 16.79 | Water triangles and instances |
| FarCity | 28.60 | Packed ordinary metro coverage |
| Tracks | 4.14 | Moving actor paths |
| Other and padding | 9.27 | Remaining payload and alignment |

The buffers contain 13,950,536 instances, each 64 bytes. For this wide 1080p lens at 35,000 ft, Cruise submitted **126,373** of those instances in 991 colour batches, all at level 0. It submitted **13,204 of 512,567** instances of the single-mesh residence model. At 21,000 ft the same view submitted 23,719 residences. Other building types, street surfaces and landscape features have their own meshes. The 81,559 ordinary atlas instances at 35,000 ft include non-building geometry and overlap the residence count.

The existing renderer culls groups in kilometre patches. Its small-detail ranges depend on altitude and focal length and already fall to zero in this band. Ordinary mapped metropolitan geometry shrinks into a filtered map across 1.85 km, ending at 7.55–10.1 km horizontal. The wide opening uses 5.70–7.55 km. Unmapped geometry and tower groups can persist farther. The existing scene fades at 9.4–13.8 km. The updated procedural two-axis renderer now fades local shadows from 4,500 to 6,000 m altitude, then skips the shadow pass and releases its 3072² D32 map, about 36 MiB.

## What changed

1. [FlightStream](../../Native/EstuaryKit/FlightStream.swift) fills all headings with a 512 m base, then adds water surveys and finer relief. A second serial worker handles cities. Only one job per worker can be in progress. A move replaces pending requests, and completed stale jobs are discarded. The frame loop checks readiness without waiting for generation. Blocking preparation is reserved for reproducible captures.
2. [FlightTerrain](../../Native/EstuaryKit/FlightTerrain.swift) uses 12 bytes per vertex. A separate one-bit water mask preserves narrower channels. The finest 513² mask takes 32,897 bytes. The high-resolution survey guard ends at 42 km and the medium one at 86 km. River segments are stored once with 32-bit indices in the drainage bins. An isolated centre survey added 5.3 MiB of process footprint versus 13.3 MiB before pooling. All 789,507 sampled water results matched across three squares.
3. [FlightCity](../../Native/EstuaryKit/FlightCity.swift) paints street widths, roof rows, towns, airport plans and major routes into premultiplied 32 m texels using the seed and subdivision planner. It keeps up to 1,024 dry skyline boxes per square. Each occupied map takes about 5.33 MiB including mipmaps, plus up to 48 KiB of tower data. Empty squares skip both. Mipmaps are box-filtered in the consumed rows of the worker's original image, eliminating a second Metal queue.
4. [EstuaryFlight](../../Native/EstuaryKit/EstuaryFlight.swift) uses one colour and reversed-depth pass. Sixteen-kilometre quadrants share 16-bit triangle strips, so only nearby visible sections draw the dense mesh. The [first iteration](results/FlightIterations.txt) kept four maps at the opening and submitted 968,206 triangles at 35,000 ft. An 11-second directional guard now asks for two maps there, and quadrant culling cuts the submission to 492,170 triangles, including 65 tower boxes. A stationary camera needs just one map there. The limit is four. A prefetched neighbour outside the city disk contributes no draws.

## Detail transitions

| Feature | Behaviour |
|---|---|
| Land | Projected focal length in pixels is target height divided by twice the tangent of half the vertical field of view. At full readiness, 128 m sampling merges to 256 m by 32 times that focal length in metres, clamped to 15–36 km slant. The 512 m transition ends at twice that distance. Morphing starts at 65% of each endpoint. |
| Water | A 64 m wetness mask blends to the shared 128 m lattice over the last quarter of the fine range. Detailed drainage gives way to coarse sea coverage at 52.8–80 km horizontal when ready. The coverage radii grow as new surveys arrive. |
| Streets and roofs | The map fades in over 0.65 s after arrival. Trilinear filtering covers subpixel roads and roofs. Illustrative parcel shading fades across 6–19 m per pixel. The map yields to regional density and employment patterns over 10.4–15.4 km horizontal. |
| Skyline | The projected-height estimate blends boxes in over 0.7–1.5 px. Their height also fades out across 12.2–15.4 km horizontal. |
| Atmosphere | Daylight applies slant extinction and a final horizontal fade. Default bands are 51–90 km at 21k, 85–149 km at 35k and 85–150 km at 40k. This version uses altitude above datum. The surface bends down by horizontal distance squared divided by 12,742,000 m. |

## Foreground and weather

These measurements use the automatic policy. The [city detail controls](../../README.md#city-level-of-detail) also allow a fixed maximum or a custom distance taper. Those options change when the finest map is sampled. A custom range also limits which cities can request fine maps, using the 3,500 m terrain envelope, the camera height, region bounds and a guard for movement.

The opt-in `EstuaryFlight(scene: scene, output: .surface, foregroundLots: true)` keeps the 32 m survey, tower instances and draw count. [FlightLots](../../Native/EstuaryKit/FlightLots.swift) reuses street boundaries and the city's lot subdivision rules. Each 8 m cell stores two bits for open ground, shade, roof or road. A 1,024 m square costs 4 KiB when occupied. A full tile costs 4 MiB plus its 4 KiB page table, before alignment. The stream admits at most four city tiles. While creating a city the worker also holds a CPU copy. The colour map supplies neighbourhood tints. The footprints represent local building patterns and can differ from final street-level buildings.

The shader decodes four neighbouring cells and blends their coverage. Detail fades smoothly from 6 to 12 km horizontally and from 9 to 18 m per pixel. The two weights multiply. The larger of the slant estimate and projected ground footprint accounts for resolution, tilt and zoom. Empty cells retain the original shading. The coarser city survey still fades to regional density across 10.4–15.4 km. A zoomed-out camera can stop showing the extra detail while the pages stay resident. The option defaults to off so hosts can choose a memory budget.

The 20,000 ft replay covers 150.95 km with seed 93180043. At 07:00 an early four-bit map took the scenery cache from 39.11 to 60.92 MiB. The two-bit version used **50.03 MiB**. Across 200 matched frames it added **4.89 MiB on average**. Both versions of the optimized renderer submitted 37 terrain draws, 366,024 terrain triangles and 148 skyline instances at 07:00 and 1080p. The [timing log](results/Foreground.txt) includes both the isolated scenery and full cabin runs.

| Matched scenery GPU time, median / p95 | Original | With foreground |
|---|---:|---:|
| 1080p at 07:00 | 1.234 / 2.220 ms | 1.282 / 2.220 ms |
| 720p at 07:00 | 0.676 / 1.383 ms | 0.687 / 1.256 ms |

Run `.native/flight-bench/FlightBench --lots` after building the benchmark. It alternates both paths on the same camera for 80 pairs after ten warmups. On this M3 Max, full-screen cloud rendering had a much larger cost than the foreground. In a separate 1080p replay at 07:00, median GPU times including the cabin were **1.82 ms clear**, **4.25 ms automatic**, **10.47 ms few clouds** and **14.17 ms scattered cumulus**. The scattered preset reached 17.05 ms at p95. Hold scenery detail steady and adjust cloud resolution first if targeting 60 Hz. These are stationary offline samples with full-resolution weather. Mobile hardware, sustained thermal load and the game's adaptive playback need separate measurements.

The local replay uses Window Seat's cabin, cloud shader and Cruise weather from 26e07e8. A local adapter supplies extended-range depth and haze. Time, aircraft position and wind advance while the camera holds its daylight view and altitude. For the same route as the clear pass, the scenery has a fixed offset of 96 km west and 10 km north. Automatic weather uses the seeded flight profile. Few and Scattered use their respective in-game air masses. Traffic and additional camera motion are omitted. Each preview uses the 200 instants 0, 3, …, 597 s at 10 fps. The end-of-flight check at 600 s is outside the movie.

## Measurements

Apple M3 Max, seed 93180043, optimized Swift, 30 alternating samples per mode after five warmups. The target and camera match within each row. GPU entries show median / p95 command time in ms. CPU timing covers encoding. The cabin, cloud renderer and display are separate.

| Pose | Cruise GPU | Flight GPU | Flight CPU | Flight cache | Terrain draws |
|---|---:|---:|---:|---:|---:|
| Opening 21k, 1080p | 4.334 / 5.611 | 1.096 / 1.115 | 0.042 / 0.051 | 26.93 MiB | 43 |
| Opening 35k, 1080p | 2.722 / 3.825 | 1.283 / 2.094 | 0.067 / 0.073 | 30.18 MiB | 96 |
| Opening 35k, 720p | 2.393 / 3.232 | 0.657 / 0.719 | 0.049 / 0.067 | 30.18 MiB | 96 |
| Zoomed day 21k, 1080p | 6.014 / 7.112 | 0.987 / 1.501 | 0.043 / 0.053 | 32.08 MiB | 10 |

At 21k, the first coarse frame completed after 94 ms with pipelines already created, and all guarded products took 1.94 s. Preparing all five detailed Cruise tiles took 22.97 s. At 35k on a fresh flight the first frame completed in 159 ms and full preparation took 1.98 s. The timing for 35k in the alternating benchmark is an incremental climb from 21k.

In a separate test, 256 steps advanced 64.68 km in 8.4 seconds of wall time, about 30 times normal travel speed. Every call returned a frame after warmup. Peak sampled scenery was **42.10 MiB**. The renderer evicted 58 products and held 119 kB of shared indices after suspension. The paced, moving run had 0.174 / 0.604 ms CPU encoding and 3.204 / 6.841 ms GPU time. This run waits for the GPU and sleeps 20 ms per step. It does not measure sustained frame rate.

### The process footprint is larger than the cache

The cache counts Metal buffer and texture allocations plus shared indices. The process also owns 1.70 MiB of reusable meshes, a 16.19 MiB colour/depth pair at 1080p, pipelines, CPU workspaces, driver allocations and any resources held by commands in flight. macOS accounts for shared memory in several ways. Avoid summing RSS, the graphics ledger and Metal's allocated bytes.

* **Driver and texture generation.** A control that only cleared the targets reached a physical footprint of 228.7 MiB, dropping to 31.6 MiB after three idle seconds. The graphics ledger accounts for most of that difference. The moving flight test initially reached 493.1 MiB with GPU-generated mipmaps. Moving the same filter to the background CPU worker reduced peak physical footprint to **337.9 MiB**. Peak sampled Metal allocation in the latter trace was 60.9 MiB. Both runs had identical 42.1 MiB cache peaks. Hardware, driver and workload matter here.
* **Detailed Cruise.** A separate run drawing the stationary 35k opening with the detailed stream reached **2.55 GiB** physical footprint. After suspension, Metal allocation fell to 19.3 MiB, while the process still occupied 1.13 GiB. This varied across launches. In a follow-up VM sample after suspension, the small and large allocator regions held 662 and 723 MiB resident, including 263 MiB marked reusable. IOAccelerator regions had fallen from 981 to 6 MiB. The malloc counters reported only 1.7 MiB in use. An explicit allocator pressure request in that probe returned zero. The trace identifies the regions, without attributing every retained page to a Swift object.
* **Practical implication.** Start a high-altitude session directly in EstuaryFlight. A previous detailed bake can leave a much higher process footprint even after all buffers have been released. The next detailed-mode experiment should measure peak allocation while packing the per-mesh arrays in UrbanFabric and CivicBatch, growing the tile Data and uploading its contents. The package makes no global allocator changes.

### Validation and limits

The [16-view test](results/FlightContinuity.txt) found zero holes across 26,119,688 required ground rays and no invalid depth samples. It crossed a seam, a corner and both detail boundaries. Holding projection fixed while changing topology caused zero sky/ground flips. Maximum changes in forward depth were 0.55 and 1.41 m. The [validated cabin replay](results/FlightReplay.txt) passed day, night, resume, region jump, scheduled flight and seeded replay. Day, Resumed and Replay PNGs were byte-identical. The replay uses a local test harness in Estuary. The package and both shaders compiled for iOS 17 and tvOS 17. Physical mobile devices and sustained thermal performance remain untested.

This is a flight representation. It skips individual street furniture, full houses, traffic, grade adjustments and final site validation retries. Its attenuated roads, representative roofs, tower volumes, airport surfaces and raw drainage can differ from the detailed world. This is especially visible in the zoomed day view. Narrow channels can disappear. A cold start briefly shows coarse terrain before the drainage and coverage arrive. The Mac preview uses a discrete altitude handoff and can hold the previous frame while reloading street-level scenery. It does not crossfade between renderers.

The original Window Seat integration proposal used `.surface` with the unrolled camera and east/south coordinates. For host lighting, see the [renderer instructions](../../README.md#live-lighting) and use `.litSurface` when the host expects emissions in RGB. The remaining notes here describe the original `.surface` contract. Decode positive reversed D32 as `5 / depth` forward metres, then multiply by the length of the unnormalised projection ray for slant metres. Zero means no hit. Replace the old 26 km depth decode, the 13.8 km fallback and baked haze inversion. Use the active frame's horizontal fade, apply weather and the solar clock once, and account for curvature in cloud shadows. RGB contains directional daylight shading and alpha estimates emission. Night lighting is approximate. Scheduled flights remain separate.

## Run it

Use the [package example](../../README.md#high-altitude-flight) or run the Mac viewer from this worktree. The first command builds a separate app inside the ignored directory. Use the last command independently for offline [camera captures](FlightCameras.json).

```sh
bash tools/build-mac.sh 93180043 .native/FlightPreview.app
ESTUARY_AERIAL=1 ESTUARY_SEED=93180043 .native/FlightPreview.app/Contents/MacOS/Estuary
ESTUARY_AERIAL=1 ESTUARY_SEED=93180043 ESTUARY_CAMERAS=research/FlightHorizon/FlightCameras.json \
  .native/FlightPreview.app/Contents/MacOS/Estuary --inspect .native/flight-preview
```

The still cameras have zero velocity, so the opening preloads one fewer city than the eastbound benchmark. The [Mac app log](results/FlightPreview.txt) records the standalone frames. Run the following with a Metal device. The benchmark also loads the full five-tile detailed stream. Its separate processes isolate Cruise, moving flight and clear-only footprints. Timing in the alternating run holds both paths resident.

```sh
bash tools/flight-bench.sh
swift test -c release --filter 'CityDetailTests|FlightTerrainTests|FlightCityTests|CruiseRenderBudgetTests|EstuaryFlightTests|FarCityTests|CitySurveyTests|HydrologyTests'
bash tools/check-apple.sh
```
