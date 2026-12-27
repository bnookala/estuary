#!/usr/bin/env python3
"""Summarize human votes from one or more Estuary feedback exports."""
import argparse
import json
import re
from collections import Counter, defaultdict
from annotations import checked_boxes
from pathlib import Path

CHOICES = ("candidate", "baseline", "tie", "neither")


def clean(text):
    # Keep notes on one line, without terminal control or bidi escape codes.
    return " ".join("".join(c if c.isprintable() else " " for c in text).split())


def load(path, rubric):
    data = json.loads(path.read_text(encoding="utf-8"))
    if (not isinstance(data, dict) or type(data.get("version")) is not int or data["version"] != 1
            or not isinstance(data.get("set"), str) or not re.fullmatch("[a-f0-9]{20}", data["set"])
            or not isinstance(data.get("votes"), list)):
        raise ValueError("Expected a version 1 Estuary feedback export")
    seen, rows = set(), []
    for n, v in enumerate(data["votes"], 1):
        if not isinstance(v, dict):
            raise ValueError(f"Invalid vote {n}")
        key, feature, seed = v.get("id"), v.get("feature"), v.get("seed")
        choice, left, tags, note = (v.get(k) for k in ("preferred", "left", "tags", "note"))
        boxes = checked_boxes(v.get("boxes", []))
        if (not isinstance(key, str) or not clean(key) or key in seen
                or not isinstance(feature, str) or feature not in rubric
                or type(seed) not in (str, int) or not re.fullmatch("[0-9]{1,10}", str(seed))
                or int(seed) > 0xffffffff or (choice not in CHOICES and not (choice is None and boxes)) or left not in CHOICES[:2]
                or not isinstance(note, str) or len(note) > 4000 or not isinstance(tags, list)
                or any(tag not in rubric[feature]["tags"] for tag in tags)):
            raise ValueError(f"Invalid or duplicate vote {n}")
        seen.add(key)
        detail = [note] if note else []
        for i, b in enumerate(boxes, 1):
            coords = ", ".join(f"{n:.1%}" for n in b["rect"])
            detail.append(f"Box {i} {b['view']} · {b['sentiment']} ({coords}) {b['note']}")
        rows.append((feature, int(seed), key, choice or "annotated", left,
                     tuple(sorted(set(tags))), " · ".join(detail)))
    return data["set"], tuple(sorted(rows))


def counts(values, labels=(*CHOICES, "annotated")):
    tally = Counter(values)
    return "  ".join(f"{label} {tally[label]}" for label in labels)


def report(batch, exports, rubric):
    print(f"\nReview {batch} · {len(exports)} distinct exports")
    grouped = defaultdict(lambda: defaultdict(list))
    for rows in exports:
        for feature, seed, key, choice, left, tags, note in rows:
            grouped[feature][seed].append((key, choice, left, tags, note))
    if not grouped:
        print("No completed votes")
    for feature, worlds in sorted(grouped.items()):
        print(f"\n{rubric[feature]['name']} · {len(worlds)} distinct seeds")
        if len(worlds) < 3:
            print("  Few worlds sampled. Treat these results as examples.")
        outcomes = []
        for seed, rows in sorted(worlds.items()):
            votes = [row[1] for row in rows]
            outcomes.append(votes[0] if len(set(votes)) == 1 else "mixed")
            print(f"  Seed {seed} · {counts(votes)}")
            for key, choice, left, tags, note in sorted(rows):
                detail = " · ".join(t for t in (", ".join(tags), clean(note)) if t)
                if detail:
                    print(f"    {clean(key)} ({choice}, A = {left}) · {detail}")
        print("  By world · " + counts(outcomes, (*CHOICES, "annotated", "mixed")))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("files", type=Path, nargs="+")
    args = parser.parse_args()
    features = Path(__file__).with_name("features.json")
    rubric = {f["id"]: f for f in json.loads(features.read_text(encoding="utf-8"))}
    batches = defaultdict(set)
    for path in args.files:
        try:
            batch, rows = load(path, rubric)
        except (ValueError, OSError) as exc:
            parser.error(clean(f"{path} — {exc}"))
        batches[batch].add(rows)
    duplicate = len(args.files) - sum(map(len, batches.values()))
    print(f"Ignored duplicate exports · {duplicate}")
    print("Box-only feedback is listed as annotated.")
    for batch, exports in sorted(batches.items()):
        report(batch, exports, rubric)


if __name__ == "__main__":
    main()
