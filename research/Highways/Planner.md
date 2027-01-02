# Generate a region from geography

[Open the planner](Region.html) · [Inspect movement diagrams](Movements.html) · [Read the native audit](DynamicKit.md) · [Back to the study](README.md)

A world supplies terrain and potential demand. It never supplies a city plan. The study runs the same [planner](Planner.js) over synthetic terrain and raw EstuaryKit surveys. It has no table of city outlines, airport plans, railway networks or road maps. A site that fails the survey can stay empty. A seed lets you repeat the experiment.

## Try to break the plan

1. Open **Generate a region** locally. Each visit starts with a fresh seed unless the URL specifies one. Rebuild without changing anything to repeat the result.
2. Hold the seed constant and raise **Flood test**. Watch the planner reconsider low-lying employment sites, runway and quay locations, usable highway approaches and the streets around them. This changes the land mask. It does not solve new hydrology or expand EstuaryKit's surveyed marine classification.
3. Lower **Demand**. A smaller market can lose a second runway, branches, stations, highways or entire centres. Zero demand must leave the region empty.
4. Select a layer to isolate it. Zoom into an airport or port to see the internal links. Select a junction to compare the chosen design with alternatives. **Trace this junction’s movements** passes the selected type and survey-derived shape parameters to the explorer. The drawing uses a local compass frame. Its north arm need not point north on the map.
5. **Save plan JSON** exports the decisions, including every junction's candidate scores. The import control expects a raw terrain survey. It does not restore a saved plan. Changing the seed switches back to browser terrain.

### Use actual EstuaryKit terrain

From the worktree root on a Mac with the Swift toolchain, run the following. The example number is a test input. Any UInt32 seed is valid.

```sh
research/Highways/terrain.sh 262
```

Select **Import EstuaryKit survey** and choose `.native/highways/terrain-262.json`. The [exporter](Terrain.swift) samples a 42 × 28 km window at 250 m intervals. It uses the settlement atlas to centre the survey window unless you pass the desired east and south coordinates in world metres after the seed. Reusing a seed replaces that seed's local survey file. The Swift utility exports only the seed, centre, height relative to sea or local water, marine classification and land suitability. It reads the underlying hydrology of each intersected tile before any developed land or reclamation.

A browser seed alone produces synthetic terrain. To repeat an imported run use the same raw survey, demand and flood settings. Changing the window can change the selected centres and connections. A native implementation must resolve regional ownership and neighbouring bids before clipping the answer into tiles.

## How each decision is made

| Decision | What can move, grow or disappear |
| --- | --- |
| Centres | Rank dry sites using relief, land suitability and spatially varying development potential. Competing centres need enough separation. Available land and demand bound the count, with a study cap of eight. Strength stands in for employment and travel demand. |
| Airfields | Search across candidate sites and bearings around a generated wind direction. Compare relief and access. Try both sides for the terminal, grow piers and gate positions, connect gates to taxiways, and fit extra parallel strips only when demand and land permit. Reject a site if it blocks prior access or cannot reach a centre. |
| Ports | Search shoreline tangents for usable frontage, marine approach and dry backland. Grow the quay, divide berths using sampled depth, extend storage rows inland, fit the truck road and connect a gate to a centre. Undo a failed reservation. |
| Highway network | Compare city pairs by strength and separation. Find perimeter gateways and price distance, hills, bends, water and core disruption. Test a second through link across a dry trunk, then branches to remaining markets. Test a bypass only for a substantial detour with sufficient demand. Check new ends for access and connect each surviving end to a public approach. |
| Rail | Bid from eligible origins in demand order. Search in all directions with steeper penalties for grades and bends. Attach subsequent branches to existing tracks. Measure the straight approach at each stop and test both sides for platform strips and port sidings. |
| Interchanges | Detect three- and four-arm highway junctions in the actual graph. Rank complete movement families by approach count and direction, nearby demand, land available in four quadrants, development intensity and the role of the connection. For local exits, find a reachable dry crossroad landing separated from other exits and highway ends. |
| Streets and infill | Expand from each centre along locally derived axes. Slope, land reservations, demand, varying block spacing, bend and edge retention affect which links survive. Sample development between streets outside rail and highway cells. |
| Structure proposals | Mark water crossings as bridges. Flag dense runs and crossings for a cut on dry, gentle ground or a deck near water, steep terrain or rail. Keep other sections at grade. Fit a continuous vertical profile in the future native solver. |

