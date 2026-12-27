# Street surveys and growth in Estuary

**Make the oldest road and its property lines the starting point for each district.** An apartment block might replace three narrow buildings, while the shop widths at ground level and the lane behind it still follow the old boundaries. From a plane, this gives differences in density and direction a visible cause. A few deterministic planning passes can suggest that history without simulating a population.

The three reviews cover [street networks](Streets.md), [buildings and property](Buildings.md) and [large regions and distance detail](World.md). The [nine metro profiles](../MetroScale.md) and [airport maps](../Airports.md) document the references behind this build.

## Changes in the native build

* The earlier warp moved several parallel streets in unison. [The replacement survey](../../Native/EstuaryKit/CitySurvey.swift) splits an inherited route at later junctions. Old market roads and slopes influence individual districts. A narrow street shared only by two parks can become a footpath.
* Each occupied group must include two or more blocks and reach a street at least 10 m wide. This is a local connectivity check. Access to a regional job centre still needs a separate routing test.
* [The terrain and regional surveys](../../Native/EstuaryKit/RegionalGrowth.swift) share a relief model. Across the nine seed 1847 profiles, the 60 connected hubs required 6.081 km of over-water growth corridors versus 20.948 km for straight connections to the closest older hub. This measures development bands. Individual bridges use the road planner.
* Neighbouring buildings inherit plot widths and materials. The port retains mills, small sites and a mixture of old and merged titles. Tall silhouettes remain 3D. The distant texture preserves ordinary roof, tree and street coverage at about 10.67 m per texel.

## Inspect the same land twice

[![Original and revised street plans](../../previews/MetroSurveys.png)](../../previews/MetroSurveys.png)

[StreetPlan.swift](StreetPlan.swift) reads the metropolitan instance arrays after lot and street acceptance. Both images cover the same 3,072 m square, north up, with seed 1847. Wider streets are gold, smaller streets and paths are mint, buildings are blue-grey. Airports, specialist settlements, regional meshes and vegetation are omitted. Run from the checkout root on a Mac.

```sh
mkdir -p .native/plans
swiftc -O -whole-module-optimization -parse-as-library -swift-version 5 -module-cache-path .native/cache Native/EstuaryKit/*.swift research/Next/StreetPlan.swift -o .native/plans/plan
.native/plans/plan .native/plans/survey
```

[CitySurveyTests.swift](../../Native/Tests/CitySurveyTests.swift) checks shared plot boundaries and junction splitting. At the origin before applying local road reservations, the survey found 113,157 three-arm junctions and 20,505 four-arm junctions, including paths. On a 440 m wide border strip, two independently generated neighbours agreed on all corners of 720 common blocks within centimetre rounding. This tests the shared survey before tile-specific exclusions and rendering.

## Measuring the buildings that actually appear

We measured the metropolitan building instances produced for seeds 1847, 31 and 2026. Each row averages three generated regions. The first three percentage columns show the share of each entire ring under a roof. The final columns describe the innermost ring. All results in this table are synthetic.

| Reference | 0–2 km | 2–6 km | 6–10 km | Mean roof height | Roof area over 100 m |
|---|---:|---:|---:|---:|---:|
| Chicago | 43.8% | 25.9% | 15.6% | 31.0 m | 4.31% |
| Los Angeles | 37.5% | 19.1% | 18.2% | 21.2 m | 0.86% |
| San Francisco Bay | 35.4% | 17.7% | 10.4% | 23.6 m | 1.45% |
| Seattle | 38.0% | 17.2% | 6.7% | 21.9 m | 0.98% |
| Tokyo | 39.8% | 26.5% | 18.6% | 27.2 m | 0.92% |
| Osaka | 42.4% | 31.4% | 26.4% | 25.7 m | 0.82% |
| Sydney | 30.2% | 16.2% | 15.8% | 24.2 m | 1.73% |
| Melbourne | 42.1% | 28.6% | 21.2% | 23.5 m | 1.50% |
| New York | 40.1% | 20.6% | 19.9% | 42.7 m | 7.42% |

The Tokyo-scale centre rose from 26.5% roof coverage in the [earlier measurements](roofs.csv) to 39.8%. The new surveys use smaller blocks and fill more of the available frontage. The New York profile has a similar central footprint but much taller roofs. The outer rings include water. These measurements compare fictional profiles and do not establish a fit to real city density.

The [measurement program](Measure.swift) runs the terrain, street reservations and urban generator used by the app. It projects the metropolitan building rectangles onto a 5 m sampling grid within 10 km of the main centre. Each sample takes the highest overlapping component above local ground, rounded to a metre. This counts a footprint only once where a tower sits on a podium. The raster uses bounding heights, including the ridge for a pitched roof. It excludes specialist town meshes, airports and vegetation, and includes water and reserved space in total area. The [full 81 rows](inherited-roofs.csv) include the 90th and 99th percentiles. Run the diagnostic from the repository root with **bash research/Next/measure.sh 1847 31 2026**.

## The next three tests

1. **Connectivity first.** Compare the district graph with the previous warped lattice on the same terrain. Test route detour, street continuity over 500 m and disconnected frontage. [Post, Ledoux and Patil, §§4.2 and 6](https://isprs-annals.copernicus.org/articles/XII-4-W1-2026/277/2026/isprs-annals-XII-4-W1-2026-277-2026.pdf#page=3) describe local street metrics and multiple ways of generating buildings inside the network. Fit local mixtures separately in centres, suburbs and industrial districts.
2. **Property history.** Hold the road graph fixed. Compare even spacing with runs of narrow plots, shared setbacks and selected combinations. In deep blocks, try a shared lane where it gives otherwise inaccessible plots an address. Measure both excessive repetition and excessive difference between neighbours.
3. **Cruise continuity.** Generate an area once as a whole and again with different tile cuts. Require the same set of occupied lots. Measure visible silhouette changes through a turn, peak resident bytes and frame-time outliers. Measure silhouette drift against full detail and try separating detail page eviction from region eviction.

## A real-world validation pass

The [JRC building height layer](https://developers.google.com/earth-engine/datasets/catalog/JRC_GHSL_P2023A_GHS_BUILT_H) provides a modelled 2018 mean at 100 m resolution. The companion [built surface series](https://developers.google.com/earth-engine/datasets/catalog/JRC_GHSL_P2023A_GHS_BUILT_S) reports square metres within 100 m cells at five-year intervals with temporal interpolation or extrapolation. Aggregate Estuary to the same cells. First compare land masks, then built surface, then mean height over occupied samples. Flag the year mismatch if using the 2020 surface epoch. Keep tower maxima separate from cell means. No real height rasters were imported in this pass.
