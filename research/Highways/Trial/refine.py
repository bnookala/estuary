#!/usr/bin/env python3
"""Use the annotated cameras and original candidate pixels for a follow-up round."""
import argparse
from contextlib import closing
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

import review


def prepare(db, rid, folder):
    """Take one feedback snapshot. Leave all earlier rounds intact."""
    with closing(db.connect()) as conn:
        conn.execute("BEGIN")
        _, cards = db.get(conn, rid)
        by_id = {card["id"]: card for card in cards}
        queue = [site for site in db.queue(conn) if site["review"]["round"] == rid]
    if not queue:
        raise ValueError("No current feedback with replayable cameras for this round")
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "before").mkdir()
    rows = []
    for site in queue:
        key = site["id"]
        if Path(key).name != key or site["camera"]["id"] != key:
            raise ValueError(f"Invalid camera identifier {key!r}")
        image = db.images / Path(by_id[key]["candidate"]).name
        left = f"before/{key}.jpg"
        shutil.copyfile(image, folder / left)
        rows.append(dict(id=key, seed=site["seed"], camera=site["camera"], title=site["title"],
                         feature=site["feature"], baseline=left, candidate=f"after/{key}.jpg"))
    manifest = folder / "manifest.json"
    manifest.write_text(json.dumps(rows, indent=2) + "\n")
    # Boxes stay tied to the pixels on which they were drawn. Never copy
    # a negative annotation to a new rendering as if it were a new vote.
    (folder / "prior-feedback.json").write_text(json.dumps(queue, indent=2) + "\n")
    return manifest


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("round", help="Round containing the original annotations")
    cli.add_argument("--app", type=Path, required=True, help="Revised native build")
    cli.add_argument("--name", required=True, help="New round name")
    args = cli.parse_args()
    os.umask(0o077)
    db = review.live.Reviews(review.STORE)
    root = review.ROOT / ".native/trial"
    root.mkdir(parents=True, exist_ok=True)
    folder = Path(tempfile.mkdtemp(prefix="revision.", dir=root))
    try:
        manifest = prepare(db, args.round, folder)
    except (ValueError, KeyError) as problem:
        cli.error(str(problem))
    print(manifest, flush=True)
    subprocess.run([sys.executable, "-B", Path(__file__).with_name("capture.py"), manifest,
                    "after", "--app", args.app], check=True)
    rid = review.register(db, manifest, args.name)
    print(f"http://127.0.0.1:{review.PORT}/?round={rid}")


if __name__ == "__main__":
    main()
