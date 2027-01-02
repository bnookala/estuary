"""Prepare or publish the revised Round 6 and Round 7. Camera data never enters the build."""
from pathlib import Path
import argparse
import json
import shutil
import subprocess
import sys

from PIL import Image
import gallery

here = Path(__file__).resolve().parent
prior = {".": "", "terminal": "Terminals", "harbour": "Ports", "railway": "Stations",
         "field": "Airports", "follow": "Further", "ends": "Approaches"}
headings = ["Main terminal and remote gates", "Four separate entrances", "Three public halls",
            "Gate groups at a regional field", "The midfield apron and outer concourses",
            "Passenger bridges and terminal roofs", "Check-in roads on a single runway field",
            "Three runways and two concourse groups"]


# A previous silhouette can disappear when its site is reallocated.
# Captions can change, camera poses stay in the original manifests.
framing = {
    "gates": ["The broad apron and neighbouring concourses", "The crescent frontage",
              "Connection to the boarding hall", "Gates at the concourse tip",
              "The aircraft crossing", "Two neighbouring gate groups"],
    "dayout": ["The original fairground block", "The original zoo block", "The original racecourse entrance",
               "Woodland paths and trailhead", "Tent pitches around the walking loop"],
    "shore": ["The ferry approach and public street", "A working pier and the public walk", "The walk at the old wharf"],
}
new_titles = {"transfer": "The original waste transfer block", "light-rail": "Transit at the neighbourhood stop",
              "light-depot": "The original maintenance site", "drum": "Development at an angled corner"}


def groups(seventh=False):
    extra = json.loads((here / "Round06Details.json").read_text())
    for name, suffix in prior.items():
        rows = json.loads((here / f"Round06{suffix}.json").read_text())
        if name == "terminal":
            for row, title in zip(rows, headings, strict=True):
                row["title"] = title
        extra[name] = rows
    if seventh:
        extra["visits"] = json.loads((here / "Round07Visits.json").read_text())
        for group, titles in framing.items():
            for row, title in zip(extra[group], titles, strict=True):
                row["title"] = title
        for group in ("streets", "travel"):
            for row in extra[group]:
                for label, title in new_titles.items():
                    if row["id"].startswith(f"visit-{label}-"):
                        row["title"] = title
    return extra


def prepare(root, previous=None, seventh=False):
    for name, rows in groups(seventh).items():
        folder = root / name
        folder.mkdir(parents=True, exist_ok=True)
        for key in ["manifest", "round"]:
            (folder / f"{key}.json").write_text(json.dumps(rows, indent=2) + "\n")
        if previous and name != "visits" and (seventh or name in prior):
            old = json.loads((previous / name / "manifest.json").read_text())
            (folder / "before").mkdir(exist_ok=True)
            for a, b in zip(old, rows, strict=True):
                assert all(a[key] == b[key] for key in ("camera", "seed", "id"))
                shutil.copyfile(previous / name / a["candidate"], folder / b["baseline"])


def check_captures(folder, rows, side):
    # capture.py records the camera list passed to each native run.
    # A single renderer process may also have captured other groups.
    for seed in {r["seed"] for r in rows}:
        expected = [r["camera"] for r in rows if r["seed"] == seed]
        actual = json.loads((folder / side / f"{seed}.json").read_text())
        if expected != actual:
            raise ValueError(f"Camera mismatch in {folder.name}/{side} for region {seed}")


def check(root, previous=None, seventh=False):
    ids = set()
    identical = []
    for group, rows in groups(seventh).items():
        folder = root / group
        assert rows == json.loads((folder / "manifest.json").read_text())
        if seventh:
            check_captures(folder, rows, "after")
            if not previous or group == "visits":
                check_captures(folder, rows, "before")
        for row in rows:
            key = row["id"]
            assert key not in ids and row["camera"]["id"] == key
            ids.add(key)
            left, right = (folder / row[side] for side in ["baseline", "candidate"])
            if previous and group != "visits" and (seventh or group in prior):
                assert left.read_bytes() == (previous / group / row["candidate"]).read_bytes(), key
            for f in (left, right):
                with Image.open(f) as im:
                    assert im.size == (1920, 1080)
                    im.verify()
            if left.read_bytes() == right.read_bytes():
                identical.append(key)
    print(len(ids), "matched pairs. Identical images", identical)


def publish(root, previous=None, seventh=False):
    check(root, previous, seventh)
    for group, label, _ in reversed(gallery.SEVEN if seventh else gallery.REVISION):
        path = root / group
        name = ("Highways · Round 7 · " if seventh else "Highways · Revised 6 · ") + label
        urls = subprocess.check_output([sys.executable, "-B", here / "review.py",
                                        path / "manifest.json", "--name", name])
        (path / "url.txt").write_bytes(urls)
        print(label, urls.decode().splitlines()[0], flush=True)
    flagged = set()
    if seventh:
        for f in root.parent.glob("feedback-*.json"):
            for vote in json.loads(f.read_text())["votes"]:
                if vote.get("note") or vote.get("boxes"):
                    flagged.add(vote["id"])
    gallery.gallery(root, seventh=seventh, flagged=flagged)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["prepare", "check", "publish"])
    parser.add_argument("root", type=Path)
    parser.add_argument("--previous", type=Path)
    parser.add_argument("--seventh", action="store_true", help="Compare every revised Round 6 camera with Round 7")
    args = parser.parse_args()
    {"prepare": prepare, "check": check, "publish": publish}[args.action](args.root, args.previous, args.seventh)
