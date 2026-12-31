"""Prepare or publish the revised Round 6. Camera data never enters the build."""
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


def groups():
    extra = json.loads((here / "Round06Details.json").read_text())
    for name, suffix in prior.items():
        rows = json.loads((here / f"Round06{suffix}.json").read_text())
        if name == "terminal":
            for row, title in zip(rows, headings, strict=True):
                row["title"] = title
        extra[name] = rows
    return extra


def prepare(root, previous=None):
    for name, rows in groups().items():
        folder = root / name
        folder.mkdir(parents=True, exist_ok=True)
        for key in ["manifest", "round"]:
            (folder / f"{key}.json").write_text(json.dumps(rows, indent=2) + "\n")
        if previous and name in prior:
            old = json.loads((previous / name / "manifest.json").read_text())
            (folder / "before").mkdir(exist_ok=True)
            for a, b in zip(old, rows, strict=True):
                assert a["camera"] == b["camera"] and a["seed"] == b["seed"]
                shutil.copyfile(previous / name / a["candidate"], folder / b["baseline"])


def check(root, previous=None):
    ids = set()
    identical = []
    for group, rows in groups().items():
        folder = root / group
        assert rows == json.loads((folder / "manifest.json").read_text())
        for row in rows:
            key = row["id"]
            assert key not in ids and row["camera"]["id"] == key
            ids.add(key)
            left, right = (folder / row[side] for side in ["baseline", "candidate"])
            if previous and group in prior:
                assert left.read_bytes() == (previous / group / row["candidate"]).read_bytes(), key
            for f in (left, right):
                with Image.open(f) as im:
                    assert im.size == (1920, 1080)
                    im.verify()
            if left.read_bytes() == right.read_bytes():
                identical.append(key)
    print(len(ids), "matched pairs. Identical images", identical)


def publish(root, previous=None):
    check(root, previous)
    for group, label, _ in reversed(gallery.REVISION):
        path = root / group
        name = "Highways · Revised 6 · " + label
        urls = subprocess.check_output([sys.executable, "-B", here / "review.py",
                                        path / "manifest.json", "--name", name])
        (path / "url.txt").write_bytes(urls)
        print(label, urls.decode().splitlines()[0], flush=True)
    gallery.gallery(root)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["prepare", "check", "publish"])
    parser.add_argument("root", type=Path)
    parser.add_argument("--previous", type=Path)
    args = parser.parse_args()
    {"prepare": prepare, "check": check, "publish": publish}[args.action](args.root, args.previous)
