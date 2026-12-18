"""The names players see for a version: the addon's 3.4.0 is "0x34", Forever Flip Sync's "0xAB".

Forever Flip Sync owns the rule (addon_update.py: brand, sync_brand), because it ships it to
players; the release tools (devflow, promo, discord_announce) read it from the Sync checkout
(sync_repo.py says where). The addon has the same rule in Lua (Core/Util.lua: U.brand); tests in
both repositories check that they agree."""

from __future__ import annotations

import importlib.util
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from sync_repo import sync_folder  # noqa: E402

_sync = sync_folder()
_spec = _sync and importlib.util.spec_from_file_location("ff_sync_addon_update", _sync / "addon_update.py")
if not _spec or not _spec.loader or not (_sync / "addon_update.py").is_file():
    raise ImportError(f"Forever Flip Sync is not found ({_sync or '../sync'}): check it out there or set FF_SYNC")
_module = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_module)

brand = _module.brand
sync_brand = _module.sync_brand
