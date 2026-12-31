# Native layout trials

**[Round 07 · Streets, terminals and waterfront access](Round07.md)** revisits all 95 revised Round 6 cameras and adds nine separate comparisons at relocated sites and tram stops.

**[Round 06 revised · City life, transport and recreation](Round06Revised.md)** revisits the 63 cameras with new parcel, streetscape, airport and public-space rules. Additional close-ups have separate ballots.

**[Round 06 · Airports, ports and train stations](Round06.md)** preserves all 39 Round 5 cameras and adds eight variations for each of the three facilities. The new gallery links every pair to its live annotations.

**[Round 05 · District approaches and moving highway traffic](Round05.md)** retains the 36 existing cameras and adds three district inspections. It tests redesigned terminal curbs, port loading courts, station frontage and scheduled flows across ramps.

**[Round 04 · Terminal buildings and highway access](Round04.md)** retains the original 18 and seven additional cameras. Eleven airport comparisons show satellite concourses, independent curb loops, apron layouts and the airport junction.

**[Round 03 · Review the same 18 views and seven new locations](Round03.md)** covers variable airport areas, street frontage, rail yards and urban highway connections.

**[Round 02 · Review changes from the original cameras](Round02.md)** covers the second Mac build, the decisions behind it and the remaining gaps.

## Round 01

