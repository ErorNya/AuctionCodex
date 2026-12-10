"""The names players see for a version: the addon's 3.4.0 is "0x34", Auction Codex Sync's "0xAB".

The release tools (devflow, promo, discord_announce) name versions with these. The addon has the
same rule in Lua (Core/Util.lua: U.brand), and the Sync helper in its own repository
(addon_update.py: brand, sync_brand); tests check that all three agree."""

from __future__ import annotations

import re


def _branded(text) -> tuple | None:
    """(number from 0x34 on, patch, suffix) of a version that has a name, else None."""
    m = re.match(r"^v?(\d)\.(\d)\.(\d+)(.*)$", str(text))
    if not m or int(m[1] + m[2]) < 34:
        return None
    beta = re.match(r"^-beta\.(\d+)$", m[4])  # 3.5.0-beta.1 is "0x35b", the next one "0x35b2"
    rest = m[4] if not beta else "b" if beta[1] == "1" else "b" + beta[1]
    return int(m[1] + m[2]), m[3], rest


def brand(version) -> str:
    """The addon's version as players see it: 3.4.0 is "0x34", up to "0x99"."""
    found = _branded(version)
    if not found:
        return str(version)
    number, patch, rest = found
    return f"0x{number}" + (f".{patch}" if patch != "0" else "") + rest


def sync_brand(version) -> str:
    """The Sync helper's version as players see it: 3.4.0 is "0xAB", 3.5.0 "0xAC", up to "0xZZ"."""
    found = _branded(version)
    if not found:
        return str(version)
    number, patch, rest = found
    high, low = divmod(number - 34 + 1, 26)
    return f"0x{chr(65 + high)}{chr(65 + low)}" + (f".{patch}" if patch != "0" else "") + rest
