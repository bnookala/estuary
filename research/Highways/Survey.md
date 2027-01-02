# Does the current network leave room for highways?

Two independent screens at `be1f67b` measure how much of the problem ordinary roads already solve. Neither screen generates a highway.

## Regional coverage

[Survey.swift](Survey.swift) tries seeds 1 through 256. It takes the origin planning region and its eastern neighbour only when both have `urbanWeight ≥ 0.4`. Each pair covers 10 × 5 streaming tiles. For each shared interior border, ask [WatershedRoutes](../../Native/EstuaryKit/WatershedRoutes.swift) on both sides. Require identical world positions or two absent passes. Flood the graph of open borders from the tile containing the first job centre.

| Measure | Result |
| --- | ---: |
| Eligible pairs | 51 of 256 |
| Tiles with no town in the initial survey | 977 of 2,550 |
| Borders with matching passes | 1,324 of 4,335 |
| Borders on which the planners disagreed | 0 |
| Pairs with a path between core tiles | **11 of 51** |
| Pairs with at least one core tile having no open border | 22 of 51 |
| Airport bids in another tile reachable from their core tile | 24 of 45 |

A path here assumes free movement between all passes on one tile. It proves neither a usable street connection to the core nor adequate highway curvature, width or capacity. A missing path excludes detours outside the two regions. The atlas can propose an airport that the detailed survey later omits. The test covers a bounded area and supports no worldwide estimate of disconnection.

For a concrete comparison, **seed 123** connects core tiles (1, 1) and (5, 1) in this screen. **Seed 15** has no such chain from (0, −1) to (5, −1). Both regions in each pair have full urban weight. Use the first to compare a parallel highway with shared rights of way. Use the second to test an independent search that can reject an unaffordable route. Neither outcome commits the detailed planner to building a motorway.

## Inside the grid

![Projected intersections along 15 lines in five fictional metro layouts](Crossings.svg)

The second screen selects five full-weight, fictional city profiles whose cores leave room for a survey in one tile. This is a separate sample, including seed 262 outside the first sweep. It runs [CruiseBake](../../Native/EstuaryKit/Cruise.swift#L225) for each core tile and uses the final [StreetNetworkMap](../../Native/EstuaryKit/StreetNetworkMap.swift#L7). All five passed normal validation without a retry or warning.

| Scale reference | Seed | Tile | 3 km north | Through core | 3 km south |
| --- | ---: | ---: | ---: | ---: | ---: |
| San Francisco Bay | 262 | (0, −1) | 66 | 73 | 91 |
| Chicago | 129 | (0, 1) | 97 | 66 | 85 |
| Tokyo | 15 | (0, −1) | 106 | 80 | 48 |
| Seattle | 123 | (1, 1) | 86 | 66 | 78 |
| Osaka | 216 | (1, 0) | 78 | 73 | 86 |

Each line runs 4 km west to 4 km east of the principal job centre's easting. Count projected vehicle street centrelines once per centimetre of intersection position. A half-open interval in the north–south direction avoids double counting shared endpoints. Collinear segments are ignored. No intersection is created in the generator.

There are **1,179 hits on 120 km of sample lines**. Among the 1,164 gaps between consecutive hits on the same line, **1,157 are under 400 m**. That threshold is the example 8 m climb and descent at a 4% grade on level ground. A short gap makes a complete return to grade between those two crossings unlikely under that assumption. Retaining a grade across many blocks is worth testing before attempting individual humps.

The measurements exclude gaps at line ends. They do not count foundations, rail, sidewalks, existing deck heights, terrain changes or hydrology. In the Tokyo-scale case the southern line encounters fewer streets. A stretch without streets may be water or steep terrain. Check it against terrain and preservation costs before treating it as an opportunity. The screen cannot determine the winning route or the number of bridges. An earlier reservation can also change the grid itself.

## Replay

From the worktree root on a Mac with the Swift toolchain and Metal SDK, run

```sh
research/Highways/survey.sh
diff -u research/Highways/Crossings.svg .native/highways/Crossings.svg
```

The script compiles the probe alongside the unchanged kit, prints the seed decisions and tile counts, then writes the plot under the ignored `.native` directory. It requires no change to the package, viewer or test targets. Differences on newer revisions can reflect real street or settlement changes.
