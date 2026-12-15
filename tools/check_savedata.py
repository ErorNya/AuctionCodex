"""Checks the real saved data against rules the made-up data of the tests cannot break.

Reads saved data and the installed community and official price packs in the simulator without writing.
A language of gear names that matched no lot filled the Deals page with finds that vanished at their
check; no test could see it, because no test holds your data.

    python tools/check_savedata.py [game folder]     default: ACX_GAME / acx.game, as devflow.py

Exit code 1 when a rule is broken. The times are this PC's in the simulator: compare runs, not frames.
"""

from __future__ import annotations

import pathlib
import re
import sys
import time

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent / "tests"))
import devflow  # noqa: E402
import savedata  # noqa: E402

# Milliseconds. Logging in and out may take a moment; one frame of the shared import may not.
BUDGET = {"login": 700, "import frame": 100, "logout": 2500}


def client_locale(game: pathlib.Path) -> str:
    config = game / "WTF" / "Config.wtf"
    if config.is_file():
        found = re.search(r'SET textLocale "(\w+)"', config.read_text(encoding="utf-8", errors="replace"))
        if found:
            return found.group(1)
    return "enUS"


def check(game: pathlib.Path, saved: pathlib.Path) -> tuple[list[str], list[str]]:
    """(what was found, what is wrong) for one account's saved data."""
    from lupa import lua51
    from test_addon import toc_files

    notes: list[str] = []
    broken: list[str] = []
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute((HERE.parent / "tests" / "mock.lua").read_text(encoding="utf-8"))
    # The official pack extends the community table. Keep the packs in their own Lua
    # environment with just the helpers the generated data uses.
    load_pack = lua.eval("""function(text, name)
        local env = { AuctionCodexShared = AuctionCodexShared, type = type, ipairs = ipairs, tonumber = tonumber }
        setfenv(assert(loadstring(text, name)), env)()
        AuctionCodexShared = env.AuctionCodexShared
    end""")
    for name in ("AuctionCodex_Shared", "AuctionCodex_Official"):
        pack = game / "Interface" / "AddOns" / name / "Data.lua"
        if pack.is_file():
            load_pack(pack.read_text(encoding="utf-8-sig"), name)
            notes.append(f"loaded {name}")
    for path in toc_files():
        lua.execute(path.read_text(encoding="utf-8"))

    def timed(name: str, code: str) -> None:
        start = time.perf_counter()
        lua.execute(code)
        took = 1000 * (time.perf_counter() - start)
        notes.append(f"{name}: {took:.0f} ms")
        if took > BUDGET.get(name, float("inf")):
            broken.append(f"{name} took {took:.0f} ms, over the budget of {BUDGET[name]} ms")

    notes.append(f"saved data: {saved.stat().st_size / 1048576:.1f} MB")
    timed("reading the file", saved.read_text(encoding="utf-8", errors="replace"))
    if not lua.eval("AuctionCodexData ~= nil"):
        broken.append("the file holds no AuctionCodexData")
        return notes, broken
    locale = client_locale(game)
    lua.globals().CLIENT_LOCALE = locale
    lua.globals().debugprofilestop = lambda: time.perf_counter() * 1000
    lua.execute("""
        GetLocale = function() return CLIENT_LOCALE end
        local newest = 0
        for scope, market in pairs(AuctionCodexData.markets or {}) do
            local last = market.last
            if last and (last.at or 0) > newest then
                newest, HOUSE = last.at, scope
            end
        end
        -- Import checks use the realm as well as the house. The mock realm would
        -- reject otherwise valid prices for the player's own auction houses.
        local realm = HOUSE and HOUSE:match("^(.+)%-[^%-]+$")
        if realm then
            local name, hc = realm:gsub(" %(HC%)$", "")
            GetRealmName = function() return name end
            AuctionCodex.Engine.hardcore = function() return hc > 0 end
        end
        if AuctionCodexShared then
            newest = math.max(newest, AuctionCodexShared.generated or 0)
            for _, at in pairs(AuctionCodexShared.official or {}) do
                newest = math.max(newest, at)
            end
        end
        if newest > 0 then now = newest end
    """)
    timed("login", "fire('ADDON_LOADED', 'AuctionCodex'); if HOUSE then AuctionCodex.Engine.scope = function() return HOUSE end end")

    worst = 0.0
    for _ in range(20000):
        if not lua.eval("AuctionCodex.Raw.job ~= nil"):
            break
        start = time.perf_counter()
        lua.execute("AuctionCodex.Raw.step()")
        worst = max(worst, 1000 * (time.perf_counter() - start))
    if lua.eval("AuctionCodex.Raw.job ~= nil"):
        broken.append("shared import did not finish in 20000 frames")
    notes.append(f"shared import, slowest frame: {worst:.0f} ms")
    if worst > BUDGET["import frame"]:
        broken.append(f"a frame of the shared import took {worst:.0f} ms, over {BUDGET['import frame']} ms")

    # The house of the newest scan, as the client plays it now; another one may have been scanned
    # with the client in another language.
    lua.execute("if HOUSE then AuctionCodex.Scan.restore(HOUSE) end")
    result = lua.eval("""(function()
        local F, U = AuctionCodex, AuctionCodex.Util
        local out = {}
        for scope, market in pairs(AuctionCodexData.markets or {}) do
            local history, last = market.history or {}, market.last
            local entries, foreign, fresh = 0, 0, 0
            for key, h in pairs(history) do
                entries = entries + 1
                if U.otherLanguage(key) then
                    foreign = foreign + 1
                    if last and h.scan and h.scan.at == last.at then
                        fresh = fresh + 1
                    end
                end
            end
            -- What the Deals page would list. A vendor deal needs no history: the merchant's price.
            local deals, unknown = 0, {}
            if scope == HOUSE then
                for _, d in ipairs(F.Deals.list) do
                    deals = deals + 1
                    local h = history[d.key]
                    if d.mode == "flip" and not (h and (h.scan or h.community or h.shared)) then
                        unknown[#unknown + 1] = d.key
                    end
                end
            end
            out[#out + 1] = { scope = scope, entries = entries, foreign = foreign, fresh = fresh,
                current = scope == HOUSE, deals = deals, unknown = #unknown, unknownKey = unknown[1],
                limit = F.Data.SAVE_LIMIT }
        end
        table.sort(out, function(a, b) return a.scope < b.scope end)
        return out
    end)()""")

    total, limit = 0, 0
    for i in range(1, len(result) + 1):
        m = result[i]
        total += m.entries
        limit = m.limit
        notes.append(f"{m.scope}: {m.entries} price entries, "
                     f"{m.foreign} gear entries in another language (ignored)"
                     + (f", {m.deals} deals listed" if m.current else ""))
        if m.current and m.fresh:
            broken.append(f"{m.scope}: {m.fresh} gear entries of the newest scan are not in the client's "
                          f"language ({locale})")
        if m.unknown:
            broken.append(f"{m.scope}: {m.unknown} resale deals have no price data, for example {m.unknownKey}")
    if limit and total > limit:
        broken.append(f"{total} price entries, over the {limit} the addon keeps")

    timed("logout", "AuctionCodex.Raw.stopImport(); AuctionCodex.Data.fitSave(AuctionCodexData, AuctionCodexRaw)")
    return notes, broken


def main(args: list[str]) -> int:
    game = pathlib.Path(args[0]) if args else devflow.game_folder()
    if not game:
        print("WoW Forever not found (set ACX_GAME or git config acx.game)")
        return 1
    files = [f for f in savedata.saved_files(game) if f.name == "AuctionCodex.lua"]
    if not files:
        print("no saved Auction Codex data found under", game / "WTF")
        return 1
    failed = 0
    for saved in files:
        print(f"account {saved.parent.parent.name}")
        notes, broken = check(game, saved)
        for line in notes:
            print("  " + line)
        for line in broken:
            print("  BROKEN: " + line)
        failed += len(broken)
    print("all rules hold" if not failed else f"{failed} rule(s) broken")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
