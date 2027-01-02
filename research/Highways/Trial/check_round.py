#!/usr/bin/env python3
"""Check that a follow-up compares new pixels with the actual reviewed images."""
from pathlib import Path
from PIL import Image
from collections import Counter
import argparse
import json


def check(previous, current):
    old = json.loads(previous.read_text())
    new = json.loads(current.read_text())
    assert old and [r["id"] for r in old] == [r["id"] for r in new], "Camera sequence changed"
    assert len(set(r["id"] for r in old)) == len(old), "Repeated scene"
    for a, b in zip(old, new):
        key = a["id"]
        assert a["seed"] == b["seed"] and a["camera"] == b["camera"], key
        assert b["camera"]["id"] == key
        original = (previous.parent / a["candidate"]).read_bytes()
        left = current.parent / b["baseline"]
        right = current.parent / b["candidate"]
        assert original == left.read_bytes(), f"{key} lost the prior candidate"
        assert left.parent.name == "before" and right.parent.name == "after"
        assert left.stem == right.stem == key
        with Image.open(left) as first, Image.open(right) as second:
            assert first.size == second.size and first.size[0]*9 == first.size[1]*16, key
            first.load()
            second.load()
        if original == right.read_bytes():
            print(key, "unchanged")
    counts = Counter(r["seed"] for r in new)
    for seed, n in counts.items():
        output = current.parent / "after"
        captured = json.loads((output / f"{seed}.json").read_text())
        assert captured == [r["camera"] for r in new if r["seed"] == seed], seed
        log = (output / f"{seed}.log").read_text()
        assert f"Verified {n} frames" in log and f"for seed {seed}" in log, seed
        assert "Rejected" not in log and "Survey write failed" not in log, seed
    print(f"Verified {len(new)} pairs in original order across {len(counts)} seeds")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("previous", type=Path)
    parser.add_argument("current", type=Path)
    args = parser.parse_args()
    check(args.previous, args.current)
