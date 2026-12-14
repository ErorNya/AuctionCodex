"""Release documentation sanity checks: local links, versions and the guides' contents."""

from pathlib import Path
import re
import unittest
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parent.parent
LINK = re.compile(r"\]\(([^)\s]+)(?:\s+\"[^\"]*\")?\)")
TOC_VERSION = re.compile(r"^## Version:\s*(\S+)", re.M)
RUNTIME_VERSION = re.compile(r'^F\.version\s*=\s*"([^"]+)"', re.M)


class DocumentationTests(unittest.TestCase):
    def test_release_and_runtime_versions_match_documentation(self):
        toc = (ROOT / "AuctionCodex/AuctionCodex.toc").read_text(encoding="utf-8")
        util = (ROOT / "AuctionCodex/Core/Util.lua").read_text(encoding="utf-8")
        toc_version = TOC_VERSION.search(toc)
        runtime_version = RUNTIME_VERSION.search(util)
        self.assertIsNotNone(toc_version)
        self.assertIsNotNone(runtime_version)
        self.assertEqual(toc_version.group(1), runtime_version.group(1))
        # Field by field (tools/devflow.py DOC_FIELDS): the current release's line and link in
        # README, testing.md and current-work.md. Being somewhere in the text is not enough.
        import importlib.util

        spec = importlib.util.spec_from_file_location("devflow", ROOT / "tools" / "devflow.py")
        flow = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(flow)
        # The guides name the published release: a version written into the addon but not released
        # yet has no changelog section of its own.
        version = toc_version.group(1)
        released = flow.released_before((ROOT / "CHANGELOG.md").read_text(encoding="utf-8"), version)
        if "-" not in version:
            self.assertEqual(flow.doc_problems(released), [])

    def test_repository_markdown_links_point_to_existing_paths(self):
        for doc in sorted(ROOT.rglob("*.md")):
            if any(part in (".git", "dist", "research", ".venv", "node_modules") for part in doc.parts):
                continue
            source = doc.read_text(encoding="utf-8")
            for raw in LINK.findall(source):
                if raw.startswith("#") or re.match(r"^[a-zA-Z][a-zA-Z0-9+.-]*:", raw) or raw.startswith("//"):
                    continue
                path = unquote(raw.split("#", 1)[0].split("?", 1)[0])
                if not path:
                    continue
                target = (doc.parent / path).resolve()
                with self.subTest(doc=doc.relative_to(ROOT).as_posix(), link=raw):
                    self.assertTrue(target.exists(), f"Broken local Markdown link: {doc}: {raw}")

    def test_diagnostics_and_the_beta_links_are_documented(self):
        saved = (ROOT / "docs/saved-data.md").read_text(encoding="utf-8")
        guide = (ROOT / "docs/user-guide.md").read_text(encoding="utf-8")
        testing = (ROOT / "docs/testing.md").read_text(encoding="utf-8")
        for name in ("trace", "traceStats", "traceSlow", "tipSkew", "Server"):
            with self.subTest(saved_field=name):
                self.assertIn(name, saved)
        for command in ("/acx trace", "/acx dev", "/acx stats rollback"):
            with self.subTest(command=command):
                self.assertIn(command, guide)
        # A beta's release notes link these (tools/release_notes.py).
        for anchor in ("current-beta-checklist", "beta-testing", "in-game-checklist"):
            with self.subTest(anchor=anchor):
                self.assertIn(f'<a id="{anchor}"></a>', testing)


if __name__ == "__main__":
    unittest.main()
