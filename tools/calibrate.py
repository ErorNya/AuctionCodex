"""Offline sales calibration for one house, comparing UTC dates and complete observation windows.

TSM's desktop app downloads region data for WoW Forever into
Interface/AddOns/TradeSkillMaster_AppHelper/AppData.lua: units sold per day, sale rate and the
average sale price over weeks, for the whole region. Forever Flip itself never reads TSM in game
(players do not need any other addon); this tool reads both files on the developer's machine and
reports where Forever Flip's own estimates disagree, to tune the formulas' parameters.

    python tools/calibrate.py [--save FILE] [--official Data.lua] [--prices prices.db]
                              [--scope SCOPE] [--tsm FILE] [--csv FILE] [--forward]

Defaults to the first saved file and the installed official pack. TSM is opt-in. Use trusted
local copies of SavedVariables, which the game rewrites at logout.
"""

from __future__ import annotations

import argparse
import csv
import datetime as dt
import math
import pathlib
import re
import sqlite3
import statistics
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import devflow  # noqa: E402
import savedata  # noqa: E402

ADDON = devflow.ROOT / "ForeverFlip"
MOCK = devflow.ROOT / "tests" / "mock.lua"
BLOCK = re.compile(
    r'LoadData\("([A-Z_]+)","([^"]+)",\[\[return \{downloadTime=(\d+),fields=\{([^}]*)\},data=\{(.*?)\}\}\]\]',
    re.S,
)
# TSM keeps sale rate and sold per day multiplied by 1000 (its tooltip divides them back).
THOUSANDTHS = {"regionSalePercent", "regionSoldPerDay"}
BANDS = ((0, 0.5), (0.5, 2), (2, 10), (10, 50), (50, math.inf))


def tsm_number(text: str) -> int:
    """A TSM base-32 number (values over 6 digits are split in two 30-bit halves, as TSM does)."""
    if len(text) > 6:
        return int(text[-6:], 32) + int(text[:-6], 32) * 2**30
    return int(text, 32)


def read_tsm(path: pathlib.Path) -> dict:
    """{(set, realm): {"at": downloadTime, "items": {itemID: {field: value}}}} for plain item IDs."""
    out = {}
    for name, realm, at, fields, data in BLOCK.findall(path.read_text(encoding="utf-8", errors="replace")):
        names = [f.strip().strip('"') for f in fields.split(",")]
        items = {}
        for row in re.findall(r"\{([^{}]*)\}", data):
            cells = row.split(",")
            if len(cells) != len(names) or not cells[0].isdigit():
                continue  # item strings with bonus IDs, quoted: not plain items
            values = {}
            for field, cell in zip(names[1:], cells[1:]):
                value = tsm_number(cell)
                values[field] = value / 1000 if field in THOUSANDTHS else value
            items[int(cells[0])] = values
        out[(name, realm)] = {"at": int(at), "items": items}
    return out


def toc_files() -> list[pathlib.Path]:
    toc = (ADDON / "ForeverFlip.toc").read_text(encoding="utf-8")
    return [ADDON / line.strip().replace("\\", "/") for line in toc.splitlines()
            if line.strip().endswith(".lua") and not line.startswith("#")]


def load_addon(save: pathlib.Path):
    """The addon's own code over the saved data, in the test client (no ADDON_LOADED: nothing is
    migrated or trimmed, the saved tables are read as they are)."""
    import lupa.lua51 as lupa

    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(MOCK.read_text(encoding="utf-8"))
    lua.execute(save.read_text(encoding="utf-8-sig", errors="replace"))
    for path in toc_files():
        lua.execute(path.read_text(encoding="utf-8"))
    return lua


