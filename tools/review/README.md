# Reviewing a procedural world

Each entry in [features.json](features.json) asks one visual question. Give each comparison a primary feature. Choose the view that answers its question best, mark a tie for indistinguishable results, or reject both when both fail. Skip views that hide the feature. Use tags to describe visible evidence and identify the side and location in a note, for example “B has a short gap at the left end of the pier.” Keep human choices separate from the initial machine review.

## Live review on this Mac

Run these commands at the repository root with Python 3.10 or newer. The review server uses the standard library and binds only to the loopback interface.

```sh
python3 tools/review/compare.py .native/Before.app .native/After.app .native/comparison
python3 tools/review/live.py add .native/comparison/manifest.json --name "First comparison"
tools/review/open.command
```

Open [the latest round](http://127.0.0.1:8786/) or [its results](http://127.0.0.1:8786/report). Select an earlier round to resume it. Click A, B, tie or neither, then mark visible issues or type a note. Each edit saves directly. Check for **Saved to Estuary** before closing the browser. If the server is temporarily unavailable the page queues edits in browser storage and retries. Conflicting edits from another tab require a choice. Reset clears just that scene.

The Mac launcher starts a service for the current login. Run it again after logging back in. To stop the service run `launchctl remove local.estuary.review`. For a foreground session on another system use `python3 tools/review/live.py serve`. Keep the service local. There is one shared reviewer account per database.

### Inspect and mark an image

Use **Draw box** or **D**, then drag over a feature in A or B. In Split the box belongs to the image where the drag starts and stops at the divider. Select View A or View B to mark across the entire frame. Set the box to **Positive**, **Negative** or **Neutral** and add its own note. New boxes start neutral. Use Done to dismiss the editor or draw another box. The app can save these observations without an overall preference.

Click a box to edit it. Drag its centre to move it, use a corner to resize it, or choose Delete. Select any numbered entry below the image to centre that feature and switch to its view. Hide boxes clears the overlays temporarily. The Results page shows a crop for each annotation and links to this same location.

Zoom with the wheel, pinch, double-click or the + and − buttons. Both images share a magnification up to 12×. Drag to pan, move the divider to compare the same spot, and click the zoom percentage or press 0 to refit. These controls also work inside Enlarge.

Each vote can include up to 64 `boxes`. Each has a `view` of A or B, a `sentiment`, a `note`, and a normalized `rect` array in left, top, width, height order. Positions are measured from the full image’s top left. The vote’s `left` field identifies the build shown in A. Imports check the image set and A/B assignment. Boxes persist in the live store and portable exports, including box-only reviews. Negative boxes raise the replay priority of that camera.

### Put the feedback to work

```sh
python3 tools/review/live.py status
python3 tools/review/compare.py .native/After.app .native/Next.app .native/next-review --feedback
python3 tools/review/live.py add .native/next-review/manifest.json --name "Second comparison"
```

The local database, content-addressed images and `next-sites.json` replay queue live in the ignored `.native/reviews/` folder. Back up that folder before clearing build products. The newest review per camera and seed supersedes older entries. Rejected pairs and regressions receive higher priority. Tags and comments increase priority. `--limit 6` replays just the first six cameras. The new manifest excludes private notes. The queue changes immediately. Rebuilding scenery and evaluating code changes remain separate steps.

To bring over an offline export, add `--feedback path/to/Estuary-feedback.json` to `live.py add` for its original manifest. Set identity, seed, feature and A/B assignment must match. Reimporting preserves newer edits and resets. Custom manifests need a complete `camera` to enter the replay queue. Use a unique scene and camera ID per site. Run the isolated API tests with `python3 -m unittest discover -s tools/review`.

### Keeping a ground study separate

For a surface study, use the same generator revision, seed, buildings, camera and clock on both sides. Render the trial surfaces in a separate build. Use the `groundstudy` feature and a new scene ID for each pair. Record the full capture poses in a local companion file. Omit `camera` from the manifest sent to `live.py add` and use IDs absent from `sites.json`. The service then saves preferences and boxes under their own set without adding the study to the replay queue. Check that the registered set has no sites before starting the review. Register the regular comparison last to keep it as the default page.

Inspect the narrow gap from a wall to its sidewalk, the space shared by two rear elevations and a vacant parcel enclosed by roads as separate cases. Include a mixed residential edge to see where a garden should survive. Check whether each path reaches a sidewalk and whether the planting beds actually surround the trees.

### Reviewing ground in the generator

Use the `ground` feature for regular comparisons. Include the camera in the manifest and keep its ID equal to the scene ID. When revisiting an experimental pose, render the baseline again from the most recently accepted generator. Its building footprints and curbs may have changed since the study. Verify that the box coordinates and A/B side belong to the same round before interpreting a comment.

The live report counts saved votes. An evaluator's initial assessment is independent of that count. A round with zero saved decisions contributes no preferences. The replay queue only includes cameras with saved feedback.

### Judging buildings at neighborhood scale

Use `architecture` for a low oblique view that shows both the entrance and at least one neighboring property. Render the actual street with `--inspect`. A stand-alone model preview cannot show whether the canopy clears the walk or the roof fits the street. Frame the same site from farther back when the question concerns building height or block coverage.

When a model update and new landscaping arrive together, use the same model build on both sides of some `ground` comparisons. This isolates the path, planting or curb changes. Keep a record of the baseline and candidate builds for each pair. Use the prior release for comparisons that ask about the full change.

## How to sample

- Match the seed, world coordinates, camera pose, lighting, viewport and elapsed animation time across builds. Record build IDs and vary which side shows each build. A change that moves a feature out of frame merits a wider matched pair.
- Include a close approach and a broad context view. Pair dense centers with outer neighborhoods, urban bays with wild shores, and major channels with small tributaries. Include inland lakes as a control for ocean beaches. Check crossings from a low oblique angle.
- Use a continuous pass for popping or flicker. A still can reveal a spatial seam. Validate navigable connections, clearance and grade limits separately in the engine.
- Select some seeds before viewing any output. Log missing features and failures as well as attractive sites. Hold back fresh seeds to check whether improvements generalize.
- Summarize choices per feature and distinct world. Report ties, rejected pairs and skips separately. Several nearby frames of the same scene count as one site. Inspect disagreements before changing generator parameters.

## Summarize offline feedback

Run `python3 tools/review/summarize.py Estuary-feedback-*.json` from the repository root, passing the latest export from each reviewer. Each image set is reported separately. Identical exports count once. The files carry no reviewer identity, so two identical responses cannot be distinguished from duplicate downloads.

The report shows choices by feature and seed. Each seed contributes once to the world totals. A split across views or reviewers counts as mixed. The tie count records explicit ties. Drafts and skips are unavailable in exported files. More views of one seed add detail without increasing the number of independent worlds.

## Reproduce a review

Build two separate app bundles that support `--inspect`. The native camera player reads world-space positions, altitude in metres, clockwise yaw and downward tilt in radians, vertical field of view in degrees and elapsed seconds. The [site list](sites.json) contains no scene geometry. Use a new output directory for each experiment.

```sh
python3 tools/review/compare.py .native/Before.app .native/After.app .native/review-01
open .native/review-01/review.html
```

To compare existing JPEGs, write a JSON array with one item per question. The `baseline` and `candidate` filenames are relative to the manifest. Assign a fresh ID for each pair. The optional `assessment` records an independent first look. Rate the candidate from 1 (implausible) to 5 (convincing), use tags from [features.json](features.json) and set `preferred` to `baseline`, `candidate`, `tie` or `neither`.

```json
[
  {
    "id": "pier-east",
    "seed": 3355866405,
    "feature": "waterfront",
    "title": "Waterfront access",
    "baseline": "before/pier.jpg",
    "candidate": "after/pier.jpg"
  }
]
```

Run `python3 tools/review/build.py manifest.json review.html`. The page embeds all images and works offline. A vote reveals the versions and any prior assessment. Export the JSON before closing the file, especially when local storage is disabled. Import a previous export to continue on the same image set. This standalone file stores answers in the browser. Use the live app for automatic submission.

The first field study used revision `942f995` with only the camera reader backported, and a later native engine with drainage, waterfronts and the street graph. The 18 views cover 13 feature categories across seven seeds. These are deliberately selected inspection sites, so preference counts describe these pairs only. Use the randomized world sweep to evaluate plans, grade compliance and street reachability.
