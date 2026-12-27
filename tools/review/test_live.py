"""Exercise live feedback with self-contained captures and an ephemeral local server."""
import base64
from concurrent.futures import ThreadPoolExecutor
from contextlib import closing
from http.client import HTTPConnection
from http.server import ThreadingHTTPServer
import json
from pathlib import Path
import sys
import tempfile
import threading
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import compare
import live


# Two pixels square. The review service stores opaque JPEG bytes.
JPEG = base64.b64decode(
    "/9j/4AAQSkZJRgABAgAAAQABAAD//gAQTGF2YzYzLjI0LjEwMAD/2wBDAAgEBAQEBAUFBQUFBQYGBgYG"
    "BgYGBgYGBgYHBwcICAgHBwcGBgcHCAgICAkJCQgICAgJCQoKCgwMCwsODg4RERT/xABMAAEBAAAAAAAA"
    "AAAAAAAAAAAABgEBAQAAAAAAAAAAAAAAAAAABgcQAQAAAAAAAAAAAAAAAAAAAAARAQAAAAAAAAAAAAAAAAAA"
    "AAD/wAARCAACAAIDASIAAhEAAxEA/9oADAMBAAIRAxEAPwCLAE1/f//Z")
VOTE = dict(preferred="neither", tags=["Broken channel"], note="Private note </script>")
OTHER = dict(preferred="candidate", tags=[], note="")


class LiveTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.db = live.Reviews(self.root / "store")
        self.queue = self.db.root / "next-sites.json"
        self.manifest = self.root / "manifest.json"
        self.picture = self.root / "test.jpg"
        self.picture.write_bytes(JPEG)
        self.manifest.write_text(json.dumps([
            dict(id=k, feature="hydrology", title=k, seed=42, camera=dict(id=k, east=10),
                 baseline=self.picture.name, candidate=self.picture.name)
            for k in ("brook", "creek")]))
        self.rid = self.db.add(self.manifest, "First")
        self.change = dict(set=self.rid, id="brook", revision=0, answer=VOTE)

    def test_import_checks_set_and_scene_identity_and_respects_reset(self):
        left = self.db.state(page=True)["cards"][0]["left"]
        vote = dict(VOTE, id="brook", left=left, seed=42, feature="hydrology")
        export = dict(version=1, set=self.rid, votes=[vote])
        path = self.root / "votes.json"
        opposite = "baseline" if left == "candidate" else "candidate"
        for bad in (dict(export, set="other"), dict(export, votes=[vote, vote]),
                    dict(export, votes=[dict(vote, left=opposite)]),
                    dict(export, votes=[dict(vote, seed=123)])):
            path.write_text(json.dumps(bad))
            with self.assertRaises(ValueError):
                self.db.add(self.manifest, "First", path)
            self.assertEqual(self.db.state()["votes"], [])

        path.write_text(json.dumps(export))
        self.db.add(self.manifest, "First", path)
        self.assertEqual(self.db.state()["votes"], [vote])
        self.assertEqual(self.db.vote(dict(self.change, revision=1, answer=None)), (200, {"revision": 2}))
        self.db.add(self.manifest, "First", path)
        self.assertEqual(self.db.state()["votes"], [])
        self.assertEqual(self.db.state()["revisions"], {"brook": 2})
        self.assertEqual(json.loads(self.queue.read_text()), [])

    def test_prioritized_replay_uses_latest_review_without_exporting_private_feedback(self):
        self.db.vote(dict(self.change, id="creek", answer=OTHER))
        self.db.vote(self.change)
        queued = json.loads(self.queue.read_text())
        self.assertEqual([s["id"] for s in queued], ["brook", "creek"])
        self.assertEqual(queued[0]["review"]["note"], VOTE["note"])
        out = self.root / "captures"
        with patch.object(sys, "argv", ["compare.py", "A", "B", str(out), "--sites", str(self.queue),
                                        "--limit", "1"]), patch.object(compare.subprocess, "run"):
            compare.main()
        replay = json.loads((out / "manifest.json").read_text())
        self.assertEqual([s["camera"] for s in replay], [queued[0]["camera"]])
        self.assertNotIn("review", replay[0])

        self.picture.write_bytes(JPEG.replace(b"Lavc", b"Test"))
        newer = self.db.add(self.manifest, "Second")
        self.assertNotEqual(newer, self.rid)
        self.assertEqual(self.db.state()["votes"], [])
        self.db.vote(dict(self.change, set=newer, answer=OTHER))
        reviews = {s["id"]: s["review"]["round"] for s in json.loads(self.queue.read_text())}
        self.assertEqual(reviews, {"brook": newer, "creek": self.rid})
        self.assertEqual(len(self.db.state(self.rid)["votes"]), 2)

    def test_concurrent_tabs_and_lost_response(self):
        edits = [self.change, dict(self.change, answer=OTHER)]
        with ThreadPoolExecutor(2) as pool:
            responses = list(pool.map(self.db.vote, edits))
        self.assertCountEqual([code for code, _ in responses], [200, 409])
        winner, stale = sorted(zip(responses, edits), key=lambda item: item[0][0])
        self.assertEqual(stale[0][1], dict(revision=1, answer=winner[1]["answer"]))
        self.assertEqual(self.db.vote(winner[1]), (200, {"revision": 1}))
        self.assertEqual(self.db.vote(dict(stale[1], revision=1)), (200, {"revision": 2}))
        self.assertEqual(live.Reviews(self.db.root).state()["revisions"], {"brook": 2})

    def test_box_only_review_replay_import_and_reset(self):
        boxes = [
            dict(view="A", sentiment="positive", rect=[.1, .2, .45, .34], note="Bridge ramp"),
            dict(view="B", sentiment="negative", rect=[.05, .2, .55, .3], note="Dead end"),
            dict(view="B", sentiment="neutral", rect=[.4, .4, .6, .6], note=""),
        ]
        answer = dict(OTHER, preferred=None, boxes=boxes)
        self.db.vote(dict(self.change, answer=answer))
        state = self.db.state()
        self.assertEqual(state["votes"][0]["boxes"], boxes)
        review = json.loads(self.queue.read_text())[0]["review"]
        self.assertEqual(review["boxes"], boxes)
        self.assertEqual(review["left"], state["votes"][0]["left"])
        self.assertGreater(review["priority"], 0)
        saved = self.root / "export.json"
        saved.write_text(json.dumps(state))
        restored = live.Reviews(self.root / "copy")
        restored.add(self.manifest, "Recovered", saved)
        self.assertEqual(restored.state()["votes"], state["votes"])
        self.db.vote(dict(self.change, revision=1, answer=OTHER))
        self.assertEqual(self.db.state()["votes"][0]["boxes"], boxes)
        self.db.vote(dict(self.change, revision=2, answer=dict(OTHER, boxes=[])))
        self.assertEqual(self.db.state()["votes"][0]["boxes"], [])

    def test_invalid_annotations_leave_vote_intact(self):
        self.db.vote(self.change)
        before = self.db.state()
        b = dict(view="A", sentiment="neutral", rect=[0, 0, .2, .3], note="")
        bad = [None, {}, [b]*65, [dict(b, view="candidate")], [dict(b, sentiment="OK")],
               [dict(b, note="n"*1501)], [dict(b, note=7)]]
        for rect in ([0, 0, 0, .5], [0, .2, 1, .81], [0, 0, float("nan"), .5],
                     [0, 0, True, .4], [.3, 0, .71, 1], [.5, .2], [-.2, 0, .4, .6]):
            bad.append([dict(b, rect=rect)])
        for boxes in bad:
            with self.assertRaises(ValueError):
                self.db.vote(dict(self.change, revision=1, answer=dict(OTHER, boxes=boxes)))
        self.assertEqual(before, self.db.state())

    def test_http_contract(self):
        handler = live.handler(self.db)
        handler.log_message = lambda *args: None
        server = ThreadingHTTPServer(("127.0.0.1", 0), handler)
        self.addCleanup(server.server_close)
        thread = threading.Thread(target=server.serve_forever, args=(0.02,), daemon=True)
        thread.start()
        self.addCleanup(thread.join)
        self.addCleanup(server.shutdown)
        origin = f"http://127.0.0.1:{server.server_port}"

        def request(status, path="/api/vote", change=None, **headers):
            with closing(HTTPConnection(*server.server_address, timeout=5)) as conn:
                if change is None:
                    conn.request("GET", path, headers=headers)
                else:
                    headers.setdefault("Origin", origin)
                    headers.setdefault("Content-Type", "application/json")
                    conn.request("POST", path, json.dumps(change), headers)
                response = conn.getresponse()
                self.assertEqual(response.status, status)
                return response.read()

        request(403, "/api/state", Host="other.local")
        request(403, change=self.change, Origin="http://other.local")
        request(415, change=self.change, **{"Content-Type": "text/plain"})
        request(400, change=dict(self.change, answer=dict(VOTE, tags=["invalid"])))
        request(400, change=dict(self.change, revision=False))
        request(400, change=dict(self.change, id="unknown"))
        self.assertEqual(json.loads(request(200, "/api/queue")), [])
        self.assertEqual(json.loads(request(200, change=self.change)), {"revision": 1})
        request(409, change=dict(self.change, answer=OTHER))
        self.assertEqual(json.loads(request(200, "/api/state")), self.db.state())
        self.assertEqual(json.loads(request(200, "/api/queue")), json.loads(self.queue.read_text()))
        self.assertEqual(request(200, self.db.state(page=True)["cards"][0]["candidate"]), JPEG)
        for page in ("/", "/report"):
            self.assertNotIn(VOTE["note"].encode(), request(200, page))


if __name__ == "__main__":
    unittest.main()
