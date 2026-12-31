"""Use temporary images and a throwaway store, never the active review."""
import json
from pathlib import Path
import tempfile
import unittest

from PIL import Image
import gallery
import refine
import revision
import review


class ReviewTests(unittest.TestCase):
    def test_revised_cameras(self):
        seen, poses = set(), set()
        groups = revision.groups()
        self.assertEqual(set(groups), {key for key, _, _ in gallery.REVISION})
        self.assertEqual(sum(len(groups[k]) for k in revision.prior), 63)
        for group, rows in groups.items():
            for r in rows:
                self.assertNotIn(r["id"], seen)
                seen.add(r["id"])
                self.assertEqual(r["camera"]["id"], r["id"])
                pose = r["seed"], tuple(sorted((k, v) for k, v in r["camera"].items() if k != "id"))
                self.assertNotIn(pose, poses)
                poses.add(pose)
                self.assertIn(r["feature"], review.FEATURES)
                self.assertEqual(r["baseline"], "before/" + r["id"] + ".jpg")
                self.assertEqual(r["candidate"], "after/" + r["id"] + ".jpg")
        self.assertGreaterEqual(len(seen), 95)

    def test_revised_gallery_preserves_both_versions(self):
        html, links = self.make_gallery(False)
        self.assertIn(">Original 6</button>", html)
        self.assertIn(">Revised 6</button>", html)
        self.assertEqual(html.count('data-key="'), len(links))
        self.assertNotIn("Unchanged", html)

    def test_round_seven_gallery_annotated_views(self):
        html, links = self.make_gallery(True)
        self.assertIn(">Round 6</button>", html)
        self.assertIn(">Round 7</button>", html)
        self.assertIn("Only annotated views", html)
        self.assertIn("#annotated", html)
        self.assertEqual(html.count('data-feedback="1"'), 3)
        self.assertEqual(html.count('data-key="'), len(links))

    def make_gallery(self, seventh):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            revision.prepare(root, seventh=seventh)
            thumbs = root / "thumbs"
            thumbs.mkdir()
            links = []
            for group, rows in revision.groups(seventh=seventh).items():
                folder = root / group
                url = "http://127.0.0.1:8794/?round=" + ("main" if group == "." else group)
                (folder / "url.txt").write_text(url)
                for r in rows:
                    links.append(url + "#" + r["id"])
                    for side in ("baseline", "candidate"):
                        path = folder / r[side]
                        path.parent.mkdir(exist_ok=True)
                        path.write_text(side)
                        (thumbs / f"{r['id']}-{side}.jpg").write_text(side)
            flagged = {url.split("#")[1] for url in links[1:4]} if seventh else set()
            gallery.gallery(root, seventh=seventh, flagged=flagged)
            html = (root / "gallery.html").read_text()
            for link in links:
                self.assertIn(link + '"', html)
            return html, links

    def test_capture_detects_a_moved_camera(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "after").mkdir()
            row = dict(seed=6, camera=dict(east=100, south=80, yaw=0.3))
            file = root / "after/6.json"
            file.write_text(json.dumps([row["camera"]]))
            revision.check_captures(root, [row], "after")
            file.write_text(json.dumps([dict(row["camera"], yaw=0.32)]))
            with self.assertRaisesRegex(ValueError, "Camera mismatch"):
                revision.check_captures(root, [row], "after")

    def test_round_seven_locks_every_pose_and_baseline(self):
        six, seven = revision.groups(), revision.groups(seventh=True)
        self.assertEqual(set(seven), {k for k, _, _ in gallery.SEVEN})
        self.assertEqual(set(seven) - set(six), {"visits"})
        self.assertEqual(sum(map(len, six.values())), 95)
        self.assertEqual(len(seven["visits"]), 9)
        poses = set()
        for rows in seven.values():
            for row in rows:
                pose = row["seed"], tuple(sorted((k, v) for k, v in row["camera"].items() if k != "id"))
                self.assertNotIn(pose, poses)
                poses.add(pose)
        with tempfile.TemporaryDirectory() as tmp:
            prev, new = Path(tmp) / "old", Path(tmp) / "new"
            revision.prepare(prev)
            for group, rows in six.items():
                self.assertEqual(len(rows), len(seven[group]))
                (prev / group / "after").mkdir()
                for row in rows:
                    (prev / group / row["candidate"]).write_text(row["id"])
            revision.prepare(new, prev, seventh=True)
            for group in six:
                rows = seven[group]
                for old, row in zip(six[group], rows, strict=True):
                    for field in ("id", "seed", "camera", "feature", "baseline", "candidate"):
                        self.assertEqual(old[field], row[field])
                    self.assertEqual((new / group / row["baseline"]).read_text(), row["id"])

    def test_round_two_cameras(self):
        self.compare_cameras("Round01.json", "Round02.json")

    def test_round_three_cameras(self):
        self.compare_cameras("Round02.json", "Round03.json")

    def test_round_four_cameras(self):
        self.compare_cameras("Round03.json", "Round04.json")
        self.compare_cameras("Round03Further.json", "Round04Further.json")

    def test_round_five_cameras(self):
        for group in ("", "Further", "Airports"):
            self.compare_cameras(f"Round04{group}.json", f"Round05{group}.json")

    def test_round_six_cameras(self):
        for group in ("", "Further", "Airports", "Approaches"):
            self.compare_cameras(f"Round05{group}.json", f"Round06{group}.json")

    def test_round_six_variations(self):
        folder = Path(__file__).parent
        ids, poses = set(), set()
        extra = ("Terminals", "Ports", "Stations")
        for suffix in ("", "Airports", "Further", "Approaches") + extra:
            views = json.loads((folder / f"Round06{suffix}.json").read_text())
            if suffix in extra:
                self.assertGreaterEqual(len({row["seed"] for row in views}), 4)
            for view in views:
                camera = dict(view["camera"])
                key = view["id"]
                self.assertEqual(key, camera.pop("id"))
                self.assertNotIn(key, ids)
                ids.add(key)
                pose = (view["seed"], tuple(sorted(camera.items())))
                self.assertNotIn(pose, poses)
                poses.add(pose)
                self.assertEqual(view["baseline"], f"before/{key}.jpg")
                self.assertEqual(view["candidate"], f"after/{key}.jpg")
                self.assertIn(view["feature"], review.FEATURES)

    def test_round_six_gallery_opens_matched_views(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "thumbs").mkdir()
            (root / "url.txt").write_text("http://127.0.0.1:8794/?round=main")
            for name in ("terminal", "harbour", "railway"):
                folder = root / name
                folder.mkdir()
                (folder / "url.txt").write_text(f"http://127.0.0.1:8794/?round={name}")
                row = dict(id=f"scene-{name}", title="Shops & platforms", seed=17)
                for field in ("baseline", "candidate"):
                    row[field] = field + ".jpg"
                    (folder / row[field]).write_bytes(b"same")
                    (root / "thumbs" / f"scene-{name}-{field}.jpg").write_bytes(b"same")
                (folder / "manifest.json").write_text(json.dumps([row]))
            gallery.gallery(root)
            html = (root / "gallery.html").read_text()
            for name in ("terminal", "harbour", "railway"):
                self.assertIn(f"?round={name}#scene-{name}", html)
                self.assertIn(f'thumbs/scene-{name}-candidate.jpg', html)
            self.assertIn("Shops &amp; platforms", html)
            self.assertEqual(html.count("Unchanged"), 3)

    def test_round_five_approaches_are_separate(self):
        folder = Path(__file__).parent
        all_ids = set()
        for suffix in ("", "Airports", "Further", "Approaches"):
            for view in json.loads((folder / f"Round05{suffix}.json").read_text()):
                self.assertEqual(view["id"], view["camera"]["id"])
                self.assertNotIn(view["id"], all_ids)
                self.assertIn(view["feature"], review.FEATURES)
                all_ids.add(view["id"])

    def test_airport_inspection_is_separate(self):
        folder = Path(__file__).parent
        old = {c['id'] for name in ("Round04.json", "Round04Further.json")
               for c in json.loads((folder / name).read_text())}
        extra = json.loads((folder / "Round04Airports.json").read_text())
        self.assertEqual(len(set(c["id"] for c in extra)), len(extra))
        for c in extra:
            self.assertEqual(c["id"], c["camera"]["id"])
            self.assertNotIn(c["id"], old)
            self.assertIn(c["feature"], review.FEATURES)

    def compare_cameras(self, previous, current):
        folder = Path(__file__).parent
        before, after = (json.loads((folder / name).read_text()) for name in
                         (previous, current))
        self.assertEqual(len(before), len({r["id"] for r in after}))
        for left, right in zip(before, after, strict=True):
            for key in ("id", "seed", "camera", "baseline", "candidate"):
                self.assertEqual(left[key], right[key])
            self.assertIn(right["feature"], review.FEATURES)

    def test_additional_views_are_separate(self):
        folder = Path(__file__).parent
        main, extra = (json.loads((folder / name).read_text())
                       for name in ("Round03.json", "Round03Further.json"))
        self.assertEqual(len(extra), 7)
        self.assertEqual(len({row["id"] for row in main + extra}), len(main) + len(extra))
        for row in extra:
            self.assertEqual(row["camera"]["id"], row["id"])
            self.assertIn(row["feature"], review.FEATURES)

    def test_inspection_data_is_separate(self):
        # Camera manifests and reviewer feedback have no place in a layout
        # generator. Test inputs remain free to select arbitrary worlds.
        folder = Path(__file__).parent
        for source in [*folder.glob("stage*.py"), *folder.glob("Trial*.swift")]:
            code = source.read_text()
            with self.subTest(source=source.name):
                for word in ("ESTUARY_CAMERAS", "manifest.json", "next-sites.json", "feedback-"):
                    self.assertNotIn(word, code)
                self.assertNotRegex(code, r"Round[0-9]+[a-zA-Z]*[.]json")
                self.assertNotRegex(code, r"(?i)\b(?:worldSeed|seed)\s*(?:==|!=)\s*[0-9]+\b")

    def test_revisit_without_voting(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            db = review.live.Reviews(folder / "store")
            for tag, colour in [("left", "black"), ("right", "white")]:
                Image.new("RGB", (32, 18), colour).save(folder / (tag + ".jpg"))
            manifest = folder / "manifest.json"
            rows = [dict(id=k, feature="interchanges", title=k, seed=19,
                         camera=dict(id=k, east=20), baseline="left.jpg", candidate="right.jpg")
                    for k in ("unseen", "marked")]
            manifest.write_text(json.dumps(rows))
            first = review.register(db, manifest, "Trial")
            self.assertIn("A · Before", (folder / "review.html").read_text())
            self.assertIn("B · After", (folder / "review.html").read_text())
            with self.assertRaises(ValueError):
                refine.prepare(db, first, folder / "unused")
            boxes = [dict(view="B", sentiment="negative", rect=[0.1, 0.2, 0.2, 0.4], note="merge"),
                     dict(view="A", sentiment="positive", rect=[0, 0, 0.5, 0.5], note="park")]
            answer = dict(preferred=None, tags=[], note="", boxes=boxes)
            self.assertEqual(db.vote(dict(set=first, id="marked", revision=0, answer=answer))[0], 200)
            follow = refine.prepare(db, first, folder / "next")
            sites = json.loads(follow.read_text())
            self.assertEqual([s["camera"] for s in sites], [rows[1]["camera"]])
            self.assertEqual((follow.parent / sites[0]["baseline"]).read_bytes(), (folder / "right.jpg").read_bytes())
            saved = json.loads(review.export(db, first).read_text())
            self.assertEqual(saved["votes"][0]["boxes"], boxes)
            self.assertEqual(saved["votes"][0]["left"], "baseline")
            (follow.parent / "after").mkdir()
            (follow.parent / sites[0]["candidate"]).write_bytes((folder / "left.jpg").read_bytes())
            second = review.register(db, follow, "Revised")
            self.assertEqual(db.state(second)["votes"], [])
            self.assertEqual(db.state(first), saved)


if __name__ == "__main__":
    unittest.main()
