"""Split the repo's README.md into Doks pages, so the README stays the only copy of the guide.

Run from site/: python3 -I readme-to-content.py. Writes content/docs/guide/ and content/docs/reference/.
"""
import pathlib
import re

SITE = pathlib.Path(__file__).resolve().parent
README = (SITE.parent / "README.md").read_text()

# README "## " heading -> (section dir, slug, page title, weight). Headings sharing a slug go on one page.
PAGES = {
    "intro": ("guide", "overview", "Overview", 10),
    "What it's made of": ("guide", "overview", "Overview", 10),
    "Part 1: Steam and your games on the Mac": ("guide", "steam-on-the-mac", "1. Steam and games on the Mac", 20),
    "Part 2 (optional): stream to an Apple TV or iPad": ("guide", "streaming", "2. Stream to an Apple TV or iPad", 30),
    "Part 3 (optional): a controller for streaming": ("guide", "controller", "3. A controller for streaming", 40),
    "The Mass Effect example": ("reference", "mass-effect-example", "The Mass Effect example", 10),
    "`gs`": ("reference", "gs", "The gs command", 20),
    "Troubleshooting": ("reference", "troubleshooting", "Troubleshooting", 30),
    "What I tried and didn't use": ("reference", "about", "What I tried, and credits", 40),
    "Credits": ("reference", "about", "What I tried, and credits", 40),
    "For contributors": ("reference", "about", "What I tried, and credits", 40),
}
DESCRIPTIONS = {
    "overview": "What the guide covers, and the free and open-source pieces it uses.",
    "steam-on-the-mac": "Install the Wine engine and Steam, set up Direct3D for each game, and play.",
    "streaming": "Stream to Moonlight on an Apple TV or iPad with Sunshine and a virtual display.",
    "controller": "Hand a controller paired to the Apple TV or iPad to the game, rumble included.",
    "mass-effect-example": "What the worked example adds for Mass Effect Legendary Edition and the EA app.",
    "gs": "Every gs command: status, Steam, Direct3D, Sunshine tiles, start and stop.",
    "troubleshooting": "What you see, and what to do about it.",
    "about": "What I tried and didn't use, credits, and notes for contributors.",
}
# section dir -> (title, weight, icon, description)
SECTIONS = {
    "guide": ("Guide", 10, "fa-solid fa-route", "Set up Steam and your games, then optionally streaming and a controller."),
    "reference": ("Reference", 20, "fa-solid fa-list", "The gs command, the Mass Effect example, and troubleshooting."),
}


def front(title, weight, slug, description, extra=""):
    return f'---\ntitle: "{title}"\nslug: "{slug}"\ndescription: "{description}"\nweight: {weight}\n{extra}---\n\n'


rest = README.split("\n", 1)[1]
chunks = re.split(r"^## (.+)$", rest, flags=re.M)
parts = [("intro", chunks[0])] + list(zip(chunks[1::2], chunks[2::2]))

pages = {}
for heading, body in parts:
    section, slug, title, weight = PAGES[heading]
    # Under a page title, the README's "###" steps become the page's "##" headings.
    body = re.sub(r"^###", "##", body.strip(), flags=re.M)
    key = (section, slug)
    if key in pages:
        pages[key][2].append(f"## {heading}\n\n{body}")
    else:
        pages[key] = [title, weight, [body]]

content = SITE / "content"
for section, (title, weight, icon, description) in SECTIONS.items():
    d = content / "docs" / section
    d.mkdir(parents=True, exist_ok=True)
    menu = f"icon: {icon}\nmenus:\n  main:\n    identifier: docs-{section}\n    parent: docs\n    weight: {weight}\n"
    (d / "_index.md").write_text(front(title, weight, section, description, menu))
for (section, slug), (title, weight, bodies) in pages.items():
    page = front(title, weight, slug, DESCRIPTIONS[slug]) + "\n\n".join(bodies) + "\n"
    (content / "docs" / section / f"{slug}.md").write_text(page)

