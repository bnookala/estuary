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
    cli.add_argument("--sites", type=Path, default=HERE / "sites.json")
    args = cli.parse_args()
    builds = {"baseline": args.baseline, "candidate": args.candidate}
    folder = args.folder.resolve()
    folder.mkdir(parents=True)
    cards = json.loads(args.sites.read_text())
    for seed in sorted({c["seed"] for c in cards}):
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
