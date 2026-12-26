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