def addon_estimates(lua, scope: str | None, gear=False) -> tuple[str, list[dict]]:
    """Include numeric gear variants only when the reference distinguishes them."""
    data = lua.globals().ForeverFlipData
    markets = data and data.markets
    if not markets:
        raise SystemExit("no markets in the saved data")
    scopes = {str(k): markets[k] for k in markets.keys()}
    if scope is None:
        scope = max(scopes, key=lambda s: len(list((scopes[s].history or {}).keys())) if scopes[s].history else 0)
    if scope not in scopes:
        raise SystemExit("no house %r; houses: %s" % (scope, ", ".join(sorted(scopes))))
    history = scopes[scope].history
    M, D = lua.globals().ForeverFlip.Market, lua.globals().ForeverFlip.Deals
    lua.globals().ForeverFlip.db = data
    lua.globals().ForeverFlip.Engine.scope = lambda: scope
    rows = []
    for key in history.keys():
        key = str(key)
        if not re.fullmatch(r"[ci]:\d+", key) and not (gear and re.fullmatch(r"g:\d+:#\d+", key)):
            continue  # gear versions have no one TSM price
        h = history[key]
        usual = M.usual(h)
        usual = usual[0] if isinstance(usual, tuple) else usual  # price, time, sharer
        if not usual:
            continue
        at = max(h.scan and h.scan.at or 0, h.sales and h.sales.at or 0, h.flow and h.flow.at or 0)
        sale = D.saleability(key, h, usual, at, 1, history)  # Est./day as the pages show it
        lots = M.lotDemand(h, usual)
        sure = M.confidence(h, usual, 1, at)
        sure = sure[0] if isinstance(sure, tuple) else sure
        low = high = hours = None
        if lots:
            hours = float(lots.hours)
            low, high = M.rateRange(lots.sold, lots.hours)
        rows.append({
            "key": key,
            "at": int(at), "scope": scope, "floor": 0.85 * usual, "sureOne": sure,
            "stale": bool(sale.stale), "salesAt": sale.at,
            "source": ("community" if sale.priorCommunity else "peers" if sale.priorPeers else
                       "siblings" if sale.prior else "lots" if lots else "flow" if sale.known else "unknown"),
            "partial": lots.units - lots.lots if lots else None,
            "whole": lots.lots if lots else None,
            "watched": h.sales.watched if lots else None,
            "localOnly": lots.perDay if lots else None,
            "wholeFull": lots.units * 24 / (hours + M.PRIOR_HOURS) if lots else None,
            "noPrior": lots.sold * 24 / hours if lots else None,
            "id": int(key.split(":")[1]),
            "usual": float(usual),
            "perDay": float(sale.perDay) if sale.known and sale.perDay is not None else None,
            "pairs": float(sale.pairs or 0),
            "hours": hours if lots else sale.hours,
            "low": None if low is None else float(low),  # Est./day's 80% limits
            "high": None if high is None else float(high),
        })
    return scope, rows


def ratio_line(label: str, ratios: list[float]) -> str:
    if not ratios:
        return "%s: no items with both values" % label
    logs = sorted(math.log(r) for r in ratios)

    def q(p):
        return math.exp(logs[min(len(logs) - 1, int(p * len(logs)))])
    return "%s: %d items, median x%.2f, middle half x%.2f..x%.2f" % (
        label, len(ratios), math.exp(statistics.median(logs)), q(0.25), q(0.75))


def spearman(xs: list[float], ys: list[float]) -> float | None:
    if len(xs) < 3:
        return None

    def ranks(v):
        order = sorted(range(len(v)), key=v.__getitem__)
        r = [0.0] * len(v)
        for i, j in enumerate(order):
            r[j] = i
        return r
    rx, ry = ranks(xs), ranks(ys)
    mx, my = statistics.mean(rx), statistics.mean(ry)
    num = sum((a - mx) * (b - my) for a, b in zip(rx, ry))
    den = math.sqrt(sum((a - mx) ** 2 for a in rx) * sum((b - my) ** 2 for b in ry))
    return num / den if den else None


