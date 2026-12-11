#!/usr/bin/env python3
"""Validate Markdown links and Mermaid diagram inventory."""

from pathlib import Path
from urllib.parse import unquote, urlsplit
import re
import sys

LINK_PATTERN = re.compile(r'!?\[([^\]]*)\]\(([^)]+)\)')
HEADING_PATTERN = re.compile(r'^\s{0,3}(#{1,6})\s+(.+?)\s*#*\s*$')
SUPPORTED_DIAGRAMS = (
    "flowchart", "graph", "sequenceDiagram", "classDiagram",
    "stateDiagram", "erDiagram", "journey", "gantt",
    "pie", "gitGraph", "mindmap", "timeline",
)


def slugify_heading(text):
    text = re.sub(r'<[^>]+>', '', text)
    text = re.sub(r'[`*_~]', '', text)
    text = text.strip().lower()
    text = re.sub(r'[^\w\- ]', '', text)
    return re.sub(r'\s+', '-', text)


def find_markdown_links(root):
    broken = []
    checked = 0

    for markdown_file in sorted(root.rglob("*.md")):
        if any(part.startswith(".") for part in markdown_file.relative_to(root).parts):
            continue

        content = markdown_file.read_text(encoding="utf-8", errors="replace")

        for match in LINK_PATTERN.finditer(content):
            raw_target = match.group(2).strip().split()[0].strip("<>")
            parsed = urlsplit(raw_target)

            if parsed.scheme or parsed.netloc:
                continue

            target = unquote(parsed.path)
            if not target and not parsed.fragment:
                continue

            destination = (markdown_file.parent / target).resolve() if target else markdown_file.resolve()
            checked += 1

            if not destination.exists():
                broken.append((markdown_file.relative_to(root), raw_target))
                continue

            if parsed.fragment and destination.suffix.lower() == ".md":
                headings = set()
                for line in destination.read_text(encoding="utf-8", errors="replace").splitlines():
                    heading = HEADING_PATTERN.match(line)
                    if heading:
                        headings.add(slugify_heading(heading.group(2)))

                if unquote(parsed.fragment).lower() not in headings:
                    broken.append((markdown_file.relative_to(root), raw_target))

    return checked, broken


def validate_diagram_inventory(root):
    sources = {p.stem for p in root.glob("*.mmd")}
    pngs = {p.stem for p in root.glob("*.png")}
    svgs = {p.stem for p in root.glob("*.svg")}

    errors = []
    for stem in sorted(sources - pngs):
        errors.append(f"Missing PNG for {stem}.mmd")
    for stem in sorted(sources - svgs):
        errors.append(f"Missing SVG for {stem}.mmd")
    for stem in sorted((pngs | svgs) - sources):
        errors.append(f"Diagram asset has no Mermaid source: {stem}")

    for source in sorted(root.glob("*.mmd")):
        content = source.read_text(encoding="utf-8", errors="replace").lstrip()
        if not any(content.startswith(kind) for kind in SUPPORTED_DIAGRAMS):
            errors.append(f"Unsupported or missing Mermaid declaration: {source.name}")

    return len(sources), errors


def main():
    root = Path(__file__).resolve().parents[1]
    checked, broken = find_markdown_links(root)
    diagram_count, diagram_errors = validate_diagram_inventory(root)

    print(f"Markdown links checked: {checked}")
    print(f"Broken links or anchors: {len(broken)}")
    for source, target in broken:
        print(f"BROKEN: {source} -> {target}")

    print(f"Mermaid sources: {diagram_count}")
    print(f"Diagram inventory errors: {len(diagram_errors)}")
    for error in diagram_errors:
        print(f"DIAGRAM ERROR: {error}")

    return 1 if broken or diagram_errors else 0


if __name__ == "__main__":
    sys.exit(main())
