"""Use temporary images and a throwaway store, never the active review."""
import json
from pathlib import Path
import tempfile
import unittest

from PIL import Image
import refine
import review


class ReviewTests(unittest.TestCase):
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