def compare(rows: list[dict], tsm: dict, region: str) -> dict:
    sale = tsm.get(("AUCTIONDB_REGION_SALE", region), {}).get("items", {})
    stat = tsm.get(("AUCTIONDB_REGION_STAT", region), {}).get("items", {})
    joined = []
    for r in rows:
        s, m = sale.get(r["id"]), stat.get(r["id"])
        if not s and not m:
            continue
        joined.append(dict(r,
                           tsmPerDay=s and s.get("regionSoldPerDay") or 0.0,
                           tsmRate=s and s.get("regionSalePercent") or 0.0,
                           tsmSale=s and s.get("regionSale") or 0,
                           tsmMarket=m and m.get("regionMarketValue") or 0))
    known = [j for j in joined if j["perDay"] is not None and j["tsmPerDay"] and not j.get("stale")]
    both = [j for j in known if j["perDay"] > 0]
    ranged = [j for j in known if j["low"] is not None]
    bands = []
    for lo, hi in BANDS:
        v = [j for j in known if lo <= j["tsmPerDay"] < hi]
        nz = [math.log(j["perDay"] / j["tsmPerDay"]) for j in v if j["perDay"] > 0]
        bands.append({
            "band": (lo, hi), "n": len(v),
            "zero": sum(1 for j in v if j["perDay"] == 0),
            "median": math.exp(statistics.median(nz)) if nz else None,
            "sum": sum(j["perDay"] for j in v) / sum(j["tsmPerDay"] for j in v) if v else None,
        })
    hours = sorted(j["hours"] for j in ranged)
    return {
        "items": len(rows),
        "joined": joined,
        "known": len(known),
        "perDay": [j["perDay"] / j["tsmPerDay"] for j in both],
        "bands": bands,
        "hours": statistics.median(hours) if hours else None,
        "inside": sum(1 for j in ranged if j["low"] <= j["tsmPerDay"] <= j["high"]),
        "ranged": len(ranged),
        "perDayRank": spearman([j["perDay"] for j in both], [j["tsmPerDay"] for j in both]),
        "sale": [j["usual"] / j["tsmSale"] for j in joined if j["tsmSale"]],
        "market": [j["usual"] / j["tsmMarket"] for j in joined if j["tsmMarket"]],
        "cold": [j for j in joined if not j["perDay"] and j["tsmPerDay"] >= 1],  # none seen or 0
        "unseen": [j for j in joined if j["perDay"] and j["perDay"] >= 1 and not j["tsmPerDay"]],
    }