[Open the 18 comparisons on this Mac](http://127.0.0.1:8794/?round=8bb600c204d654cb6c9b) · [See saved marks](http://127.0.0.1:8794/report?round=8bb600c204d654cb6c9b) · [Inspection cameras](Round01.json)

**A shows EstuaryKit at `b51a4be`. B shows a separate experimental build of the same revision.** Both use the native Mac Cruise renderer. Each pair shares a world seed, position, direction, field of view, time of day and capture time of 90 seconds. The cameras were chosen after surveying generated sites. They are never inputs to the network search.

This is a joint layout comparison. Streets, development, rail and even the banks of a river can change in the same image. It cannot isolate how much of any difference comes from the highway alone.

## Review a detail

Drag the divider or switch to Before or After. Press **D** or select **Draw box**, then drag on one image. Choose **Positive**, **Negative** or **Neutral** and leave a note. Mark several details, including features in A that B should keep. Voting for a whole scene is optional. Wait for **Saved to Estuary**. The standard [world review controls](../../../tools/review/README.md) use a separate local database for this trial.

| Scenes | What to look for |
| --- | --- |
| 1–6 | Trace a turn from exit to merge. Check whether the space taken by the junction and the connections to local streets make sense. |
| 7–9 | Follow streets over the recessed section and look along the raised approach towards the towers. Check for lost access or an awkward change in height. |
| 10–12 | Compare the river bend, bridge approaches and playing fields. A larger or smaller protected town footprint can change how the water generator routes a channel. |
| 13–14 | Trace the urban rail alignments and access to the station. |
| 15–17 | Compare apron use, concourses and the public entrance. Look for the architectural and landscape details that disappeared as the airport changed. |
| 18 | Compare the original pier with the working quay. Check the shoreline, truck approach and amount of open ground behind it. |

## What the Round 01 renderer ran

[stage.py](stage.py) stages a pinned Git archive under `.native/trial/experiment`. It changes only that staged copy, including the shader. The normal terrain, water, buildings, neighbourhoods, roads, civic sites, rail, planting, vehicles and scenery still participate in the bake. No changes to the shipping source tree, package API or existing review service are needed.

* **Towns and streets.** Population and relief control developed extents. Surveyed slopes, local jobs, density and corridor influence affect block dimensions, form and direction. The trial replaces the town street fit lookup and the default Pasture result. Streets can cross beneath a raised highway. Nearby building plots receive setbacks.
* **Highways.** [TrialPlan](TrialPlan.swift) gathers possible endpoints from business districts, towns, airport access, port gates, goods stations and regional approaches. It ranks trips and searches across terrain, accounting for bends, grades, water, jobs, existing tracks and protected land. A viable bid can add a crossing corridor. Nearby demand and available space determine which local exits fit. Some tiles receive no highway.
* **Structures.** [TrialTransfer](TrialTransfer.swift) fits up to eight directional ramps to the two road alignments and profiles each over the previous decks. The other native choices are compact and ordinary diamonds. [TrialCut](TrialCut.swift) looks for a dry, straight stretch clear of junctions and regional crossings. It lowers the centre by 8.45 m, tapers both ends, masks terrain in the shader and places retaining walls. [TrialRoad](TrialRoad.swift) emits decks, supports, signs, markings, barriers and vehicles.
* **Rail and the shore.** The metro search uses hub bearings and demand to choose line directions, spacing and extent. [TrialPort](TrialPort.swift) surveys the coast for a dry truck entrance, usable water and uninterrupted frontage, then places cargo facilities. The first build tried to join the nearest generated street after siting each ramp. [Round 02](TrialAccess.swift) changes this order.
* **Dry airports.** [TrialAir](TrialAir.swift) scores runway positions against natural ground within the airport reservation. It sizes strips, taxiway exits, aprons, concourses, gates, support areas and landside roads from available room and demand.

### Observations and limits

The initial run produced **85 matched 1920 × 1080 pairs** across five seeds on an M3 Max. We checked matching camera records, JPEG integrity and distinct before/after bytes. The review contains 18 selected pairs. All 36 served images matched the original JPEGs. A second run of the six selected candidate views for seeds 129 and 216 reproduced every byte. These are observations from this machine.

| Seed | Cruise tile | Mainline lengths in km | Ramp paths | Metro lines | Trial port | Airport |
| --- | --- | --- | ---: | ---: | --- | --- |
| 216 | 1, 0 | 13.60 and 10.91 | 32 | 2 | No | Yes |
| 65 | 0, 0 | 12.97 and 19.45 | 36 | 2 | Yes | Yes |
| 86 | 0, 1 | 10.57 and 15.46 | 28 | 2 | No | Yes |
| 129 | 0, 1 | 10.09 | 12 | 2 | Yes | Yes |
| 3 | −1, 1 | 12.14 | 16 | 2 | No | No |

These are the five subject tiles. Neighbouring tiles also loaded. Lengths count each centreline once. Ramp counts describe drawn geometry. No complete trips were tested.

**The [no-preset requirement](../DynamicKit.md) remains a release blocker.** The trial computes routes and layouts from the site but still inherits airport pad dimensions and orientation, town metadata, regional rail and station conventions, and parts of the existing street and wharf generators. The new airport construction still favours parallel piers. Reclaimed airports, host operations, reference paths and distant Flight scenery have no equivalent replacement here. The [schematic study](../Planner.md) tests a broader range of networks and [63 interchange types](../Movements.html). Only the three choices described above have native geometry in this round.

The solve is bounded to a Cruise tile, with up to two mainlines and one cut. Continuous intercity routing across tiles remains open. Highway vehicles and trial aircraft are posed, with left-hand road traffic as in this kit. The new junctions do not yet publish lane transitions, queues, route choices or reservations. Street joins, ramp clearances, subsurface water, excavation, tower and pier conflicts, taxi operations and performance on devices need independent checks. Existing validation of the surrounding scene cannot certify those additions.

## Replay and refine

From this worktree's root, use a Mac with Swift, Metal, Python 3 and Pillow. The baseline revision must be available locally. To rebuild both apps, replay the 18 camera pairs and start or reopen the local reviewer, run the following.

```sh
research/Highways/Trial/replay.sh 01
research/Highways/Trial/open.command
```

Use `replay.sh 01` to replay the original comparison. Use `replay.sh 02` to compare the archived first and second generators. Use `replay.sh 03` for the archived second and third generators with the supplemental cameras. Use `replay.sh 04` for the archived third and fourth generators. The default `replay.sh 05` compares the fourth trial with the current code, including the further views and separate airport and district inspections. The first round reused the existing release app built from the matching baseline. The replay script rebuilds that app. Renders and logs stay in `.native/trial/`. The original local round also has a portable `.native/trial/review.html` that saves in the browser. When using that file, export feedback from the page and register the same manifest with `review.py --feedback FILE`. Live annotations need no manual export.

The launcher binds to loopback on port 8794 for this login. Use `launchctl remove local.estuary.highway-review` to stop it. Running `open.command` again restores the service. The SQLite database, original images and a queue of marked sites live in `.native/highways/reviews/`. Keep that directory when archiving or removing this worktree.

After reviewing, read the saved details, change the responsible generation rule and build the revised app. Then compare the previous B images with new captures at the same cameras.

```sh
trial=research/Highways/Trial
round=8bb600c204d654cb6c9b
python3 -B "$trial/review.py" --export --round "$round"
# Make the reviewed changes to the trial sources before rebuilding.
bash "$trial/build.sh"
python3 -B "$trial/refine.py" "$round" --app .native/trial/after.app --name "Highways · Layout trial 02"
```

[refine.py](refine.py) uses the latest reviewed version of each site. It includes standalone annotations, prioritizes negative marks, keeps the old feedback with its original pixels and gives the new round an empty ballot. The source round and its images remain available. Revisit positive examples as well as objections, then check fresh seeds before accepting a change.

For an isolated test of the review loop run `python3 -B research/Highways/Trial/test_review.py`. The schematic checks are `node research/Highways/check-movements.mjs` and `node research/Highways/check-regions.mjs`.
