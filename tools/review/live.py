#!/usr/bin/env python3
"""Local Estuary review service. Images are immutable. Votes belong to one version of one scene."""
from contextlib import closing
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlsplit
import argparse
import base64
import hashlib
import json
import os
import re
import sqlite3
import tempfile
import threading

import build
from annotations import checked_boxes

HERE = Path(__file__).resolve().parent
STORE = HERE.parents[1] / ".native" / "reviews"
CHOICES = ("baseline", "candidate", "tie", "neither", None)


def compact(value):
    return json.dumps(value, ensure_ascii=False, separators=(",", ":"))


def checked(answer, card):
    if answer is None:
        return None
    if not isinstance(answer, dict) or not {"preferred", "tags", "note"} <= answer.keys():
        raise ValueError("Missing answer fields")
    pref, tags, note = (answer[k] for k in ("preferred", "tags", "note"))
    if pref not in CHOICES or not isinstance(note, str) or len(note) > 4000:
        raise ValueError("Invalid vote or note")
    if not isinstance(tags, list) or not all(t in card["feature"]["tags"] for t in tags):
        raise ValueError("Unknown tag")
    result = dict(preferred=pref, tags=list(dict.fromkeys(tags)), note=note)
    if "boxes" in answer:
        result["boxes"] = checked_boxes(answer["boxes"])
    return result


