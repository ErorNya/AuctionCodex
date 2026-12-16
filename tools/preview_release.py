"""Preview the prepared release notes and bilingual Discord card offline. Use --check for counts only."""

import argparse
import datetime
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import devflow  # noqa: E402
import discord_announce as discord  # noqa: E402
import release_notes  # noqa: E402


def preview(changelog, version, announcement, repository=discord.REPO):
    """Stamp a copy exactly as the release command does, or check a version already stamped."""
    if not devflow.SEMVER.fullmatch(version):
        raise ValueError("Invalid version")
    headings = re.findall(r"^## \[([^]]+)\]", changelog, re.M)
    if version not in headings:
        if not devflow.unreleased(changelog):
            raise ValueError("No Unreleased notes to prepare")
        previous = devflow.released_before(changelog, version)
        changelog = devflow.stamp_changelog(changelog, version, previous, datetime.date.today().isoformat())
    elif headings.count(version) != 1:
        raise ValueError("Duplicate changelog section")
    versions = [v for v, _ in discord.releases(changelog)]
    if version not in versions:
        raise ValueError("Missing dated changelog section")
    notes = release_notes.render(changelog, version, repository)
    base = f"https://github.com/{repository}"
    tag = f"v{version}"
    if "-" in version:
        for anchor in ("current-beta-checklist", "beta-testing"):
            url = f"{base}/blob/{tag}/docs/testing.md#{anchor}"
            if f"]({url})" not in notes or f'id="{anchor}"' not in (ROOT / "docs/testing.md").read_text(encoding="utf-8"):
                raise ValueError(f"Missing beta guide link or anchor {anchor}")

    written = discord.highlights(announcement)
    if any(not written.get(lang) or not all(written[lang]) for lang in ("EN", "UA")):
        raise ValueError("Provide nonempty EN and UA highlights")
    payload = discord.message(changelog, version, written, repository)
    embed, = payload["embeds"]
    row, = payload["components"]
    buttons = row["components"]
    if len(embed["description"]) > 4096 or len(embed["title"]) > 256:
        raise ValueError("Discord embed too long")
    if payload["allowed_mentions"] != {"parse": []}:
        raise ValueError("Discord mentions must be disabled")
    release = f"{base}/releases/tag/{tag}"
    expected = [f"{base}/releases/download/{tag}/AuctionCodex-{version}.zip", release,
                f"{base}/releases", f"{base}/blob/{tag}/docs/user-guide.md"]
    older = versions[versions.index(version) + 1:]
    previous = next((v for v in older if "-" in version or "-" not in v), None)
    if previous:
        expected.append(f"{base}/releases/tag/v{previous}")
    if embed["url"] != release or [b["url"] for b in buttons] != expected:
        raise ValueError("Incorrect release link or button count")
    if any(b["style"] != 5 or not 1 <= len(b["label"]) <= 80 or len(b["url"]) > 512 for b in buttons):
        raise ValueError("Invalid Discord link button")
    return notes, payload


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--version", default=devflow.current_version())
    parser.add_argument("--repository", default=discord.REPO)
    parser.add_argument("--check", action="store_true", help="Print only the validation summary")
    args = parser.parse_args()
    version = args.version
    if not devflow.SEMVER.fullmatch(version):
        parser.error("Invalid version")
    try:
        announcement = (ROOT / ".github/announcements" / f"{version}.md").read_text(encoding="utf-8")
        notes, payload = preview(devflow.CHANGELOG.read_text(encoding="utf-8"), version, announcement, args.repository)
    except (ValueError, OSError) as exc:
        parser.error(str(exc))
    if args.check:
        highlights = discord.highlights(announcement)
        print(f"Preview v{version}, {len(notes)} characters, {len(highlights['EN'])} EN and "
              f"{len(highlights['UA'])} UA highlights, {len(payload['components'][0]['components'])} links")
    else:
        card = json.dumps(payload, ensure_ascii=False, indent=2)
        sys.stdout.buffer.write(f"{notes}\n{card}\n".encode("utf-8"))


if __name__ == "__main__":
    main()
