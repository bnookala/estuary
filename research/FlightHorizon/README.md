# Flight horizon research

[Compare eight cabin views](Compare.html) · [Original study](Study.md) · [EstuaryFlight measurements](Optimization.md) · [Current renderer guide](../../README.md#high-altitude-flight)

**Keep the long view and use the compact aerial renderer at altitude.** At 35,000 ft the original 13.8 km cutoff left very little ground in the opening view. The first experiment extended the horizon but kept five detailed tiles resident. EstuaryFlight replaced that combination with a curved terrain surface, filtered city maps and sparse towers. The most useful remaining visual question is how much detail a descent or a zoomed view loses.

| Original Cruise | Detailed foreground plus distant terrain | EstuaryFlight |
|---|---|---|
| [![Original view at 35,000 ft](captures/Clear35000-before.jpg)](captures/Clear35000-before.jpg) | [![Two-pass prototype at 35,000 ft](captures/Clear35000-after.jpg)](captures/Clear35000-after.jpg) | [![Aerial renderer at 35,000 ft](captures/Clear35000-flight.jpg)](captures/Clear35000-flight.jpg) |

Open `Compare.html` locally with its adjacent `captures/` directory. The images are archived 1920 × 1080 renders with the same camera within each set. Select **Original Cruise** to inspect range, or **Detailed + horizon** to isolate the cost in visual detail. Start at [35,000 ft](Compare.html#Clear35000/stock) for range, [5,000 ft](Compare.html#Clear5000/study) for roads and roofs, and [night](Compare.html#Night/study) for lighting. The study forced all three variants at low altitude.

## What still holds

Checked against Estuary `af986ed`. The original study used Estuary `ee55897` and a local Window Seat `26e07e8` replay. The first production implementation and its measurement logs landed in `e0b799c`.

### Retest at 35,000 ft

The aerial renderer retained the original **30.18 MiB** cache and reached **149.4 km**. The detailed stream grew from 974.91 to 1,045.65 MiB, so its old memory figure understates the cost of keeping both layers. These counters exclude render targets, temporary allocations and other process memory.

| Scenery path | Resident scenery | GPU median / p95 |
|---|---:|---:|
| [Detailed Cruise](results/FlightBench-af986ed.txt) | 1,045.65 MiB | 3.705 / 4.472 ms |
| [Two-pass prototype](results/PrototypeBench-af986ed.txt) | Same detailed stream plus 43.08 MiB | 5.082 / 5.270 ms |
| [EstuaryFlight](results/FlightBench-af986ed.txt) | 30.18 MiB | 1.421 / 1.963 ms |

Apple M3 Max, seed 93180043, opening camera at 1920 × 1080. Each tool used the same optimized EstuaryKit build, five warmups and 30 timed frames per mode. The two tools ran separately. The prototype timed its two passes before atmospheric compositing. FlightBench used daylight output. These are scenery-only samples, with no cabin, clouds or display. Use the numbers to compare workloads, allowing for run-to-run variation.

Both seam logs reproduced byte for byte. The [production check](results/FlightContinuity.txt) found no holes or invalid depth values across 26,119,688 required rays in 16 views. The [prototype check](results/Continuity.txt) exercises a smaller set of views.

### Evidence and limits

| Evidence | Use today | Limit |
|---|---|---|
| [Coverage calculator](Coverage.mjs) and [36 results](results/Coverage.tsv) | Compare fade distances for the recorded seat and lens. The calculator reproduced the file byte for byte. At 35,000 ft the modeled coverage rose from 17.14% to 95.57%. | Coverage counts rays through the window that hit curved sea level within range. It excludes clouds, the wing and terrain relief. The row named `current` means the original 13.8 km baseline. |
| [Terrain survey](Survey.swift) and [results](results/Survey.txt) | Evaluate how coarser sampling loses rivers and ridges. All non-timing values reproduced across 85 squares, including zero hydrology disagreements at 75,924 shared samples. | One seed, ungraded terrain. A provisional town failed a flood check. The survey excludes final site validation. |
| [Cabin replay](results/Cabin.txt) and 24 JPEGs | Review the same seat across altitude, weather and zoom. | These images document the experiment. Recreating them requires the original host harness and app resources. Single-frame timings include host work. |
| [Two-pass prototype](prototype/), [benchmark](results/Bench.txt) and [seam checks](results/Continuity.txt) | Explain why adding distant terrain on top of the detailed stream was expensive. Keep as a control for future rendering experiments. | The synchronous prototype is outside the package. Its seam probe checks the distant surface alone. Use the production benchmark for current comparisons. |
| [Flight measurements](Optimization.md#measurements) and [memory trace](results/FlightMemory.txt) | Separate scenery GPU time, resident resources and whole-process footprint. | The 30.18 MiB cache and 1.283 ms median at 35,000 ft describe an earlier M3 Max run. Retest on the target build and device. |

## What changed

- [EstuaryFlight](../../Native/EstuaryKit/EstuaryFlight.swift) uses eye height above datum. Its end distance is 14 times that height, with a 20 km minimum and a configurable cap up to 150 km. The fade starts at 8/14 of that distance, capped at 85 km. The study's proposed smoothed height above terrain remains an experiment.
- [FlightStream](../../Native/EstuaryKit/FlightStream.swift) supplies coarse coverage before finer surveys and city data arrive. [FlightCity](../../Native/EstuaryKit/FlightCity.swift) and [FlightLots](../../Native/EstuaryKit/FlightLots.swift) handle aerial detail. The proposal to build these systems in the original report is historical.
- Window Seat at `c738e41` already selects `.litSurface` for high-altitude gate-to-gate Cruise and can fall back to it during descent. Its `Apple/Native/CruiseScenery.swift` switches at 4,000 m on that path. The Mac viewer has separate thresholds. A host consuming lit RGB should apply its atmosphere once and use the frame's depth scale and fade bounds.
- The old `near.sh` relied on an exact line in `World.metal`. Lighting changes broke that rewrite. The research benchmark now sets `rendersAtmosphere = false` and preserves the study's zero near-emission mask. Fresh runs measure the checked-out engine. The archived measurements are unchanged.

## Repeat the checks

Run from the repository root. The coverage calculation only needs Node. The Swift tools need macOS and Xcode. The rendering probes require Metal.

```sh
node research/FlightHorizon/Coverage.mjs | diff -u research/FlightHorizon/results/Coverage.tsv -
bash research/FlightHorizon/build.sh
.native/horizon-kit/Survey
```

For the historical experiment, run `.native/horizon-kit/Continuity` to inspect depth holes and seam changes, then `.native/horizon-kit/Bench` to time the separate passes. The probes print measurements. Inspect the counts and compare with the saved logs. The benchmark keeps a full detailed stream in memory.

To repeat the production checks with the same library as the prototype, run the following from the root after `build.sh`.

```sh
kit=.native/horizon-kit
for tool in FlightBench FlightContinuity; do
  swiftc -target "$(uname -m)-apple-macosx14.0" -O -swift-version 5 -module-cache-path .native/cache \
    -parse-as-library -I "$kit" -L "$kit" -lEstuaryKit "tools/$tool.swift" -o "$kit/$tool" && "$kit/$tool"
done
```

For the full production suite including memory tests, run [`bash tools/flight-bench.sh`](../../tools/flight-bench.sh). For a release decision, measure sustained frame times and peak process memory on physical iPhone and Apple TV hardware with weather, zoom, turns and a descent. The historical captures cannot settle those questions.