class Reviews:
    def __init__(self, root):
        self.root = Path(root)
        self.images = self.root / "images"
        self.images.mkdir(parents=True, exist_ok=True)
        self.lock = threading.Lock()
        with closing(self.connect()) as db:
            db.executescript("""
                PRAGMA journal_mode=WAL;
                CREATE TABLE IF NOT EXISTS rounds(
                    id TEXT PRIMARY KEY, name TEXT NOT NULL, cards TEXT NOT NULL, sites TEXT NOT NULL);
                CREATE TABLE IF NOT EXISTS votes(
                    round TEXT NOT NULL REFERENCES rounds(id), scene TEXT NOT NULL,
                    revision INTEGER NOT NULL, answer TEXT, changed TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
                    PRIMARY KEY(round,scene));
            """)
            self.publish(db)

    def connect(self):
        db = sqlite3.connect(self.root / "reviews.sqlite", timeout=10)
        db.row_factory = sqlite3.Row
        db.execute("PRAGMA foreign_keys=ON")
        return db

    def add(self, manifest, name, feedback=None):
        manifest = Path(manifest)
        sites = {s["id"]: s for s in json.loads((HERE / "sites.json").read_text())}
        for c in json.loads(manifest.read_text()):
            if "camera" in c:
                sites[c["id"]] = {k: c[k] for k in ("id", "feature", "title", "seed", "camera")}
        packed = build.pack(manifest)
        rid, cards = packed["set"], packed["cards"]
        index = {c["id"]: c for c in cards}
        matching = {k: s for k,s in sites.items() if k in index and
                    s["seed"] == index[k]["seed"] and s["feature"] == index[k]["feature"]["id"]}
        for card in cards:
            for side in build.SIDES:
                data = base64.b64decode(card[side].split(",", 1)[1], validate=True)
                filename = hashlib.sha256(data).hexdigest() + ".jpg"
                path = self.images / filename
                if not path.exists():
                    path.write_bytes(data)
                card[side] = "/image/" + filename
        incoming = {}
        if feedback:
            content = json.loads(Path(feedback).read_text())
            if content.get("set") != rid or content.get("version") != 1:
                raise ValueError("The feedback belongs to a different set of images")
            for vote in content["votes"]:
                key = vote["id"]
                card = index.get(key)
                if not card or key in incoming or vote.get("left") != card["left"] or \
                        vote.get("feature") != card["feature"]["id"] or vote.get("seed") != card["seed"]:
                    raise ValueError("Mismatched scene or orientation")
                incoming[key] = checked(vote, card)
        with closing(self.connect()) as db:
            with db:
                db.execute("INSERT INTO rounds VALUES(?,?,?,?) ON CONFLICT(id) DO UPDATE SET "
                           "name=excluded.name,cards=excluded.cards,sites=excluded.sites",
                           (rid, name, compact(cards), compact(matching)))
                # Reinstalling a set must never replace edits or resurrect a reset.
                for key, answer in incoming.items():
                    db.execute("INSERT OR IGNORE INTO votes(round,scene,revision,answer) VALUES(?,?,1,?)",
                               (rid, key, compact(answer)))
            self.publish(db)
        return rid

    @staticmethod
    def get(db, rid=None):
        row = (db.execute("SELECT * FROM rounds WHERE id=?", (rid,)) if rid else
               db.execute("SELECT * FROM rounds ORDER BY rowid DESC LIMIT 1")).fetchone()
        if not row:
            raise KeyError("Unknown round")
        return row["id"], json.loads(row["cards"])

    def state(self, rid=None, page=False):
        with closing(self.connect()) as db:
            rid, cards = self.get(db, rid)
            answers = {r["scene"]: r for r in db.execute("SELECT * FROM votes WHERE round=?", (rid,))}
            rounds = [dict(r) for r in db.execute("SELECT id,name FROM rounds ORDER BY rowid DESC")]
        state = dict(version=1, set=rid, votes=[], revisions={k: r["revision"] for k,r in answers.items()})
        for c in cards:
            key = c["id"]
            if key in answers and answers[key]["answer"]:
                state["votes"].append(dict(id=key, left=c["left"], seed=c["seed"], feature=c["feature"]["id"],
                                           **json.loads(answers[key]["answer"])))
        if page:
            return dict(set=rid, cards=cards, live=dict(rounds=rounds, state=state))
        return state

    def vote(self, change):
        if not isinstance(change, dict) or not {"set","id","answer","revision"} <= change.keys():
            raise ValueError("Incomplete update")
        rid, key, expected = (change[k] for k in ("set", "id", "revision"))
        if not isinstance(rid, str) or not rid or not isinstance(key, str) or type(expected) is not int:
            raise ValueError("Invalid revision or scene")
        with self.lock, closing(self.connect()) as db:
            with db:
                db.execute("BEGIN IMMEDIATE")
                _, cards = self.get(db, rid)
                card = next((c for c in cards if c["id"] == key), None)
                if card is None:
                    raise KeyError(key)
                answer = checked(change["answer"], card)
                row = db.execute("SELECT revision,answer FROM votes WHERE round=? AND scene=?", (rid,key)).fetchone()
                # A tab open before annotation support can still edit a vote.
                # Only an explicit empty list or reset removes its boxes.
                if answer and "boxes" not in answer and row and row["answer"]:
                    existing = json.loads(row["answer"]).get("boxes")
                    if existing:
                        answer["boxes"] = existing
                payload = compact(answer) if answer else None
                revision = row["revision"] if row else 0
                if row and row["answer"] == payload:
                    pass  # A lost response may cause the same update to be retried.
                elif revision != expected:
                    return 409, dict(revision=revision, answer=json.loads(row["answer"]) if row and row["answer"] else None)
                else:
                    revision += 1
                    db.execute("INSERT OR REPLACE INTO votes(round,scene,revision,answer) VALUES(?,?,?,?)",
                               (rid, key, revision, payload))
            self.publish(db)
            return 200, dict(revision=revision)

    @staticmethod
    def queue(db):
        # Each site is represented once, by its newest reviewed build. A
        # negative vote or written observation moves its camera up the next run.
        result = {}
        for r in db.execute("SELECT id,name,sites,cards FROM rounds ORDER BY rowid"):
            sites = json.loads(r["sites"])
            left = {c["id"]:c["left"] for c in json.loads(r["cards"])}
            for v in db.execute("SELECT * FROM votes WHERE round=? AND answer IS NOT NULL", (r["id"],)):
                key = v["scene"]
                if key not in sites:
                    continue
                a = json.loads(v["answer"])
                pref = a["preferred"]
                priority = {"neither": 5, "baseline": 4, "tie": 2, "candidate": 1, None: 0}[pref]
                priority += 2 * bool(a["note"].strip()) + bool(a["tags"])
                boxes = a.get("boxes", [])
                if boxes:
                    priority += 3 if any(b["sentiment"] == "negative" for b in boxes) else 1
                s = sites[key]
                result[(key, s["seed"])] = dict(s, review=dict(a, priority=priority, left=left[key],
                    revision=v["revision"], round=r["id"], changed=v["changed"]))
        return sorted(result.values(), key=lambda s: (-s["review"]["priority"], s["id"]))

    def publish(self, db):
        # Atomic replacement lets a new native capture start while reviews arrive.
        # A concurrent CLI import must not overwrite a fresher queue after
        # a vote. Serialize the read and the rename across local processes.
        with db:
            db.execute("BEGIN IMMEDIATE")
            with tempfile.NamedTemporaryFile("w", dir=self.root, delete=False) as f:
                json.dump(self.queue(db), f, indent=2)
            os.replace(f.name, self.root / "next-sites.json")


