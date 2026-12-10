"""Turn the repo's README.md into the site's one page, so the README stays the only copy of the guide.

Run from site/: python3 -I readme-to-content.py. Writes content/_index.md.

The page is the README with its sections folded for progressive disclosure: the intro and part 1 are open, and
everything optional or for reference is a <details> the reader opens when they need it. The "##" and "###" headings
stay Markdown inside each <summary>, so Hugo gives them ids and puts them in the table of contents.
"""
import pathlib
import re

SITE = pathlib.Path(__file__).resolve().parent
README = (SITE.parent / "README.md").read_text()

# "## " sections shown open. Any other section, including a new one, starts folded.
OPEN = {"Part 1: Steam and your games on the Mac", "Credits", "For contributors"}
# "### " steps start folded when their heading says they're optional ("5. Optional: ...").
OPTIONAL_STEP = re.compile(r"^(\d+\.\s*)?Optional\b", re.I)

DESCRIPTION = (
    "Scripts and a guide for running Windows Steam games on an Apple silicon Mac, "
    "and optionally streaming them to an Apple TV or iPad."
)


def fold(level, heading, body, open_):
    # Blank lines around the Markdown keep Goldmark from swallowing it into the HTML blocks.
    attr = " open" if open_ else ""
    return f'<details class="h{level}"{attr}>\n<summary>\n\n{"#" * level} {heading}\n\n</summary>\n\n{body.strip()}\n\n</details>'


def section(heading, body):
    steps = re.split(r"^### (.+)$", body, flags=re.M)
    out = [steps[0].strip()]
    for step, text in zip(steps[1::2], steps[2::2]):
        if OPTIONAL_STEP.match(step):
            out.append(fold(3, step, text, False))
        else:
            out.append(f"### {step}\n\n{text.strip()}")
    return fold(2, heading, "\n\n".join(p for p in out if p), heading in OPEN)


# The README's "# " title is its pitch; the page uses the site's title and DESCRIPTION instead.
rest = README.split("\n", 1)[1]
chunks = re.split(r"^## (.+)$", rest, flags=re.M)
parts = [chunks[0].strip()] + [section(h, b) for h, b in zip(chunks[1::2], chunks[2::2])]

page = f'---\ndescription: "{DESCRIPTION}"\n---\n\n' + "\n\n".join(parts) + "\n"
content = SITE / "content"
content.mkdir(exist_ok=True)
(content / "_index.md").write_text(page)