def report(scope: str, region: str, result: dict, top: int) -> None:
    print("house %s against TSM %s: %d items with a usual price, %d also in TSM"
          % (scope, region, result["items"], len(result["joined"])))
    if result["hours"] is not None:
        print("sales watched lot by lot: median %.1f decayed hours per item" % result["hours"])
    print("sold per day: %d items with an estimate, %d of them 0" % (result["known"], result["known"] - len(result["perDay"])))
    print(ratio_line("  not 0, ForeverFlip / region", result["perDay"]))
    rank = result["perDayRank"]
    print("  same order of items (Spearman, not 0): %s" % ("%.2f" % rank if rank is not None else "n/a"))
    print("  by the region's daily sales (items, shown as 0, median of the rest, sum / region sum):")
    for b in result["bands"]:
        if b["n"]:
            lo, hi = b["band"]
            print("    %-9s %5d  %3d%%  %s  %s" % (
                "%g-%g" % (lo, hi) if hi < math.inf else "%g+" % lo, b["n"], 100 * b["zero"] // b["n"],
                "x%.2f" % b["median"] if b["median"] else "  -  ", "x%.2f" % b["sum"]))
    if result["ranged"]:
        print("  region's figure inside Est./day's 80%% limits: %d%% of %d items"
              % (100 * result["inside"] // result["ranged"], result["ranged"]))
    print(ratio_line("usual price / region sale price", result["sale"]))
    print(ratio_line("usual price / region market value", result["market"]))
    print("no Forever Flip sales yet, region sells 1+/day: %d items" % len(result["cold"]))
    print("Forever Flip sees 1+/day, region none: %d items" % len(result["unseen"]))
    far = sorted((j for j in result["joined"] if j["tsmSale"]),
                 key=lambda j: -abs(math.log(j["usual"] / j["tsmSale"])))[:top]
    if far:
        print("largest price disagreements (key, usual, region sale price, ratio):")
        for j in far:
            print("  %-12s %10d %10d  x%.2f" % (j["key"], j["usual"], j["tsmSale"], j["usual"] / j["tsmSale"]))


DAY = 86400
HOUSES = {"PvP": (110, 113, 116), "Normal": (111, 114, 117), "Hardcore": (112, 115, 118),
          "Roleplay": (119, 120, 121), "Roleplay PvP": (123, 124, 125)}


def read_official(path, scope):
    """Parse only the literal two tables produced by site/export.py. Missing sales are censored."""
    text = path.read_text(encoding="utf-8-sig")
    literal = r'\["' + re.escape(scope) + r'"\]\s*=\s*'
    stamp = re.search(literal + r'(\d+)', text.partition("local covered = {")[2].partition("}")[0])
    sales = re.search(literal + r'"([^"]*)"', text.partition("shared.sales = {")[2].partition("}")[0])
    found = {}
    if stamp and sales:
        for record in sales[1].split(";"):
            match = re.fullmatch(r"([ci]:\d+|g:\d+:#\d+),([0-9a-z]+),([0-9a-z]+)", record, re.I)
            if match:
                key, units, hours = match.groups()
                found[key] = (int(units, 36), int(hours, 36) / 10)
    return int(stamp[1]) if stamp else 0, found


def observe_pack(rows, at, found):
    for row in rows:
        if at and at // DAY == row["at"] // DAY and row["key"] in found:
            units, hours = found[row["key"]]
            row.update(packAt=at, gone=units, packHours=hours)
            if 23 <= hours <= 24.1:
                row["pack"] = units * 24 / hours


def observe_db(rows, path, scope, day, forward=False):
    """Whole intervals only. For a holdout start at the first next-day snapshot for each kind."""
    region, rest = scope.split(" ", 1)
    ruleset, side = rest.rsplit("-", 1)
    house = HOUSES[ruleset][("Alliance", "Horde", "Neutral").index(side)]
    conn = sqlite3.connect(path.resolve().as_uri() + "?mode=ro", uri=True)
    stats = {}
    try:
        daily = conn.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='daily'").fetchone()
        for kind in ("commodities", "items"):
            start = day * DAY
            if forward:
                first = conn.execute("SELECT min(at) FROM snapshots WHERE region=? AND house=? AND kind=?"
                                     " AND at>=? AND at<?", (region.lower(), house, kind, start, start + DAY)).fetchone()[0]
                if first is None:
                    continue
                start = first
            end = start + DAY
            mixed = set()
            if daily and kind == "items":
                mixed = {item for item, in conn.execute(
                    "SELECT DISTINCT item FROM daily WHERE region=? AND house=? AND kind=?"
                    " AND day BETWEEN ? AND ? AND bonus!=''", (region.lower(), house, kind, day, end // DAY))}
            query = """
                SELECT h.item, SUM(s.gap), COUNT(*), SUM(h.proven), SUM(h.est),
                       SUM(h.cancelled), SUM(h.expired), MIN(h.at-s.gap), MAX(h.at),
                       SUM(CASE WHEN prev.units>0 AND s.gap BETWEEN 120 AND 7200 THEN s.gap ELSE 0 END),
                       SUM(CASE WHEN prev.units>0 AND s.gap BETWEEN 120 AND 7200 THEN max(prev.units-h.units,0) ELSE 0 END)
                FROM hourly h JOIN snapshots s USING(region,house,kind,at)
                LEFT JOIN hourly prev ON (prev.region,prev.house,prev.kind,prev.at,prev.item)=
                                         (h.region,h.house,h.kind,h.at-s.gap,h.item)
                WHERE h.region=? AND h.house=? AND h.kind=? AND h.at>? AND h.at<=?
                      AND s.gap>0 AND h.at-s.gap>=? GROUP BY h.item
            """
            for item, seconds, pairs, proven, est, cancel, expiry, first_at, last_at, covered, gone in conn.execute(
                    query, (region.lower(), house, kind, start, end, start)):
                if item in mixed:
                    continue
                key = ("c:" if kind == "commodities" else "i:") + str(item)
                summary = dict(dbHours=seconds / 3600, dbPairs=pairs, cancelled=cancel, expired=expiry,
                               dbFrom=first_at, dbTo=last_at, provenUnits=proven, inferredUnits=est)
                if 23 * 3600 <= seconds <= DAY:
                    summary.update(proven=proven * DAY / seconds, inferred=est * DAY / seconds,
                                   combined=(proven + est) * DAY / seconds)
                if 23 * 3600 <= covered <= DAY:
                    summary.update(netGone=gone * DAY / covered, netHours=covered / 3600)
                stats[key] = summary
    finally:
        conn.close()
    for row in rows:
        row.update(stats.get(row["key"], {}))


def _invoice_claims(events, invoices):
    """Consider every house and day before assigning each invoice to a single post."""
    grouped, ambiguous = {}, set()
    for index, e in enumerate(events):
        if e.kind != "sell" or not e.name or not e.qty or e.qty <= 0 or e.amount is None:
            continue
        matches = [j for j, inv in enumerate(invoices) if inv.item and inv.qty == e.qty
                   and inv.item.casefold() == e.name.casefold()
                   and inv.at and 0 <= inv.at - e.at <= 30 * DAY
                   and inv.net is not None and abs(inv.net - e.amount) <= 1]
        if len(matches) == 1:
            grouped.setdefault(matches[0], []).append(index)
        else:
            ambiguous.update(matches)
    # Consider a repeated journal observation once, at its earliest occurrence. The
    # other observations must independently identify the same post and UTC day below.
    return {indices[0]: (invoices[j], [events[k] for k in indices[1:]])
            for j, indices in grouped.items() if j not in ambiguous}


def _sale_end(post, sale):
    return min(sale.at, post.at + post.hours * 3600) if post.hours else sale.at


def own_sales(data, scope, day):
    """Pair a seller invoice to one timed journal sale and one unambiguous post on that house.
    A later mail read confirms an earlier observed sale. It cannot date an earlier day's sale.
    """
    totals, outcomes, counts = {}, [], dict(invoices=0, matched=0, cancelled=0, expired=0, unresolved=0)
    for char in (data.chars or {}).values():
        events = sorted((e for e in (char.journal or {}).values() if e.at and e.key), key=lambda e: e.at)
        posts = [e for e in events if e.kind == "post" and e.qty and e.qty > 0]
        invoices = list((char.invoices or {}).values())
        counts["invoices"] += sum(1 for i in invoices if i.at and i.at // DAY == day)
        claims = _invoice_claims(events, invoices)
        sold, returned, cancelled, confirmed = {}, {}, set(), {}

        def find_post(e, qty, gross=None):
            candidates = [i for i, p in enumerate(posts) if p.key == e.key and p.at <= e.at
                          and (not e.scope or not p.scope or p.scope == e.scope)
                          and (not e.postedAt or e.postedAt == p.at)
                          and p.qty - sold.get(i, 0) - returned.get(i, 0) >= qty
                          and e.at - p.at <= 31 * DAY
                          and (gross is None or p.amount is None or p.amount * qty == gross * p.qty)]
            return candidates[0] if len(candidates) == 1 else None

        for index, e in enumerate(events):
            if e.kind not in ("sell", "cancel", "expired") or not e.qty or e.qty <= 0:
                continue
            qty = e.lossQty if e.kind == "expired" and e.lossQty is not None else e.qty
            if qty <= 0:
                continue
            if e.kind != "sell":
                i = find_post(e, qty)
                if i is None:
                    continue
                if e.kind == "cancel":
                    cancelled.add(i)
                returned[i] = returned.get(i, 0) + qty
                continue
            if index not in claims:
                continue
            invoice, others = claims[index]
            gross = invoice.net + invoice.cut if invoice.cut is not None else None
            i = find_post(e, qty, gross)
            if i is None:
                continue
            p = posts[i]
            house, latest = e.scope or p.scope, _sale_end(p, e)
            if any(find_post(other, qty, gross) != i or (other.scope or p.scope) != house
                   or _sale_end(p, other) // DAY != latest // DAY for other in others):
                continue
            stamp = invoice.at
            if latest - p.at <= 2 * DAY:
                sold[i] = sold.get(i, 0) + e.qty
            if house == scope and p.at // DAY == latest // DAY == day:
                counts["matched"] += 1
                confirmed[i] = confirmed.get(i, 0) + e.qty
                record = totals.setdefault(e.key, dict(own=0, earliest=p.at, latest=latest, mailRead=stamp))
                record.update(own=record["own"] + e.qty, earliest=min(record["earliest"], p.at),
                              latest=max(record["latest"], latest), mailRead=max(record["mailRead"], stamp))
        for i, p in enumerate(posts):
            if p.scope != scope or p.at // DAY != day:
                continue
            if i in cancelled:
                counts["cancelled"] += 1
                continue
            if not sold.get(i) and returned.get(i, 0) == p.qty:
                counts["expired"] += 1
            if sold.get(i, 0) + returned.get(i, 0) != p.qty:
                counts["unresolved"] += 1
                continue
            if p.sure is not None and p.hours and p.hours <= 48:
                outcomes.append(dict(key=p.key, at=p.at, qty=p.qty, hours=p.hours, sure=p.sure,
                                     target=1 if p.sureOne else p.qty,
                                     hit=sold.get(i, 0) >= (1 if p.sureOne else p.qty), perDay=p.perDay,
                                     sold=sold.get(i, 0), confirmed=confirmed.get(i, 0)))
    return totals, outcomes, counts


def errors(rows, reference, prediction="perDay"):
    """Zero predictions count in errors and ratios. An unknown denominator stays unknown."""
    for lo, hi in BANDS:
        band = [r for r in rows if r.get(reference) is not None and lo <= r[reference] < hi]
        known = [r for r in band if r.get(prediction) is not None and not r.get("stale")]
        median = lambda xs: statistics.median(xs) if xs else None
        yield dict(band=f"{lo:g}-{hi:g}", n=len(known), missing=len(band) - len(known),
                   zeros=sum(r[prediction] == 0 for r in known),
                   mae=median([abs(r[prediction] - r[reference]) for r in known]),
                   ratio=median([r[prediction] / r[reference] for r in known if r[reference] > 0]))


def show_errors(rows, ref):
    print(f"{ref}: {sum(r.get(ref) is None for r in rows)} without a comparable reference of {len(rows)}")
    for band in errors(rows, ref):
        if band["n"] or band["missing"]:
            print("  " + " ".join(f"{k}={v:.4g}" if isinstance(v, float) else f"{k}={v}" for k, v in band.items()))
    stale = [dict(r, stale=False) for r in rows if r.get(ref) is not None and r.get("stale")]
    if stale:
        print("  Stale estimates, descriptive only")
        for b in errors(stale, ref):
            if b["n"]:
                print("   ", b)
    if ref != "own":
        for prediction in ("localOnly", "wholeFull", "noPrior"):
            values = [abs(r[prediction] - r[ref]) for r in rows if r.get(ref) is not None
                      and r.get(prediction) is not None and not r.get("stale")]
            if values:
                print(f"  {prediction}: n={len(values)}, median absolute error={statistics.median(values):.3g}")


def default_save() -> pathlib.Path | None:
    game = devflow.game_folder()
    if not game:
        return None
    found = savedata.active_files(game)
    return found[0] if found else None


def posted_forecasts(data, scope, prices=None):
    """Keep the original forecast, even when the most recent scan has overwritten the day's history."""
    days = {p.at // DAY for ch in (data.chars or {}).values() for p in (ch.journal or {}).values()
            if p.at and p.kind == "post" and p.scope == scope}
    for day in sorted(days):
        actual, outcomes, counts = own_sales(data, scope, day)
        print("Posted forecasts", dt.datetime.fromtimestamp(day * DAY, dt.timezone.utc).date(), counts)
        for target, duration in sorted({(o["target"], o["hours"]) for o in outcomes}):
            sample = [o for o in outcomes if o["target"] == target and o["hours"] == duration]
            print("  Resolved posts (shorter exposures are not a full 48h trial)", duration, "h, target", target,
                  "n", len(sample), "mean Sure", statistics.mean(o["sure"] for o in sample),
                  "fraction sold", statistics.mean(o["hit"] for o in sample))
        # A partial selling day can only disprove a forecast below the confirmed personal volume.
        # All same-day invoice units for this item must come from this exact post.
        unique = [dict(o, own=o["confirmed"]) for o in outcomes
                  if o["confirmed"] and o["confirmed"] == actual[o["key"]]["own"]]
        for band in errors(unique, "own"):
            if band["n"]:
                print("  Gap to personal lower bound, not a population error", band)
        if unique and prices:
            observe_db(unique, prices, scope, day)
            for ref in ("netGone", "proven", "combined"):
                for band in errors(unique, ref):
                    if band["n"]:
                        print("  Same-day post with seller invoice vs", ref, band)


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    p.add_argument("--save", type=pathlib.Path)
    p.add_argument("--tsm", type=pathlib.Path, help="optional same-day regional comparison")
    p.add_argument("--official", type=pathlib.Path, help="ForeverFlip_Official/Data.lua")
    p.add_argument("--prices", type=pathlib.Path, help="site/data/prices.db (read-only)")
    p.add_argument("--forward", action="store_true", help="evaluate up to 24h from the next UTC day's first snapshot")
    p.add_argument("--scope", help="auction house, e.g. Realm-Alliance (default: the one with most items)")
    p.add_argument("--region", help="TSM region, inferred from the house when possible (legacy default Forever-EU)")
    p.add_argument("--top", type=int, default=15)
    p.add_argument("--csv", type=pathlib.Path)
    a = p.parse_args(argv)
    save = a.save or default_save()
    if not save or not save.is_file():
        print("no Forever Flip saved data found; pass --save")
        return 2
    pack = a.official
    if not pack and not a.save and not a.forward and devflow.game_folder():
        addons = devflow.game_folder() / "Interface/AddOns"
        options = (addons / name / "Data.lua" for name in ("ForeverFlip_Official",))
        pack = next((path for path in options if path.is_file()), None)
    if a.forward and not a.prices:
        p.error("--forward needs --prices")
    lua = load_addon(save)
    scope, all_rows = addon_estimates(lua, a.scope, gear=bool(pack) and not a.forward)
    as_of = max((r["at"] for r in all_rows), default=0)
    if not as_of:
        print("No dated estimates in this house")
        return 2
    day = as_of // DAY + int(a.forward)
    rows = [r for r in all_rows if r["at"] // DAY == as_of // DAY]
    for row in rows:
        if row.get("salesAt") and as_of - row["salesAt"] > 10800:
            row["stale"] = True
    print(scope, dt.datetime.fromtimestamp(day * DAY, dt.timezone.utc).date(), "UTC",
          "next-day holdout" if a.forward else "same-day diagnostics, overlapping inputs possible")
    print(len(rows), "items,", sum(r["perDay"] is None for r in rows), "unknown,",
          sum(r["stale"] for r in rows), "stale")
    if pack and not a.forward:
        stamp, found = read_official(pack, scope)
        observe_pack(rows, stamp, found)
        print("Pack: net disappearance at all prices, >=23h, positive-only. Missing keys are not zeros.")
        show_errors(rows, "pack")
    if a.prices:
        observe_db(rows, a.prices, scope, day, a.forward)
        print("Site: all prices, >=23h, plain items. Proven and inferred are snapshot classifications.")
        print("netGone reconstructs the pack's net drops from hourly units, including observed zero.")
        for ref in ("netGone", "proven", "inferred", "combined"):
            show_errors(rows, ref)
    actual, _, counts = own_sales(lua.globals().ForeverFlipData, scope, day)
    print("Invoice-backed personal sales (lower bound only)", counts)
    for row in rows:
        row.update(actual.get(row["key"], {}))
    show_errors(rows, "own")
    posted_forecasts(lua.globals().ForeverFlipData, scope, a.prices)
    if a.tsm and not a.forward:
        prefix = scope.partition(" ")[0]
        expected = f"Forever-{prefix}" if prefix in ("EU", "US", "KR", "TW") else None
        region = a.region or expected or "Forever-EU"
        if expected and region != expected:
            print(f"TSM region {region!r} does not match {scope!r}, expected {expected!r}")
            return 2
        tsm = read_tsm(a.tsm)
        if not any(realm == region for _, realm in tsm):
            print("TSM data has no region %r" % region)
            return 2
        matching = {k: v for k, v in tsm.items() if v["at"] // DAY == day}
        if ("AUCTIONDB_REGION_SALE", region) in matching:
            plain = [r for r in rows if not r["key"].startswith("g:")]
            result = compare(plain, matching, region)
            report(scope, region, result, a.top)
            values = {j["key"]: j for j in result["joined"]}
            for r in plain:
                r.update(values.get(r["key"], {}))
        else:
            print("Skipped TSM: sale data from another UTC date")
    if a.csv:
        fields = list(dict.fromkeys(k for row in rows for k in row))
        with a.csv.open("w", newline="", encoding="utf-8") as out:
            writer = csv.DictWriter(out, fieldnames=fields)
            writer.writeheader()
            writer.writerows(rows)
        print("rows written to", a.csv)
    return 0


if __name__ == "__main__":
    sys.exit(main())
