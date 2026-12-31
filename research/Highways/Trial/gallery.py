"""Make a Round 6 visual index from the registered local camera comparisons.

The index is read-only. Follow a frame to use the regular live annotation tools.
Run with the publication directory as the single argument.
"""
from html import escape
import json
from pathlib import Path
import subprocess
import sys
from urllib.parse import urlsplit, parse_qs, quote


def link(folder, scene=None):
    url = (folder / "url.txt").read_text().splitlines()[0]
    query = urlsplit(url)
    if query.netloc != "127.0.0.1:8794" or not parse_qs(query.query).get("round"):
        raise ValueError("Expected the local Estuary review URL")
    return escape(url + ("#" + quote(scene) if scene else ""))


def gallery(root):
    thumbs = root / "thumbs"
    thumbs.mkdir(exist_ok=True)
    sections = []
    for folder, label, prompt in [
        ("terminal", "Airports", "Compare terminal groups, check-in roads and the pavement between gates."),
        ("harbour", "Ports", "Follow the truck lanes between ship, storage and gate."),
        ("railway", "Train stations", "Look for the passenger entrances and the space beside the platforms."),
    ]:
        path = root / folder
        rows = json.loads((path / "manifest.json").read_text())
        frames = []
        for i, row in enumerate(rows, 1):
            for side in ("baseline", "candidate"):
                source = path / row[side]
                target = thumbs / f"{row['id']}-{side}.jpg"
                if not target.exists() or target.stat().st_mtime < source.stat().st_mtime:
                    subprocess.run(["sips", "-Z", "816", "-s", "formatOptions", "86",
                                    str(source), "--out", str(target)],
                                   check=True, stdout=subprocess.DEVNULL)
            same = (path / row['baseline']).read_bytes() == (path / row['candidate']).read_bytes()
            note = " · Unchanged" if same else ""
            key = escape(row["id"])
            title = escape(row["title"])
            frames.append(f"""<a class="card" href="{link(path, row['id'])}">
            <img loading="lazy" width="816" height="459" alt="{title}"
                 src="thumbs/{key}-candidate.jpg" data-key="{key}">
            <span class="label"><small>{i:02d} &nbsp; / &nbsp; Region {int(row['seed'])}{note}</small>
            <strong>{title}</strong><span class="arrow" aria-hidden="true">↗</span></span></a>""")
        sections.append(f"""<section id="{folder}"><h2>{label}</h2><p>{prompt}</p>
            <div class="grid">{''.join(frames)}</div></section>""")
    page = (Path(__file__).with_name("gallery.html")).read_text()
    page = page.replace("{{sections}}", "".join(sections)).replace("{{main}}", link(root))
    (root / "gallery.html").write_text(page)


if __name__ == "__main__":
    gallery(Path(sys.argv[1]))
