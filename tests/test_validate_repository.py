import tempfile
import unittest
from pathlib import Path

from scripts.validate_repository import (
    find_markdown_links,
    slugify_heading,
    validate_diagram_inventory,
)


class RepositoryValidationTests(unittest.TestCase):

    def test_valid_local_link(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "README.md").write_text("[Guide](guide.md)", encoding="utf-8")
            (root / "guide.md").write_text("# Guide", encoding="utf-8")
            checked, broken = find_markdown_links(root)
            self.assertEqual(checked, 1)
            self.assertEqual(broken, [])

    def test_broken_local_link(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "README.md").write_text("[Missing](missing.md)", encoding="utf-8")
            checked, broken = find_markdown_links(root)
            self.assertEqual(checked, 1)
            self.assertEqual(len(broken), 1)

    def test_external_link_is_ignored(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "README.md").write_text(
                "[External](https://example.com)", encoding="utf-8"
            )
            checked, broken = find_markdown_links(root)
            self.assertEqual(checked, 0)
            self.assertEqual(broken, [])

    def test_valid_heading_anchor(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "README.md").write_text(
                "[Section](guide.md#installation)", encoding="utf-8"
            )
            (root / "guide.md").write_text(
                "# Installation", encoding="utf-8"
            )
            checked, broken = find_markdown_links(root)
            self.assertEqual(checked, 1)
            self.assertEqual(broken, [])

    def test_broken_heading_anchor(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "README.md").write_text(
                "[Missing](guide.md#unknown)", encoding="utf-8"
            )
            (root / "guide.md").write_text("# Installation", encoding="utf-8")
            _, broken = find_markdown_links(root)
            self.assertEqual(len(broken), 1)

    def test_heading_slug(self):
        self.assertEqual(slugify_heading("Installation Guide"), "installation-guide")

    def test_diagram_inventory(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "sample.mmd").write_text("flowchart TD\n A --> B\n", encoding="utf-8")
            (root / "sample.png").write_bytes(b"png")
            (root / "sample.svg").write_text("<svg/>", encoding="utf-8")
            count, errors = validate_diagram_inventory(root)
            self.assertEqual(count, 1)
            self.assertEqual(errors, [])

    def test_missing_diagram_asset(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "sample.mmd").write_text("flowchart TD\n A --> B\n", encoding="utf-8")
            count, errors = validate_diagram_inventory(root)
            self.assertEqual(count, 1)
            self.assertEqual(len(errors), 2)


if __name__ == "__main__":
    unittest.main()
