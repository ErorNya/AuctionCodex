r"""Where the Forever Flip Sync repository is checked out.

Sync lives in its own repository but is released under the addon's version, from the same tag.
It is looked for in FF_SYNC (or `git config ff.sync`), beside this repository (..\sync, the
usual layout) and inside it (sync\, where the release workflow checks it out)."""

from __future__ import annotations

import os
import pathlib
import subprocess

ROOT = pathlib.Path(__file__).resolve().parent.parent
HELPER = "foreverflip_sync.py"


def sync_folder() -> pathlib.Path | None:
    """The Sync checkout. A folder named in FF_SYNC or ff.sync is returned as it is, even without
    the helper, so that a wrong name is reported instead of another checkout being used; otherwise
    the first usual place that holds it, or None."""
    given = os.environ.get("FF_SYNC")
    if not given:
        out = subprocess.run(["git", "config", "--get", "ff.sync"], cwd=ROOT, capture_output=True,
                             text=True, encoding="utf-8", errors="replace")
        given = out.stdout.strip()
    if given:
        return pathlib.Path(given).resolve()
    for place in (ROOT.parent / "sync", ROOT / "sync"):
        if (place / HELPER).is_file():
            return place.resolve()
    return None
