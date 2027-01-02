#!/usr/bin/env python3
"""Register matched 16:9 renders in a private copy of the Estuary review workflow.

    python3 research/Highways/Trial/review.py path/to/manifest.json
    python3 research/Highways/Trial/review.py --serve
    python3 research/Highways/Trial/review.py --export [--round ROUND_ID]

The last command prints the path to .native/highways/reviews/feedback-ROUND_ID.json
with human preferences, tags, notes and normalized annotation boxes. The most
recent round is the default. The replay queue lives alongside it in next-sites.json.
A always means Before (baseline), B means After (candidate).

The manifest is a list of {id, seed, title, feature, baseline, candidate, camera}.
Registration uses Pillow to verify image sizes and macOS sips for PNG inputs.
Both image paths are relative to the manifest. Include a camera for replay. The
portable review.html saves locally in the browser. Use --feedback to import
its export with the same manifest. The live version saves as you draw.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
from http.server import ThreadingHTTPServer

ROOT = Path(__file__).resolve().parents[3]
STORE = ROOT / ".native" / "highways" / "reviews"
PORT = 8794
sys.path.insert(0, str(ROOT / "tools" / "review"))
import build
import live


# Use ordinary Estuary features as well as these trial-specific questions.
FEATURES = {
    "corner": ("Unusual lots", "Does the round building fit the corner? Look for space between the facade, street and neighbouring buildings.",
               ["Uses the corner", "Good height", "Good silhouette", "Crowded", "Too tall", "Poor fit"]),
    "curb": ("Neighbourhood streets", "Check the planted frontages, parked cars, driveways and room for moving traffic.",
             ["Believable curb", "Planting works", "Clear entries", "Too many cars", "Blocked door", "Awkward spacing"]),
    "mobility": ("Walking and cycling", "Can you follow the route through the block and see how it reaches the crossing?",
                 ["Connected", "Good separation", "Clear crossing", "Too narrow", "Missing link", "Traffic conflict"]),
    "civic": ("Public buildings", "Do the entrance, outside space and building scale feel right for this street?",
              ["Clear entrance", "Good architecture", "Good scale", "Too imposing", "Undersized", "Wrong location"]),
    "serviceyard": ("City services", "Compare the loading space, access and neighbouring uses. What looks out of place?",
                    ["Right scale", "Good access", "Useful buffer", "Too much paving", "Tight turning", "Too close to homes"]),
    "leisure": ("Recreation", "Check how the paths, attractions and surrounding neighbourhood fit together.",
                ["Looks inviting", "Good paths", "Good scale", "Too regular", "Missing detail", "Wrong location"]),
    "reserve": ("Park and campground", "Follow the trail from the road into the landscape. How much woodland should stay untouched?",
                ["Natural setting", "Clear trails", "Good density", "Too developed", "Sparse trees", "Access problem"]),
    "pier": ("Waterfront", "How do the pier, buildings and boats meet the shoreline? Mark anything that looks disconnected.",
             ["Fits the shore", "Good detail", "Clear purpose", "Missing access", "Water conflict", "Too repetitive"]),
    "quay": ("Port access", "Follow a container from the crane to the gate. Can trucks reach the loading courts?",
             ["Good circulation", "Berths fit", "Room to load", "Blocked gate", "Wasted space", "Unclear route"]),
    "forecourt": ("Terminal access", "Can you tell the terminals apart and find the walking route from a coach or car?",
                  ["Distinct halls", "Clear crossings", "Easy transfer", "Repetitive", "Crowded curb", "Missing link"]),
    "campus": ("Terminal buildings", "Can you distinguish the public terminals from the satellite gate buildings? Trace the path from the road to the apron.",
               ["Clear entrances", "Good separation", "Space to taxi", "Crowded apron", "Repetitive", "Stranded gates"]),
    "fork": ("Airport entrance", "Follow the city approach into the airport. Where would a driver hesitate?",
             ["Readable split", "Good alignment", "Clear destinations", "Awkward turn", "Road overlap", "Weak connection"]),
    "service": ("Airfield services", "Compare the two sides of the strips. Can aircraft reach the hangars while trucks stay off the runways?",
                ["Useful apron", "Clear lanes", "Good separation", "Too much pavement", "Wasteful", "Missing access"]),
    "edge": ("Street frontage", "How does the density around the highway compare with the rest of this neighbourhood?",
             ["Good density", "Useful green space", "Believable edge", "Bare block", "Overbuilt", "Awkward lot"]),
    "works": ("Freight access", "Trace the access road past the warehouses into the yard. Where should industry give way to homes?",
              ["Useful industry", "Good street width", "Clear intersection", "Bad junction", "Exposed homes", "Empty parcels"]),
    "rerouted": ("Rerouted corridor", "Airport access changed where the roads meet. Which use of this location works better?",
                 ["Better route", "Useful blocks", "Fits the water", "Prefer old junction", "Lost access", "Wasted land"]),
    "blocks": ("Street frontage", "Which lots feel useful, and where would you build, plant trees or leave open space?",
               ["Useful mix", "Good density", "Room to play", "Still empty", "Crowded", "Missing access"]),
    "buffer": ("Living near a ramp", "What belongs between the ramps? Check the nearby homes and separation from traffic.",
               ["Good setback", "Useful space", "Trees help", "Too close", "Stranded building", "Dead space"]),
    "boulevard": ("Highway to boulevard", "Follow the river crossing into town. Can you see how the traffic would split and merge?",
                  ["Good transition", "Clear split", "Useful connection", "Abrupt end", "Too narrow", "Street conflict"]),
    "yard": ("Freight district", "Follow the switching tracks. Which buildings look like they belong near the railway?",
             ["Useful sidings", "Industry fits", "Good access", "Missing track", "Too isolated", "Still empty"]),
    "estate": ("Airport land", "How do the runways face the water? Look at the airport boundary and the blocks that meet it.",
               ["Better approach", "Good footprint", "City fits", "Wrong direction", "Wasted land", "Too tight"]),
    "transfer": ("Highway interchange", "How do the ramp lengths and the space left for the neighbourhood compare?",
                 ["Clearer split", "Better fit", "Awkward merge", "Excess pavement", "Crowded blocks", "Wrong scale"]),
    "access": ("Local access", "Where should drivers enter and leave here? Check the surrounding street connections and buildings.",
               ["Useful exit", "Grid fits", "Missing exit", "Poor landing", "Street conflict", "Wrong land use"]),
    "underpass": ("Recessed highway", "Look along the walls and across each bridge. How well do streets and buildings meet the cut?",
                  ["Clear crossing", "Good setback", "Green edge", "Wall across road", "Empty ground", "Abrupt transition"]),
    "station": ("Station district", "Does development gather around entrances, with room for trains, passengers and goods?",
                ["Good density", "Useful frontage", "Clear approach", "Still empty", "Too dense", "Blocked entrance"]),
    "airfield": ("Airport grounds", "Does the terminal feel active? Compare the gate layout, road access and use of open land.",
                 ["Lively terminal", "Useful space", "Good access", "Repetition", "Still empty", "Airside conflict"]),
    "industrial": ("Working waterfront", "Follow the truck approach. How well does the yard fit between the water and the neighbourhood?",
                   ["Direct haul road", "Useful buffer", "Right scale", "Housing conflict", "Dead space", "Poor access"]),
    "terminus": ("Highway approach", "Follow the mainline into the district. Is there a convincing transition to city streets?",
                 ["Natural transition", "Good crossing", "Abrupt end", "Lost street", "Building conflict", "Missing access"]),
    "regional": ("Regional layout", "Can you follow the connections between centres, the port and the airport?",
                 ["Clear hierarchy", "Natural growth", "Too sparse", "Too dense", "Isolated district", "Poor access"]),
    "highways": ("Highway corridor", "Does the route serve busy districts while keeping local streets connected?",
                 ["Good alignment", "Smooth curve", "Cuts through blocks", "Too wide", "Awkward bend", "Missing exit"]),
    "interchanges": ("Interchange", "Can you trace the exits and merges without losing the through lanes?",
                     ["Clear ramps", "Convincing scale", "Tight bend", "Short merge", "Confusing crossing", "Excess pavement"]),
    "port": ("Port", "Do the berths, storage areas, rail sidings and truck routes work together at this shoreline?",
             ["Usable frontage", "Freight access", "Room to turn", "Isolated yard", "Obstructed water", "Wrong scale"]),
    "streets": ("Street network", "Can you follow local streets to the major roads and across the corridor?",
                ["Clear hierarchy", "Connected blocks", "Unnatural grid", "Broken access", "Wrong scale", "Odd dead end"]),
    "traffic": ("Traffic", "Does traffic follow the lanes and fit the scale of the road?",
                ["Plausible spacing", "Clear flow", "Too empty", "Overcrowded", "Wrong lane", "Vehicle overlap"]),
}
standard_pack, standard_template = build.pack, build.template


def pack(path):
    from PIL import Image

    # Keep the ordinary packer and site IDs intact. Extend the feature set
    # here only, without editing tools/review or registering a world round.
    rows = json.loads(path.read_text())
    custom = {}
    with tempfile.TemporaryDirectory() as scratch:
        scratch = Path(scratch)
        for i, row in enumerate(rows):
            if row["feature"] in FEATURES:
                key = row["feature"]
                name, question, tags = FEATURES[key]
                custom[row["id"]] = dict(id=key, name=name, question=question, tags=tags)
                row["feature"] = "roads"
            dims = []
            for side in build.SIDES:
                image = (path.parent / row[side]).resolve()
                if image.suffix.lower() == ".png":
                    dest = scratch / f"{i}-{side}.jpg"
                    subprocess.run(["sips", "-s", "format", "jpeg", "-s", "formatOptions",
                                    "97", str(image), "--out", str(dest)], check=True, stdout=subprocess.DEVNULL)
                    image = dest
                row[side] = str(image)
                with Image.open(image) as frame:
                    dims.append(frame.size)
                    frame.verify()
            w, h = dims[0]
            if dims[1] != dims[0] or abs(9*w - 16*h) > 16:
                raise ValueError(f"{row['id']} requires matching 16:9 images for annotation, got {dims}")
        manifest = scratch / "pairs.json"
        manifest.write_text(json.dumps(rows))
        data = standard_pack(manifest)
    # A chronological review has a separate identity from a blind comparison,
    # even if someone later reuses the very same images for a blind round.
    for card in data["cards"]:
        card["left"] = "baseline"
        if card["id"] in custom:
            card["feature"] = custom[card["id"]]
    identity = ["before-after-v1", data["set"], [c["feature"]["id"] for c in data["cards"]]]
    data["set"] = hashlib.sha256(live.compact(identity).encode()).hexdigest()[:20]
    return data


def template():
    page = standard_template().replace("World review", "Highway review")
    for side, title in (("A", "Before"), ("B", "After")):
        page = page.replace(f'badge">{side}</span>', f'badge">{side} · {title}</span>')
        page = page.replace(f'View {side}</button>', f'{title}</button>')
        page = page.replace(f'data-vote="{side}">{side}', f'data-vote="{side}">{side} · {title}')
    return (page.replace("Vote to reveal the versions and first review. ", "")
            .replace("Vote to reveal the versions.", "Press D to mark a detail on either view.")
            .replace("+(i+1)+' · '+item.feature.name", "+(i+1)+' · '+item.title"))


def register(db, path, name, feedback=None):
    page = template()
    data = pack(path)
    payload = live.compact(data).replace("<", r"\u003c")
    (path.parent / "review.html").write_text(page.replace("{{DATA}}", payload))
    # Pass the identical labeled set into the shared store importer. The
    # importer replaces the embedded images with content-addressed URLs.
    try:
        build.pack = lambda _: data
        return db.add(path, name, feedback)
    finally:
        build.pack = standard_pack


def export(db, rid=None):
    state = db.state(rid)
    path = db.root / f"feedback-{state['set']}.json"
    with tempfile.NamedTemporaryFile("w", dir=db.root, delete=False) as out:
        json.dump(state, out, indent=2, ensure_ascii=False)
        out.write("\n")
    os.replace(out.name, path)
    return path


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("manifest", nargs="?", type=Path)
    cli.add_argument("--name", default="Highways · Layout trial 01")
    cli.add_argument("--feedback", type=Path)
    cli.add_argument("--serve", action="store_true")
    cli.add_argument("--export", action="store_true", help="Snapshot the saved votes, notes and boxes as JSON")
    cli.add_argument("--round", dest="rid", help="Export a specific round instead of the latest")
    args = cli.parse_args()
    if not args.manifest and not args.serve and not args.export:
        cli.error("Specify a manifest, --serve or --export")
    if args.rid and not args.export:
        cli.error("--round selects the round for --export")
    os.umask(0o077)
    build.template = template
    db = live.Reviews(STORE)
    url = f"http://127.0.0.1:{PORT}/"
    rid = None
    if args.manifest:
        rid = register(db, args.manifest, args.name, args.feedback)
        print(f"{url}?round={rid}\n{url}report?round={rid}", flush=True)
    if args.export:
        try:
            print(export(db, args.rid or rid), flush=True)
        except KeyError:
            cli.error("No matching highway round in this worktree")
    if args.serve:
        with ThreadingHTTPServer(("127.0.0.1", PORT), live.handler(db)) as server:
            print(url, flush=True)
            server.serve_forever()


if __name__ == "__main__":
    main()
