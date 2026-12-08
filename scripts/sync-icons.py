"""Refresh the embedded condition symbols from Embark's public navigation."""
import math
import re
import sys
from pathlib import Path
from urllib.parse import urljoin, urlsplit
from urllib.request import urlopen

from lxml import etree, html

SOURCE = "https://arcraiders.com/map-conditions"
SLUG = r"[a-z0-9]+(?:-[a-z0-9]+)*"
SPRITE = Path(__file__).resolve().parents[1] / "TRMNL/src/shared.liquid"
ICON = re.compile(r'<symbol id="arc-icon-(' + SLUG + r')"[^>]*>.*?</symbol>', re.S)
SHAPES = {"g": set(), "path": {"d"}, "circle": {"cx", "cy", "r"}}


def geometry(node):
    if node.tag not in SHAPES:
        raise ValueError(f"Unsupported SVG element: {node.tag}")
    if (node.text or "").strip() or (node.tail or "").strip():
        raise ValueError("Unexpected SVG text")
    attrs = {k: v for k, v in node.items() if k != "data-name"}
    required = SHAPES[node.tag]
    if not required <= attrs.keys() or attrs.keys() - required - {"fill", "fill-rule"}:
        raise ValueError(f"Unsupported attributes on SVG {node.tag}")
    for key, value in attrs.items():
        valid = (
            value in {"currentColor", "none"} if key == "fill" else
            value in {"nonzero", "evenodd"} if key == "fill-rule" else
            re.fullmatch(r"[MmZzLlHhVvCcSsQqTtAa0-9eE+.,\s-]+", value) if key == "d" else
            math.isfinite(float(value))
        )
        if not valid:
            raise ValueError(f"Unsupported SVG {key} value")
    if len(node) and node.tag != "g":
        raise ValueError("Unexpected SVG shape children")
    clean = etree.Element(node.tag, **dict(sorted(attrs.items())))
    clean.extend(geometry(child) for child in node)
    return clean


def extract(page):
    icons = {}
    for link in html.fromstring(page).xpath("//nav//a[@href]"):
        url = urlsplit(urljoin(SOURCE, link.get("href")))
        match = re.fullmatch(r"/map-conditions/(" + SLUG + r")/?", url.path)
        if url.scheme != "https" or url.netloc != "arcraiders.com" or not match:
            continue
        slug = match[1]
        svgs = link.xpath(".//svg")
        if slug == "default" or len(svgs) != 1:
            raise ValueError(f"Expected one official SVG for {slug}")
        source = svgs[0]
        if set(source.keys()) - {"class", "xmlns", "viewbox", "data-name", "aria-hidden", "role", "width", "height"}:
            raise ValueError(f"Unsupported SVG root attributes for {slug}")
        viewbox = " ".join(source.get("viewbox", "").split())
        values = list(map(float, viewbox.split()))
        if len(values) != 4 or not all(map(math.isfinite, values)) or min(values[2:]) <= 0:
            raise ValueError(f"Invalid viewBox for {slug}")
        symbol = etree.Element("symbol", id=f"arc-icon-{slug}", viewBox=viewbox)
        symbol.extend(geometry(child) for child in source)
        if not symbol.xpath(".//path | .//circle"):
            raise ValueError(f"No SVG geometry for {slug}")
        icon = etree.tostring(symbol, encoding="unicode")
        if slug in icons and icons[slug] != icon:
            raise ValueError(f"Conflicting official SVGs for {slug}")
        icons[slug] = icon
    if not icons:
        raise ValueError("No condition SVGs found in Embark's navigation")
    return icons


def refresh(markup, icons):
    before, start, capture = markup.partition("{% capture arc_icons %}")
    block, end, after = capture.partition("{% endcapture %}")
    matches = list(ICON.finditer(block))
    existing = {match[1]: match[0] for match in matches}
    if not start or not end or "default" not in existing or len(matches) != len(existing):
        raise ValueError("Cannot identify the existing ARC icon sprite")

    changes = {}

    def replace(match):
        slug = match[1]
        if slug not in icons:
            return match[0]
        node = etree.fromstring(match[0])
        target = etree.fromstring(icons[slug])
        # Do not rewrite equivalent artwork merely to reorder attributes.
        old = [etree.tostring(geometry(child)) for child in node]
        new = [etree.tostring(child) for child in target]
        if node.get("viewBox") == target.get("viewBox") and old == new:
            return match[0]
        changes[slug] = "Updated"
        return icons[slug]

    block = ICON.sub(replace, block)
    added = sorted(icons.keys() - existing.keys())
    if added:
        if block.count("</defs>") != 1:
            raise ValueError("Cannot locate the end of the sprite")
        block = block.replace("</defs>", "".join(icons[slug] + "\n" for slug in added) + "</defs>")
        changes.update(dict.fromkeys(added, "Added"))
    return before + start + block + end + after, changes


def main():
    with urlopen(SOURCE, timeout=20) as response:
        if response.url != SOURCE or response.headers.get_content_type() != "text/html":
            raise ValueError("Expected HTML from the official Map Conditions page")
        page = response.read(2_000_001)
        if len(page) > 2_000_000:
            raise ValueError("Map Conditions HTML exceeded 2 MB")
    icons = extract(page)
    previous = SPRITE.read_text()
    markup, changes = refresh(previous, icons)
    if changes:
        SPRITE.write_text(markup)
    print(f"Found {len(icons)} official SVGs; {len(changes)} changes.")
    for slug, action in sorted(changes.items()):
        print(f"- {action} `{slug}`")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (ValueError, OSError, etree.Error) as error:
        sys.exit(f"Icon sync aborted: {error}")