def handler(reviews):
    class Handler(BaseHTTPRequestHandler):
        def reply(self, status, data, kind="application/json"):
            if kind == "application/json":
                data = compact(data).encode()
            self.send_response(status)
            self.send_header("Content-Type", kind)
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Cache-Control", "private, max-age=86400" if kind=="image/jpeg" else "no-store")
            self.send_header("X-Frame-Options", "DENY")
            self.send_header("Cross-Origin-Resource-Policy", "same-origin")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("Referrer-Policy", "no-referrer")
            self.end_headers()
            self.wfile.write(data)

        def allowed(self):
            port = self.server.server_port
            return self.headers.get("Host") in (f"127.0.0.1:{port}", f"localhost:{port}")

        def do_GET(self):
            if not self.allowed():
                return self.reply(403, {})
            path = urlsplit(self.path)
            rid = parse_qs(path.query).get("round", [None])[0]
            try:
                if path.path in ("/", "/report"):
                    view = reviews.state(rid, page=True)
                    template = (HERE / "report.html").read_text() if path.path == "/report" else build.template()
                    body = template.replace("{{DATA}}", compact(view).replace("<", r"\u003c"))
                    return self.reply(200, body.encode(), "text/html; charset=utf-8")
                if path.path == "/api/state":
                    return self.reply(200, reviews.state(rid))
                if path.path == "/api/queue":
                    with closing(reviews.connect()) as db:
                        return self.reply(200, reviews.queue(db))
                if re.fullmatch(r"/image/[0-9a-f]{64}\.jpg", path.path):
                    data = (reviews.images / path.path[7:]).read_bytes()
                    return self.reply(200, data, "image/jpeg")
                if path.path == "/favicon.ico":
                    return self.reply(204, b"", "image/x-icon")
            except (FileNotFoundError, KeyError):
                pass
            self.reply(404, {"error": "Unknown resource"})

        def do_POST(self):
            if not self.allowed() or self.headers.get("Origin") != "http://" + self.headers["Host"]:
                return self.reply(403, {})
            if self.path != "/api/vote":
                return self.reply(404, {})
            if self.headers.get_content_type() != "application/json":
                return self.reply(415, {})
            try:
                size = int(self.headers.get("Content-Length", 0))
                if not 0 < size <= 640 * 1024:
                    return self.reply(413, {})
                data = json.loads(self.rfile.read(size))
                status, result = reviews.vote(data)
                self.reply(status, result)
            except (ValueError, KeyError, TypeError, RecursionError):
                self.reply(400, {"error":"Invalid review update"})
            except (OSError, sqlite3.Error):
                self.reply(503, {"error":"Could not save. Please retry."})

    return Handler


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--store", type=Path, default=STORE)
    commands = cli.add_subparsers(dest="command", required=True)
    register = commands.add_parser("add")
    register.add_argument("manifest", type=Path)
    register.add_argument("--name", required=True)
    register.add_argument("--feedback", type=Path)
    serve = commands.add_parser("serve")
    serve.add_argument("--port", type=int, default=8786)
    commands.add_parser("status")
    args = cli.parse_args()
    os.umask(0o077)
    reviews = Reviews(args.store)
    if args.command == "add":
        print(reviews.add(args.manifest, args.name, args.feedback))
    elif args.command == "serve":
        with ThreadingHTTPServer(("127.0.0.1", args.port), handler(reviews)) as server:
            print(f"Review at http://127.0.0.1:{server.server_port}/", flush=True)
            server.serve_forever()
    else:
        with closing(reviews.connect()) as db:
            for r in db.execute("SELECT id,name FROM rounds ORDER BY rowid DESC"):
                data = reviews.state(r["id"], page=True)
                n = sum(bool(v["preferred"]) for v in data["live"]["state"]["votes"])
                print(r["id"], r["name"], f'{n}/{len(data["cards"])} reviewed')
            print("Prioritized native cameras", len(reviews.queue(db)))


if __name__ == "__main__":
    main()
