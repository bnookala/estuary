"""Make a visual index from the registered local camera comparisons.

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


# A revision has its own ballots and a second index that also includes
# every original camera. Keep older gallery replays unchanged.
REVISION = [
    ("streets", "City streets", "Inspect the irregular parcels, public buildings, parking and working yards."),
    ("dayout", "Parks and recreation", "Compare the urban attractions with the larger sites beyond the built-up streets."),
    ("travel", "Public transport", "Follow the light rail to its maintenance building. Compare the express hall and local paths."),
    ("shore", "On the water", "Look for the passenger entrance, working surfaces and gaps in the disused pier."),
    ("gates", "Terminal shapes", "Compare radial gates and bridges with the original boarding piers."),
    ("terminal", "Airports", "Compare the same eight airports at their original scale."),
    ("harbour", "Ports", "Trace the link between the quays and the city."),
    ("railway", "Rail stations", "Look for changes along the platforms and in nearby streets."),
    (".", "Original views", "The 18 original comparisons, in order."),
    ("field", "Airport approaches", "Check how roads, aprons and entrances fit together."),
    ("follow", "Further views", "Look along the other road and rail corridors."),
    ("ends", "District approaches", "Check the transition to city streets."),
]


SEVEN = REVISION + [
    ("visits", "New locations", "Find the relocated attractions, waste transfer yard and street-level tram stops. Each pair uses the same new camera."),
]


def gallery(root, seventh=False, flagged=()):
    thumbs = root / "thumbs"
    thumbs.mkdir(exist_ok=True)
    sections = []
    revised = (root / "streets").is_dir()
    groups = SEVEN if seventh else REVISION
    for folder, label, prompt in groups if revised else [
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
            reported = key in flagged
            if reported:
                note += " · Annotated in Round 6"
            title = escape(row["title"])
            frames.append(f"""<a class="card" data-feedback="{int(reported)}" href="{link(path, row['id'])}">
            <img loading="lazy" width="816" height="459" alt="{title}"
                 src="thumbs/{key}-candidate.jpg" data-key="{key}">
            <span class="label"><small>{i:02d} &nbsp; / &nbsp; Region {int(row['seed'])}{note}</small>
            <strong>{title}</strong><span class="arrow" aria-hidden="true">↗</span></span></a>""")
        sections.append(f"""<section id="{folder}"><h2>{label}</h2><p>{prompt}</p>
            <div class="grid">{''.join(frames)}</div></section>""")
    page = (Path(__file__).with_name("gallery.html")).read_text()
    page = page.replace("{{sections}}", "".join(sections)).replace("{{main}}", link(root))
    if revised:
        page = (page.replace("Round 6 gallery", "Round 6 revised")
                .replace("trial &nbsp; 06", "trial &nbsp; 06 &nbsp; / &nbsp; revised")
                .replace("Layout variations", "A closer look at the city")
                .replace("Switch rounds to compare all views.", "Switch between the original and revised Round 6.")
                .replace(">Round 6</button>", ">Revised 6</button>")
                .replace(">Round 5</button>", ">Original 6</button>"))
        tabs = ''.join(f'<a href="#{folder}">{name}</a>' for (folder, _, _), name in
                       zip(REVISION, ["Streets", "Parks", "Transit", "Piers", "Gates"]))
        options = "".join(f'<option value="{key}">{name}</option>' for key, name, _ in groups)
        if flagged:
            options = ('<option value="flagged">Only annotated views</option>'
                       '<option value="reset">Show every view</option>') + options
        menu = ('<select id="browse" aria-label="Browse comparisons">'
                '<option value="">All sections</option>' + options + '</select>')
        start = page.index('<div class="tabs">')
        end = page.index('<div class="switch"')
        page = page[:start] + '<div class="tabs">' + tabs + menu + '</div>' + page[end:]
        page = page.replace('</style>', """
        .tabs{gap:20px;min-width:0}
        .tabs a{white-space:nowrap}
        #browse{font:inherit;color:#143730;padding:9px;background:white;border:1px solid #b2c3b9;border-radius:7px}
        @media(max-width:980px){.tabs a{display:none}.tabs,#browse{flex:1;min-width:0}}
        @media(max-width:600px){.tabs{flex-basis:100%}.switch{width:100%}button{flex:1}section{scroll-margin-top:125px}}
        </style>""").replace("</script>", """
        const menu=document.querySelector('#browse');
        menu.onchange=()=>{
            if(!menu.value) return;
            const focus=menu.value==='flagged';
            for(const card of document.querySelectorAll('.card')){
                card.hidden=focus && card.dataset.feedback!=='1';
            }
            for(const section of document.querySelectorAll('section')){
                section.hidden=!section.querySelector('.card:not([hidden])');
            }
            menu.options[0].textContent=focus?'Annotated views':'All sections';
            if(focus || menu.value==='reset'){
                history.replaceState(null,'',focus?'#annotated':location.pathname+location.search);
                menu.value='';
                window.scrollTo(0,0);
                return;
            }
            const item=document.getElementById(menu.value);
            history.replaceState(null,'','#'+menu.value);
            item.scrollIntoView();
            menu.value='';
        };
        if(menu.querySelector('[value="flagged"]')){
            function fromHash(){
                const focus=location.hash==='#annotated';
                if(focus || document.querySelector('.card[hidden]')){
                    menu.value=focus?'flagged':location.hash.slice(1);
                    if(!menu.value) menu.value='reset';
                    menu.onchange();
                }
            }
            window.addEventListener('hashchange',fromHash);
            fromHash();
        }
        </script>""")
    if seventh:
        page = (page.replace("Round 6 revised", "Round 7")
                .replace("06 &nbsp; / &nbsp; revised", "07")
                .replace("A closer look at the city", "Where the city meets the street")
                .replace("Switch between the original and revised Round 6.",
                         "Compare revised Round 6 with Round 7 from the same 95 cameras. The menu includes your annotated views and nine new locations.")
                .replace(">Revised 6</button>", ">Round 7</button>")
                .replace(">Original 6</button>", ">Round 6</button>")
                .replace("Compare radial gates and bridges with the original boarding piers.",
                         "Check the variation between neighbouring gate groups and the space for aircraft.")
                .replace("Compare the urban attractions with the larger sites beyond the built-up streets.",
                         "See what took the place of relocated attractions and follow the new woodland paths.")
                .replace("Look for the passenger entrance, working surfaces and gaps in the disused pier.",
                         "Follow the public walk past the ferry approach, cargo pier and old pilings."))
    (root / "gallery.html").write_text(page)


if __name__ == "__main__":
    gallery(Path(sys.argv[1]))
