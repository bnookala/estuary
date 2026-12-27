# Why a district looks built over generations

**First experiment — preserve the frontage.** A row of narrow shops can survive alongside a later apartment building on three joined plots. Give both the same building line. Let an old lane explain the turn in the block and keep its rear yards open. At cruise height, the shared rhythm of the roof ridges and the interruption by a larger building can distinguish a main street from its surroundings.

This is a research proposal. The experiments and thresholds below have yet to run.

## Where to change Estuary

The detailed settlements already record ownership history. `Settlements.subdivide` makes frontage cuts, sometimes joins two grants and rechecks their depth. `Parcel.breaks` and `PlanID.parents` retain the original divisions. `BuildingPlan.allocate` distributes extra floor area by demand. The cruise layer in `UrbanFabric.emit` instead divides each frontage into equally spaced slots with a nominal spacing of 21, 26, 40 or 61 metres. Variations in width and roof colour leave those centre spacings visible.

**Proposed common rule.** Generate a short ordered list of frontage widths per block side. Pick a dominant use, construction period and setback from the surrounding district. Sample runs of related buildings, then allow replacement of contiguous grants near high demand. Reserve the last corner before fitting the run. Keep the original cuts visible as shop bays or separate roof sections where appropriate. Save only the seed and parameters for distant blocks. Use the same cuts when the camera approaches.

## What the research supports

### Choose the lane after checking the lots

[Chen, Song and Ortner, Eurographics 2024, §4, Figs. 8–9 and limitations](https://sutd-cgl.github.io/supp/Publication/papers/2024-EG-UrbanModeling.pdf#page=7) alternate parcel splits with street access checks. They group inaccessible parcels, select straight or bent access along shared boundaries, and connect those segments to existing streets by weighted graph search. Their model assumes flat terrain and leaves road hierarchy and land use open.

In `UrbanFabric.emit`, test three alternatives for deep blocks before accepting the current cross-lane. Compare keeping rear gardens, adding a short shared lane and adding a through street. Count newly served doors per metre of pavement. Reject a candidate that crosses a creek, exceeds 7% road grade, enters a reserved airport area or bypasses a road tier. If no path works, retain the previous legal grants. This permits a lane to end at serviced properties.

### Measure how strongly neighbours resemble one another

[He and Aliaga, COHO, §§3.1–3.3, 4.1–4.4, Eqs. 3–4](https://arxiv.org/html/2407.11294v1#S4.SS2) represent blocks as a graph. Their context score compares average similarity among neighbours with the corresponding real community. Too much local uniformity and too much random variation yield opposite signs. The work uses 330 US cities and identifies limitations on concave blocks and buildings with interior holes.

[Fleischmann et al., pp. 15–18 and 21–22](https://arxiv.org/pdf/2104.14956#page=16) study Prague and Amsterdam. They derive spatial cells from footprints, summarize local distributions over three adjacency steps and classify neighbourhoods. These analytical cells are estimates of surroundings. They do not establish legal parcel boundaries.

For Estuary, measure frontage width, coverage, setbacks, aspect ratio, shared walls and height within one and three steps of each block. Compare each block to its neighbours across a residential street and separately across a railway or river. Let industry, water and steep changes interrupt the inheritance of local styles. This is a lightweight adaptation of the papers. Calibrate the target separately in each landscape.

### Fit building masses and roofs together

[Huang, Wang and Wang, BuildingWorld preprint, Fig. 3 and Building Models](https://arxiv.org/html/2511.06337v1#S3.SS2) describe roughly five million LoD2 buildings from 44 cities. Sources include predefined roof geometries, which can bias a roof-frequency survey. Their synthetic example uses a largely orthogonal street grid. Use their area and height breakdowns as a guide to measurement.

[Panangian and Bittner, RoofDiT preprint, §§3 and 6.2, Table 2](https://arxiv.org/html/2608.25652v1#S6.SS2) compare 2D roof graphs on residential footprints. Single-sample roof validity was 84.1% for the learned method and 100% for the straight skeleton baseline in that experiment. Predicting a plausible ridge pattern still leaves 3D elevations and construction to resolve.

Extend `UrbanFabric.installMeshes` with interchangeable roof sections. Try ridge-aligned attached rows, intersecting wings on detached houses, flat courtyard rings and industrial sheds with repeated northlights. Select a family by building use, span and local precedent. Keep eaves fixed across detail levels. Validate the complete footprint including tower podiums and the highest point including antennas.

### Tune and verify offline

[Vanegas et al., §§3–4.1.1](https://www.cs.purdue.edu/cgvlab/www/resources/papers/Vanegas-ACM_Trans_Graph-2012-Inverse_Design_of_Urban_Procedural_Models.pdf#page=4) search procedural parameters against measured output indicators. [Li et al., Building New York City with Agents preprint, §§3.2–3.3](https://arxiv.org/html/2612.07444v1#S3.SS2) pair geometric checks with visual review and reuse recurring architectural operations. Their task is reconstruction. For fictional scenery, fit parameter ranges offline and compile original, tested components into Swift. Keep network requests and learned inference outside cruise.

## Proposed acceptance test

1. Freeze streets, terrain and camera paths. Compare current placement, variable frontage only, then frontage plus related roof and height families. Test downtown, outer residential and freight districts across the nine metro profiles on three unseen seeds. Compare at 600 m, 2 km and 6 km.
2. Match real and generated samples by land use and distance from a job centre. Compare footprint area and height jointly, median and interquartile range of street setbacks, and differences in adjacent blocks’ coverage. Measure how often the same building spacing repeats along a street. Report each profile separately. Do not count missing reference heights as zero.
3. Reject new overlapping lots, inaccessible doors, property outside a block or airport clearance violations. Seed each slot by world block, layer, side and slot before clipping to tile ownership. Compare sorted building identities and outlines with an independent, larger uncut survey. Replaying the same clipped tile alone can miss a seam defect.
4. As a starting budget, require a 10% reduction in median normalized distribution error and under 10% growth in 95th-percentile tile generation time and resident bytes against matched baselines. Inspect the worst regressions before accepting a gain.

**Source handling.** This review imports no imagery, meshes, code, checkpoints or training data. For future calibration, record each source’s coverage, capture year, inferred heights, attribution and permitted uses. Check the terms of underlying city data independently of any paper or model release. Keep measured summaries separate from the fictional geometry.
