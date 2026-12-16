"""Packages the addon into a release archive.

Usage:
    python tools/build.py [--output dist] [--skip-tests]

The archive contains the AuctionCodex/ folder (the TOC, every file it loads and the licence) and
ForeverFlip/, a TOC only, which keeps the saved variables of the addon's old name so the addon can
take them over and the old addon's code is no longer loaded. It can be unpacked straight into
Interface/AddOns. Before packaging the script checks that:

* every file listed in the TOC exists and no stray .lua file is left out of it;
* the TOC version matches F.version in Util.lua and the Sync helper's VERSION;
* the automated tests pass (unless --skip-tests is given).

It prints the archive path and its SHA-256 checksum (GitHub shows the same one on the release page).
"""

from __future__ import annotations

import argparse
import hashlib
import pathlib
import re
import subprocess
import sys
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
from sync_repo import HELPER, sync_folder  # noqa: E402

ADDON = ROOT / "AuctionCodex"
TOC = ADDON / "AuctionCodex.toc"
OLD_TOC = ROOT / "ForeverFlip" / "ForeverFlip.toc"  # the old name's folder: a TOC only
UTIL = ADDON / "Core" / "Util.lua"


def package_documents() -> list[pathlib.Path]:
    """Files outside the addon tree copied by basename to both the ZIP and local installs."""
    documents = [ROOT / name for name in ("LICENSE", "NOTICE.md", "README.md", "CHANGELOG.md")]
    documents.append(ROOT / "tools" / "icons" / "svg" / "LICENSE-lucide.txt")
    for path in documents:
        if not path.is_file():
            raise FileNotFoundError(f"Missing package document: {path}")
    return documents


def fail(message: str) -> None:
    print(f"build: {message}", file=sys.stderr)
    sys.exit(1)


def read_toc() -> tuple[str, list[str]]:
    version = None
    files = []
    for raw in TOC.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line:
            continue
        if line.startswith("##"):
            match = re.match(r"##\s*Version:\s*(\S+)", line)
            if match:
                version = match.group(1)
            continue
        if line.startswith("#"):
            continue
        # The TOC writes folders with the game's "\\"; the archive and the file system take "/".
        files.append(line.replace("\\", "/"))
    if not version:
        fail("the TOC has no '## Version:' line")
    return version, files


def check_sources(version: str, files: list[str]) -> None:
    for name in files:
        if not (ADDON / name).is_file():
            fail(f"the TOC lists {name}, which does not exist")
    listed = {name.lower() for name in files}
    for path in ADDON.rglob("*.lua"):
        rel = path.relative_to(ADDON).as_posix()
        if rel.startswith("Libs/"):
            continue  # embedded libraries, loaded by Libs/Libs.xml
        if rel.lower() not in listed:
            fail(f"{rel} is not listed in the TOC")
    util = UTIL.read_text(encoding="utf-8")
    match = re.search(r'F\.version\s*=\s*"([^"]+)"', util)
    if not match or match.group(1) != version:
        fail(f"F.version in Core/Util.lua does not match the TOC version {version}")
    # Sync is built from the same tag, in its own repository: its version has to match too.
    sync = sync_folder()
    if sync is None or not (sync / HELPER).is_file():
        print(f"build: the Sync repository is not found ({sync or '../sync'}, or set ACX_SYNC): "
              "its version is not checked")
        return
    helper = re.search(r'^VERSION = "([^"]+)"', (sync / HELPER).read_text(encoding="utf-8"), re.M)
    if not helper or helper.group(1) != version:
        fail(f"VERSION in {sync / HELPER} does not match the TOC version {version}")


def run_tests() -> None:
    result = subprocess.run(
        [sys.executable, "-m", "unittest", "discover", "-s", "tests", "-p", "test_*.py"],
        cwd=ROOT,
    )
    if result.returncode != 0:
        fail("tests failed")


def archive_entry(name: str) -> zipfile.ZipInfo:
    info = zipfile.ZipInfo(name, date_time=(2026, 1, 1, 0, 0, 0))
    info.create_system = 3  # Store the Unix mode below consistently on Windows as well.
    info.compress_type = zipfile.ZIP_DEFLATED
    info.external_attr = 0o644 << 16
    return info


def package(version: str, files: list[str], output: pathlib.Path) -> pathlib.Path:
    output.mkdir(parents=True, exist_ok=True)
    archive = output / f"AuctionCodex-{version}.zip"
    # WindowsPath sorts without case. Keep TOC load order and sort discovered paths by exact spelling.
    def ordered(paths):
        return sorted(paths, key=lambda p: p.relative_to(ADDON).parts)

    entries = [TOC] + [ADDON / name for name in files] + ordered(ADDON.glob("*.xml")) + package_documents()
    # Pictures, the AddOns list icon, and the fonts with their Inter and Cascadia licences.
    # Media's Carlito files are only the renderer's.
    entries += ordered((ADDON / "Media").glob("*.tga")) + ordered((ADDON / "Media").glob("Inter-*"))
    entries += ordered((ADDON / "Media").glob("Codex-*.ttf"))
    entries += ordered((ADDON / "Media").glob("Cascadia*"))
    entries += ordered(p for p in (ADDON / "Libs").rglob("*") if p.is_file() and p.name != "Libs.xml")
    with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as zf:
        for path in entries:
            inner = path.relative_to(ADDON).as_posix() if ADDON in path.parents else path.name
            zf.writestr(archive_entry(f"AuctionCodex/{inner}"), path.read_bytes())
        zf.writestr(archive_entry(f"ForeverFlip/{OLD_TOC.name}"), OLD_TOC.read_bytes())
    return archive


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--output", default="dist", help="folder for the archive (default: dist)")
    parser.add_argument("--skip-tests", action="store_true", help="package without running the tests")
    args = parser.parse_args()

    version, files = read_toc()
    check_sources(version, files)
    if not args.skip_tests:
        run_tests()
    archive = package(version, files, ROOT / args.output)
    digest = hashlib.sha256(archive.read_bytes()).hexdigest()
    shown = archive.relative_to(ROOT) if archive.is_relative_to(ROOT) else archive
    print(f"{shown}  sha256 {digest}")


if __name__ == "__main__":
    main()
