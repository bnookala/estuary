#!/usr/bin/env python3
"""Pack same-camera render pairs and optional assessments into one offline page."""
import argparse
import base64
import hashlib
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
SIDES = ("baseline", "candidate")


def pack(path):
    features = {f["id"]: f for f in json.loads((HERE / "features.json").read_text())}
    cards = json.loads(path.read_text())
    if not isinstance(cards, list) or not cards:
        raise ValueError("Expected at least one review pair")
    ids = set()
    digest = hashlib.sha256()
    # Sort by a hash for blind, balanced assignments that are stable when
    # regenerating the review with added assessments.
    order = sorted(range(len(cards)), key=lambda i: hashlib.sha256(str(cards[i]["id"]).encode()).digest())
    left = {idx: SIDES[rank % 2] for rank, idx in enumerate(order)}
    for i, c in enumerate(cards):
        key = str(c["id"])
        if not key or key in ids:
            raise ValueError(f"Missing or repeated ID {key!r}")
        ids.add(key)
        feature = features[c["feature"]]
        card = dict(id=key, title=c["title"], seed=c["seed"], feature=feature)
        if c.get("assessment"):
            a = c["assessment"]
            if a["preferred"] not in (*SIDES, "tie", "neither") or a["score"] not in range(1, 6):
                raise ValueError(f"Invalid assessment for {key}")
            card["assessment"] = a
        digest.update(json.dumps([key, c["feature"], c["seed"]]).encode())
        for side in SIDES:
            image = (path.parent / c[side]).read_bytes()
            if not image.startswith(b"\xff\xd8"):
                raise ValueError(f"{key} requires a JPEG for {side}")
            digest.update(hashlib.sha256(image).digest())
            card[side] = "data:image/jpeg;base64," + base64.b64encode(image).decode()
        card["left"] = left[i]
        digest.update(left[i].encode())
        c.clear()
        c.update(card)
    return dict(set=digest.hexdigest()[:20], cards=cards)


def template():
    # Embed the inspection controls in both live and portable reviews.
    return (HERE / "review.html").read_text().replace("{{INSPECT}}", (HERE / "inspection.js").read_text())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("manifest", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    payload = json.dumps(pack(args.manifest), separators=(",", ":")).replace("<", r"\u003c")
    page = template().replace("{{DATA}}", payload)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(page)


if __name__ == "__main__":
    main()
