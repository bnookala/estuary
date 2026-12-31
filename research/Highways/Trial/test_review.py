"""Use temporary images and a throwaway store, never the active review."""
import json
from pathlib import Path
import tempfile
import unittest

from PIL import Image
import refine
import review


class ReviewTests(unittest.TestCase):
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
