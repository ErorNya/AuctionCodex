"""The release announcement in Discord: a card in both languages with download buttons.

    python tools/discord_announce.py --version 3.5.0-beta.1 --dry-run        # print what would be sent
    python tools/discord_announce.py --version 3.5.0-beta.1                  # post it
    python tools/discord_announce.py --version 3.5.0-beta.1 --edit 12345     # rewrite a posted message

The webhook is read from DISCORD_RELEASE_WEBHOOK; without it nothing is sent. The bullet points come
from .github/announcements/<version>.md (lines under "## EN" and "## UA"); without that file the
English ones are the headlines of the version's CHANGELOG.md section.
"""

import argparse
import json
import os
import pathlib
import re
import sys
import urllib.error
import urllib.parse
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
from version_names import brand, sync_brand  # noqa: E402
from promo import REPO, headlines  # noqa: E402
from release_notes import render  # noqa: E402

BETA_COLOR, STABLE_COLOR = 11836671, 16102702

# Keep release webhook messages in the same visual identity as the server.  The
# URL is configurable because Discord changes the CDN hash when the server icon
# is replaced.  A deployment can set DISCORD_RELEASE_AVATAR_URL to the current
# CDN URL without changing the release script.
DEFAULT_RELEASE_AVATAR_URL = (
    "https://cdn.discordapp.com/icons/1579749458936070256/"
    "39ebaf5138e30ce8af2de4dc5ff96491.png?size=128"
)


def release_avatar_url() -> str:
    """Return the public Forever Flip avatar used by new webhook posts."""
    return os.environ.get("DISCORD_RELEASE_AVATAR_URL", DEFAULT_RELEASE_AVATAR_URL)


def post_payload(payload: dict) -> dict:
    """Add the stable release identity to a new webhook payload."""
    return {
        "username": "Forever Flip Releases",
        "avatar_url": release_avatar_url(),
        **payload,
    }


def highlights(text: str) -> dict:
    """{"EN": [line], "UA": [line]} from an announcement file."""
    found, language = {}, None
    for line in text.splitlines():
        heading = re.match(r"^##\s+(EN|UA)\s*$", line)
        if heading:
            language = heading.group(1)
        elif language and line.startswith("- "):
            found.setdefault(language, []).append(line[2:].strip())
    return found


def releases(changelog: str) -> list:
    """[(version, date)] of the changelog's dated sections, newest first."""
    return re.findall(r"^## \[(\d[^]]*)\] - (\d{4}-\d{2}-\d{2})", changelog, re.MULTILINE)


def message(changelog: str, version: str, written: dict, repository: str = REPO) -> dict:
    beta = "-" in version
    tag = f"v{version}"
    base = f"https://github.com/{repository}"
    listed = releases(changelog)
    versions = [v for v, _ in listed]
    older = versions[versions.index(version) + 1 :] if version in versions else []
    # A stable release points back to the stable one before it, not to its own betas.
    previous = next((v for v in older if beta or "-" not in v), None)

    english = written.get("EN")
    if not english:
        news = headlines(render(changelog, version, repository))
        english = (news.get("Added") or news.get("Fixed") or [])[:5] or ["See the changelog."]
    ukrainian = written.get("UA") or ["Список змін — за кнопкою «Release notes»."]

    def block(title, lines):
        return "\n".join([f"**{title}**"] + [f"• {line}" for line in lines])

    kind = ("Beta · for testing", "Бета · для тестування") if beta else ("Stable release", "Стабільний реліз")
    footer = ["Beta / Бета" if beta else "Stable / Стабільний реліз", dict(listed).get(version), f"GitHub {brand(version)}"]
    buttons = [
        (f"Download {brand(version)}", f"{base}/releases/download/{tag}/ForeverFlip-{version}.zip"),
        ("Release notes", f"{base}/releases/tag/{tag}"),
        ("All releases", f"{base}/releases"),
        ("User guide", f"{base}/blob/{tag}/docs/user-guide.md"),
    ]
    if previous:
        buttons.append((f"Previous {brand(previous)}", f"{base}/releases/tag/v{previous}"))
    return {
        "allowed_mentions": {"parse": []},
        "embeds": [
            {
                "title": f"Forever Flip {brand(version)} + Sync {sync_brand(version)}",
                "url": f"{base}/releases/tag/{tag}",
                "description": block(f"EN · {kind[0]}", english) + "\n\n" + block(f"UA · {kind[1]}", ukrainian),
                "color": BETA_COLOR if beta else STABLE_COLOR,
                "footer": {"text": " · ".join(part for part in footer if part)},
            }
        ],
        # Link buttons (style 5) are the only components a channel webhook may send.
        "components": [{"type": 1, "components": [{"type": 2, "style": 5, "label": l, "url": u} for l, u in buttons]}],
    }


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def send(webhook: str, payload: dict, edit: str | None = None) -> int:
    url = urllib.parse.urlsplit(webhook)
    if (
        url.scheme != "https"
        or url.hostname != "discord.com"
        or url.username
        or url.password
        or url.port is not None
        or url.query
        or url.fragment
        or not re.fullmatch(r"/api/webhooks/[0-9]+/[A-Za-z0-9_-]+", url.path)
    ):
        raise ValueError("Invalid Discord webhook configuration.")
    target = webhook + (f"/messages/{int(edit)}" if edit else "") + "?with_components=true"
    if not edit:
        payload = post_payload(payload)
    request = urllib.request.Request(
        target,
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json", "User-Agent": "ForeverFlip-Release/1.0"},
        method="PATCH" if edit else "POST",
    )
    with urllib.request.build_opener(NoRedirect).open(request, timeout=20) as response:
        return response.status


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--version", required=True)
    parser.add_argument("--repository", default=REPO)
    parser.add_argument("--edit", metavar="MESSAGE_ID", help="rewrite this message of the same webhook")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args(argv)
    written = ROOT / ".github" / "announcements" / f"{args.version}.md"
    payload = message(
        (ROOT / "CHANGELOG.md").read_text(encoding="utf-8"),
        args.version,
        highlights(written.read_text(encoding="utf-8")) if written.exists() else {},
        args.repository,
    )
    if args.dry_run:
        sys.stdout.buffer.write(json.dumps(payload, ensure_ascii=False, indent=2).encode("utf-8") + b"\n")
        return 0
    webhook = os.environ.get("DISCORD_RELEASE_WEBHOOK", "")
    if not webhook:
        print("Discord announcement skipped: webhook secret is not configured.")
        return 0
    try:
        print("Discord announcement sent:", send(webhook, payload, args.edit))
    except ValueError as error:
        sys.exit(str(error))
    except urllib.error.HTTPError as error:
        sys.exit(f"Discord announcement failed: HTTP {error.code}")
    except (urllib.error.URLError, TimeoutError, OSError):
        sys.exit("Discord announcement failed: connection error")
    return 0


if __name__ == "__main__":
    sys.exit(main())
