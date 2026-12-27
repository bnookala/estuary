#!/usr/bin/env python3
"""Replay the same 18 native cameras on two Mac builds and package a blind review."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("baseline", type=Path, help="Baseline .app supporting --inspect")
    cli.add_argument("candidate", type=Path, help="Candidate .app supporting --inspect")
    cli.add_argument("folder", type=Path, help="New folder for cameras, frames and review.html")
    source = cli.add_mutually_exclusive_group()
    source.add_argument("--sites", type=Path, default=HERE / "sites.json")
    source.add_argument("--feedback", action="store_true", help="Use the live priority queue")
    cli.add_argument("--limit", type=int, help="Compare only the first N sites")
    args = cli.parse_args()
    builds = {"baseline": args.baseline, "candidate": args.candidate}
    folder = args.folder.resolve()
    path = HERE.parents[1] / ".native/reviews/next-sites.json" if args.feedback else args.sites
    if not path.exists():
        cli.error(f"Missing camera list {path}")
    cards = json.loads(path.read_text())[:args.limit]
    if not cards or (args.limit is not None and args.limit < 1):
        cli.error("No cameras to compare")
    used = set()
    for c in cards:
        # Captures from different worlds often both start at Flight-0000.
        # Disambiguate before rendering so a second seed never overwrites
        # an existing pair. Preserve stable scene IDs for later rounds.
        key, filename = c["id"], c["camera"]["id"]
        if key in used or filename in used:
            key = f"{key}-{c['seed']}"
            if key in used:
                cli.error("Repeated camera in the same world")
            c["camera"]["id"] = c["id"] = key
        used.update((c["id"], c["camera"]["id"]))
        # Do not include reviewers' private notes in a shared build.
        c.pop("review", None)
    folder.mkdir(parents=True)
    for seed in dict.fromkeys(c["seed"] for c in cards):
        subset = [card for card in cards if card["seed"] == seed]
        path = folder / f"{seed}.json"
        path.write_text(json.dumps([c["camera"] for c in subset], indent=2))
        for name, app in builds.items():
            exe = app.resolve() / "Contents/MacOS/Estuary"
            subprocess.run([exe, "--inspect", folder / name], check=True,
                           env={**os.environ, "ESTUARY_SEED": str(seed), "ESTUARY_CAMERAS": str(path)})
            for c in subset:
                c[name] = f"{name}/{c['camera']['id']}.jpg"
    manifest = folder / "manifest.json"
    manifest.write_text(json.dumps(cards, indent=2))
    subprocess.run([sys.executable, HERE / "build.py", manifest, folder / "review.html"], check=True)


if __name__ == "__main__":
    main()
