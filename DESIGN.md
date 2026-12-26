# Reading the city from an aircraft

A descent should answer the same question at several scales. Why did people build here?

## From the references to the placement rules

These are observations from selected scenes, creator project pages and descriptions. All geometry in Estuary is original.

| Reference | What to look for | Estuary rule |
| --- | --- | --- |
| [two dollars twenty, A Huge City Needs a Huge Rail Network](https://www.youtube.com/watch?v=fRv4CicIz0Y&t=2167s) | A long, protected track alignment holds its own beside local streets and roofs. | Reserve a continuous east-bank strip before subdividing parcels. Carry tracks above cross streets. Repeat the same alignment for trains, platforms, gantries and access lots. |
| [imperatur, Dream City](https://www.youtube.com/watch?v=HZVg70xczm4&t=387s) | Circular tanks, treatment works and the service areas between them make the industrial shoreline legible from high up. | Group tanks, sheds and loading aprons near freight infrastructure. Preserve working space between buildings. |
| [Sunny Scunny touring Emeralis’s Twin Peaks airport](https://www.youtube.com/watch?v=x-lHb35Q1-E&t=1037s) | Painted operating areas and perimeter circulation explain how the facility works. | Use markings to tell apart parking, loading, crossing and through movement. Apply that lesson to the port and stations. |
| [SkilzBuildz, Dewy del Mar](https://www.youtube.com/watch?v=D4Ea4cr0YhA&t=2760s) | Even the narrow edge between a street and water has entries, setbacks and public space. | A bank road, planted strip, benches, promenade, berths and water share one shoreline. Keep the other bank available for cargo handling. |
| [SkilzBuildz’s other projects](https://www.youtube.com/@SkilzBuildz) and [the colleges of Aethelburg](https://www.youtube.com/watch?v=DfeE5n-n7p8) | The identity of a district can survive changes in individual buildings and rooflines. | Pick a material family at the neighbourhood scale, then compose individual podiums, upper storeys, roof forms, service equipment and entries. |
| [City Planner Plays, Magnolia County](https://www.youtube.com/watch?v=e1d2Bb9sAWA&t=2268s) and [New Banff](https://www.youtube.com/watch?v=TtySPvmfiBE) | Rural transitions read through changes in plot size, tree cover, access and the pattern of planted rows. | Expand the outer survey intervals. Mix woodland and fields. Anchor country lanes to farm gates and return them through clusters of homes. |

## Continuity

The plan exists before any frame is drawn. Each block contributes its perimeter to a shared graph. At a long block, a side is split where the neighbouring street meets it. That makes a T-junction routable. Bridges join existing river road nodes. Country lanes leave and rejoin the survey grid. Every housing parcel records its front street. The renderer, traffic sampler and exchange files consume that same plan.

The camera uses the distance to each object's horizontal centre and upper extent. The following thresholds are additive. The viewer refreshes the visible set after a small move to avoid uploading every static instance on every frame.

| Range | Representation |
| --- | --- |
| Entire region | Floodplain, ridges, river, streets, principal masses and roof shapes, major vegetation, bridges and rail decks |
| Within about 2,050 m | Additional canopy, docks, driveways, cladding fins, plant equipment, yards and container stacks |
| Within about 720 m | Entrances, balconies, parking, crossings, furniture, lighting and rail equipment |
| Within about 225 m | Higher-detail crowns, planters, bins, shopfront trim and other small geometry |

Walkers and vehicles have their own distance culling. Façades filter window patterns with distance. A wide shadow map establishes the city silhouette, and a moving higher-resolution one supplies nearby shadows. A reflected camera supplies the river image. Change the seed with the viewer open and return to 1847 to check that addresses and rooflines repeat.

## Marine motion

A terminal owns a straight line inset from the narrowest bank along its frontage. Both the apron and the ship sample that line. Each berth has a separate use. The freight reach has lifting gantries above six container holds. The lower harbour has coach bays, parking and two passenger halls. The ferry lands at a pair of sheltered slips near the centre.

The artist-facing boat meshes have their waterline at local height zero. The viewer rotates each hull about its centre. A moored ship contributes to both shadow maps. The container colour and stack heights come from a private random stream. Water traffic uses elapsed time to compute a position, tangent and speed. A moving vessel produces a speed-dependent wake. The ferry reverses thrust at a stop and keeps its heading, as a double-ended boat would. The two downstream bridges have lift towers to suggest how the freighter arrived. Neither the ships nor the bridges move during a port call.

The clearance test projects oriented hull envelopes onto both sets of axes. It samples 13 vessel positions every two seconds for eight minutes per world, across 50 seeds. It checks the interpolated banks, the berth edges, bridge setbacks and a conservative strip reserved for marina fingers. This is regression coverage. It cannot guarantee collision avoidance for every possible seed, camera position or instant.

## From the atlas to world generation

The [landscape study](research/Landscapes.md) and [district study](research/Layouts.md) share geography identifiers. The [atlas](Atlas.html) uses them to link sites and layouts. A candidate goes through two stages in [siting.mjs](src/siting.mjs). A catalogue query lists plausible matches for a landform or condition. A proposed site then needs a compatible base, an access path, stable dry ground and the family’s anchor. Exclusions win, even at a rail crossing. For example, a surveyed district could be tested with the following inputs.

```js
testSite(terrain, layouts, {
  family: 'survey_grid', base: 'plains', layers: ['snow'],
  accessible: true, tags: ['stable_dry_ground', 'rail_crossing']
})
```

The inputs represent evidence that a future terrain and transport planner must supply. A positive result is a candidate for layout-specific checks. The test defers missing evidence and rejects excluded land. Use the same site IDs and survey lines for a winter replay. Change snow, cover and activity without rerolling the settlement.