A service exit and a transfer between highways serve different trips. The catalogue also allows a road to cross with **no exchange**. Incomplete transfers require an alternative route for every omitted movement. Experimental lane arrangements need separate conflict checks. Both stay out of automatic selection in this study. See the [interchange criteria](Interchanges.md).

## Reproduce the checks

Run the two JavaScript checks directly with Node. No package installation or server is required. Omit the survey arguments to run only the synthetic cases.

```sh
node research/Highways/check-movements.mjs
for seed in 15 123 129 216 262; do research/Highways/terrain.sh "$seed"; done
node research/Highways/check-regions.mjs .native/highways/terrain-{15,123,129,216,262}.json
```

The [regional checks](check-regions.mjs) cover 96 synthetic seeds across four demand levels, five raised-water runs and five imported surveys. Additional checks cover repeatability, zero demand, wholly flooded land and invalid inputs. They verify dry access, airport taxi links, wet berths, connected highway and rail networks, feeder roads at highway ends, service exit access, complete candidate movements and a transfer for each highway branch point.

| EstuaryKit terrain seed | Centres | Airports | Ports | Rail links | Highway paths | Street links | Junctions |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 15 | 4 | 1 | 0 | 4 | 3 | 1,722 | 5 |
| 123 | 8 | 2 | 0 | 8 | 7 | 3,291 | 13 |
| 129 | 6 | 1 | 2 | 8 | 5 | 3,923 | 12 |
| 216 | 8 | 2 | 0 | 8 | 8 | 4,479 | 13 |
| 262 | 6 | 1 | 2 | 7 | 5 | 2,666 | 10 |

These counts come from the study's own generated layouts on the exported geography. The full 106-survey batch produced **219 three-arm transfers, 48 four-arm transfers and 729 service interchanges**. Of the 63 ramp designs in the catalogue, 43 entered a comparison and 42 won at least once in this batch. Selection does not imply a successful engineering fit.

**Sensitivity and variety.** With the same seeds and demand, raising the water threshold by 25 m changed coordinates in all 17 measured layers at least once across five comparisons. A layer had to be present in both runs for a change to count. This includes individual gates, taxi links, piers, platforms, sidings, berth lines, storage rows and port roads. Every measured layer also had more than one nonzero item count across the survey batch.

The test re-expresses geometry relative to the first usable line, removes translation, rotation, uniform scale and reflection, then rounds the coordinates. It found 104 highway networks, 97 rail networks, 106 street networks, 129 airport layouts and 168 port layouts with distinct normalized shapes. The last two counts are individual facilities. This check can detect simple reuse. Reordered lines or small perturbations can still give different signatures, so source review and constraint checks remain essential.

The [movement checks](check-movements.mjs) independently enumerate permitted and missing trips. They test every diagram at three settings on each of four controls and both driving sides. Across 63 interchange designs and two crossings without ramps, 10,530 configurations passed **105,948 movement path checks**. The checks include continuous path commands, finite coordinates, the correct inbound and outbound arms, and mirrored travel direction.

## What remains unproved

The regional study uses one coarse window with heuristic costs and simplified growth rules. It only explores a subset of possibilities, including parallel runways, straight quay segments and streets grown on locally warped axes. The demonstration does not pack buildings and aircraft, solve navigation channels, lay turnouts, or ensure that every projected crossing has viable grades. Small offsets and short links can fall within one survey cell. Development dots show potential, not surveyed parcels.

The [structure solver](Structures.md), [traffic operations](Traffic.md), final ramp geometry, actual travel-time assignment, cross-tile agreements and renderer integration are proposals. Meeting the [native acceptance contract](DynamicKit.md) requires removing the kit's remaining preset dependencies throughout Cruise, Flight, facility discovery and recovery paths. None of the measured variation exempts an individual component from that requirement.
