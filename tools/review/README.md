# Reviewing a procedural world

Each entry in [features.json](features.json) asks one visual question. Give each comparison a primary feature. Choose the view that answers its question best, mark a tie for indistinguishable results, or reject both when both fail. Skip views that hide the feature. Use tags to describe visible evidence and identify the side and location in a note, for example “B has a short gap at the left end of the pier.” Keep human choices separate from the initial machine review.

## How to sample

- Match the seed, world coordinates, camera pose, lighting, viewport and elapsed animation time across builds. Record build IDs and vary which side shows each build. A change that moves a feature out of frame merits a wider matched pair.
- Include a close approach and a broad context view. Pair dense centers with outer neighborhoods, urban bays with wild shores, and major channels with small tributaries. Include inland lakes as a control for ocean beaches. Check crossings from a low oblique angle.
- Use a continuous pass for popping or flicker. A still can reveal a spatial seam. Validate navigable connections, clearance and grade limits separately in the engine.
- Select some seeds before viewing any output. Log missing features and failures as well as attractive sites. Hold back fresh seeds to check whether improvements generalize.
- Summarize choices per feature and distinct world. Report ties, rejected pairs and skips separately. Several nearby frames of the same scene count as one site. Inspect disagreements before changing generator parameters.

## Summarize human feedback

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

Run `python3 tools/review/build.py manifest.json review.html`. The page embeds all images and works offline. A vote reveals the versions and any prior assessment. Export the JSON before closing the file, especially when local storage is disabled. Import a previous export to continue on the same image set. Review sessions never send choices or change the generator automatically.

The first field study used revision `942f995` with only the camera reader backported, and a later native engine with drainage, waterfronts and the street graph. The 18 views cover 13 feature categories across seven seeds. These are deliberately selected inspection sites, so preference counts describe these pairs only. Use the randomized world sweep to evaluate plans, grade compliance and street reachability.
