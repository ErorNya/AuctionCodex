"""Development only: replay Auction Codex's buying strategies on saved full scans.

    python tools/backtest.py [--save FILE ...] [--scope SCOPE] [--cut 0.05] [--hours 24]

Reads the raw full scans (AuctionCodexRaw) of one or more saved files, oldest first, and for each
scan asks: what would a strategy have bought here, and did the market take it back afterwards?

  resale   buy the cheapest lots while selling one step under the next lot left (never above the
           usual price) pays the minimum return; sold when later scans show at least that many
           units gone at or under that price
  reset    buy every lot under the usual price to relist at it (Market reset); sold the same way

The usual price of an item in a scan is the 30th percentile of its units by price, as the addon's
own. Units gone between scans count purchases and cancels alike, so "sold" is an upper bound; the
ranking of the settings is what to read. Nothing is written; run it with the game closed or on a copy.
"""

from __future__ import annotations

import argparse
import collections
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import devflow  # noqa: E402

ROIS = (0.1, 0.2, 0.35, 0.5)


def parse_rows(text: str) -> dict[str, list[tuple[float, int]]]:
    """{key: [(unit price, units)]} of the other sellers' lots with a buyout, cheapest first."""
    lots = collections.defaultdict(list)
    for line in text.split("\n"):
        p = line.split(",", 8)
        if len(p) < 8 or not p[0].isdigit():
            continue
        count, buyout = int(p[1] or 0), int(p[2] or 0)
        if count <= 0 or buyout <= 0 or p[6] == "1":
            continue
        kind = p[7]
        if kind == "g":
            continue  # gear versions are told apart by name only; plain items are enough here
        key = ("c:" if kind == "c" else "i:") + p[0]
        lots[key].append((buyout / count, count))
    for rows in lots.values():
        rows.sort()
    return dict(lots)


def usual(rows: list[tuple[float, int]]) -> float | None:
    total = sum(n for _, n in rows)
    seen = 0
    for price, n in rows:
        seen += n
        if seen >= total * 0.3:
            return price
    return None


def resale(rows, roi: float, cut: float):
    """Units, cost and the price to sell at, or None."""
    ref = usual(rows)
    if not ref:
        return None
    units = cost = 0
    exit_ = None
    for i, (price, n) in enumerate(rows):
        nxt = rows[i + 1][0] if i + 1 < len(rows) else ref
        sell = min(ref, nxt) * 0.99
        if sell * (1 - cut) < price * (1 + roi):
            break
        units, cost, exit_ = units + n, cost + price * n, sell
    return (units, cost, exit_) if units else None


def reset(rows, roi: float, cut: float):
    ref = usual(rows)
    if not ref:
        return None
    sell = ref * 0.99
    units = cost = 0
    for price, n in rows:
        if sell * (1 - cut) < price * (1 + roi):
            break
        units, cost = units + n, cost + price * n
    return (units, cost, sell) if units else None


def gone_at(before: list[tuple[float, int]], after: list[tuple[float, int]], price: float) -> int:
    """Units gone between two scans that a buyer took over ours: those listed at or under `price`,
    or, with none there, at the cheapest price above it (a buyer of those would have taken ours,
    which were cheaper, first)."""
    above = [p for p, _ in before if p >= price]
    limit = max(price, min(above)) if above else price
    a = sum(n for p, n in before if p <= limit)
    b = sum(n for p, n in after if p <= limit)
    return max(0, a - b)


def replay(scans: list[tuple[int, dict]], strategy, roi: float, cut: float, hours: float) -> dict:
    """Totals of one strategy and minimum return over the scans: deals, cost, profit if all sold,
    profit of the units the following scans saw go, and the cost of the units left."""
    out = {"deals": 0, "cost": 0.0, "planned": 0.0, "sold": 0.0, "left": 0.0}
    for i, (at, lots) in enumerate(scans):
        for key, rows in lots.items():
            buy = strategy(rows, roi, cut)
            if not buy:
                continue
            units, cost, sell = buy
            each = cost / units
            out["deals"] += 1
            out["cost"] += cost
            out["planned"] += (sell * (1 - cut) - each) * units
            # The lots bought are gone from the market: later scans are compared without them.
            taken, left = units, units
            for j in range(i + 1, len(scans)):
                if scans[j][0] - at > hours * 3600:
                    break
                prev = scans[j - 1][1].get(key, [])
                if j - 1 == i:
                    prev = remove_units(prev, taken)
                gone = gone_at(prev, scans[j][1].get(key, []), sell)
                left -= min(left, gone)
                if left == 0:
                    break
            sold = units - left
            out["sold"] += (sell * (1 - cut) - each) * sold
            out["left"] += each * left
    return out


def remove_units(rows, units):
    out, need = [], units
    for price, n in rows:
        take = min(n, need)
        need -= take
        if n - take:
            out.append((price, n - take))
    return out


def read_scans(saves: list[pathlib.Path], scope: str | None) -> tuple[str, list[tuple[int, dict]]]:
    import lupa.lua51 as lupa

    found: dict[str, dict[int, dict]] = collections.defaultdict(dict)
    for save in saves:
        lua = lupa.LuaRuntime(unpack_returned_tuples=True)
        lua.execute(save.read_text(encoding="utf-8", errors="replace"))
        raw = lua.globals().AuctionCodexRaw
        scans = raw and raw.scans
        if not scans:
            continue
        for i in range(1, len(scans) + 1):
            s = scans[i]
            if s and s.rows and s.at:
                found[str(s.scope)][int(s.at)] = parse_rows(str(s.rows))
    if not found:
        raise SystemExit("no raw full scans in the saved files")
    if scope is None:
        scope = max(found, key=lambda k: len(found[k]))
    if scope not in found:
        raise SystemExit("no scans of %r; houses: %s" % (scope, ", ".join(sorted(found))))
    return scope, sorted(found[scope].items())


def report(scope: str, scans, cut: float, hours: float) -> None:
    print("house %s: %d scans, %s" % (scope, len(scans), ", ".join(str(at) for at, _ in scans[:12])))
    for name, strategy in (("resale", resale), ("reset", reset)):
        print("%s (sold = units gone at or under the price within %g hours):" % (name, hours))
        for roi in ROIS:
            r = replay(scans, strategy, roi, cut, hours)
            print("  min return %3d%%: %5d deals, cost %9.1fg, if all sold %8.1fg, sold %8.1fg, unsold %8.1fg"
                  % (roi * 100, r["deals"], r["cost"] / 1e4, r["planned"] / 1e4, r["sold"] / 1e4, r["left"] / 1e4))


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    p.add_argument("--save", type=pathlib.Path, action="append")
    p.add_argument("--scope")
    p.add_argument("--cut", type=float, default=0.05)
    p.add_argument("--hours", type=float, default=24)
    args = p.parse_args(argv)
    saves = args.save
    if not saves:
        game = devflow.game_folder()
        saves = sorted((game / "WTF" / "Account").glob("*/SavedVariables/AuctionCodex.lua")) if game else []
    if not saves:
        raise SystemExit("no saved file: give --save")
    scope, scans = read_scans(saves, args.scope)
    report(scope, scans, args.cut, args.hours)
    return 0


if __name__ == "__main__":
    sys.exit(main())
