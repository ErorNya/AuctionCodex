import unittest

from test_addon import SETUP, run


BASE = SETUP + """
local F = ForeverFlip
local M = F.Market
local h = { scan = { market = 10000, at = now }, days = {}, lotsAt = now }
for n = 1, 5 do h.days[n] = { d = math.floor(now / 86400) + n - 5, m = 10000, min = 4000, n = 2 } end
for i = 1, 4 do M.recordSales(h, { [10000] = 1 }, 900, now) end
local ctx = { kind = 'commodity', history = h, now = now, budget = 1000000, deposit = function() return 0 end,
    settings = { minProfit = 100, minROI = 0.01 }, market = 10000, usual = 10000 }
local rows = { { unit = 4000, qty = 3 }, { unit = 10000, qty = 1 } }
h.lots = M.packLots({ 4000, 3, 3, 10000, 1, 3 })
local function check(evaluate, remaining)
    local original = h.lots
    local d = assert(evaluate(rows, ctx))
    assert(original == h.lots)
    local after = { sales = h.sales, flow = h.flow, lots = M.packLots(remaining), lotsAt = now }
    local chance = M.confidence(after, d.exit, d.qty + (ctx.held or 0), now)
    local ev = M.expectedProfit(d.profit, d.risk, chance)
    assert(math.abs(d.ev - ev) < 1e-8, d.ev .. ' vs ' .. ev)
    if d.strategy == 'median' then
        local sure, low, high = M.sureLimits(h, d.exit, 1, now)
        assert(d.sure == sure and d.sureLow == low and d.sureHigh == high)
    else
        assert(math.abs(d.expected - (chance * M.net(d.exit, d.qty) - d.cost - d.risk)) < 1e-8)
    end
    return d
end
"""


class PurchaseCompetitionTests(unittest.TestCase):
    def test_acquired_units_are_counted_once_and_held_units_still_need_buyers(self):
        run(BASE + """
        for held = 0, 1 do
            ctx.held = held
            for _, evaluate in ipairs({ M.evaluate, M.evaluateMedian }) do
                local d = check(evaluate, { 10000, 1, 3 })
                assert(d.qty == 3 and rows[1].qty == 3)
                local before, p = M.confidence(h, d.exit, d.qty + held, now)
                assert(p.listed == 3 and p.ahead == 3)
                assert(d.ev > M.expectedProfit(d.profit, d.risk, before))
            end
        end
        """)

    def test_only_matching_units_leave_the_queue_when_the_shelf_changes(self):
        run(BASE + """
        h.lotsAt = now - 60
        rows[1].unit = 4000.4
        h.lots = M.packLots({ 4000, 1, 3, 10000, 1, 3, 5000, 2, 2, 4000, 3, 3 })
        for _, evaluate in ipairs({ M.evaluate, M.evaluateMedian }) do
            check(evaluate, { 4000, 1, 3, 5000, 2, 2, 10000, 1, 3 })
        end
        h.lots = M.packLots({ 4000, 1, 3, 5000, 2, 2 })
        check(M.evaluate, { 5000, 2, 2 })
        check(M.evaluateMedian, { 5000, 2, 2 })
        """)

    def test_each_prefix_and_exit_uses_the_same_scan_snapshot(self):
        run(BASE + """
        rows = { { unit = 4000, qty = 1 }, { unit = 5000, qty = 2 }, { unit = 10000, qty = 1 } }
        h.lots = M.packLots({ 5000, 2, 2, 4000, 1, 3, 10000, 1, 3 })
        h.sales.cuts = 1
        h.sales.log[#h.sales.log + 1] = now .. ':4500:1:p'
        ctx.saleCap = 8000
        local reads, unpack = 0, M.unpackLots
        M.unpackLots = function(...) reads = reads + 1 return unpack(...) end
        local d = assert(M.evaluate(rows, ctx))
        M.unpackLots = unpack
        assert(d.qty == 3 and reads == 1, reads)
        check(M.evaluate, { 10000, 1, 3 })
        check(M.evaluateMedian, { 10000, 1, 3 })
        """)

    def test_legacy_flow_accounts_for_the_same_purchase(self):
        run(BASE + """
        h.sales = nil
        h.flow = { at = now, sold = { 3, 3, 3, 3 }, hours = 20, market = 10000, pairs = 2 }
        local d = check(M.evaluate, { 10000, 1, 3 })
        local before, p = M.confidence(h, d.exit, d.qty, now)
        assert(p.flow and p.listed == 3 and d.ev > M.expectedProfit(d.profit, d.risk, before))
        """)

    def test_expired_lots_do_not_influence_a_new_candidate(self):
        run(BASE + """
        h.lots = M.packLots({ 3000, 50, 3, 4000, 3, 3 })
        h.lotsAt = now - M.LISTED_AGE - 1
        check(M.evaluate, {})
        check(M.evaluateMedian, {})
        """)


VENDOR = SETUP + """
local F, M = ForeverFlip, ForeverFlip.Market
local rows = { { unit = 400, qty = 2 }, { unit = 995, qty = 30 } }
local settings = { vendorMinProfit = 5, vendorMinDeal = 1000, vendorMinROI = 0.05 }
local ctx = { kind = 'commodity', vendor = 1000, vendorOnly = true, budget = 1000000, settings = settings }
"""


class VendorPrefixTests(unittest.TestCase):
    def test_partial_price_level_is_as_large_as_the_minimum_return_allows(self):
        run(VENDOR + """
        local d = assert(M.evaluate(rows, ctx))
        assert(d.qty == 27 and d.cost == 25675 and d.profit == 1325)
        assert(d.roi >= settings.vendorMinROI and (d.profit + 5) / (d.cost + 995) < settings.vendorMinROI)
        assert(d.offer.qty == 27 and d.offer.lots[2].qty == 25 and d.lots[2].qty == 25)
        assert(rows[2].qty == 30)
        settings.vendorMinROI = 0
        assert(M.evaluate(rows, ctx).qty == 32)
        """)

    def test_wallet_and_leave_lots_are_independent_limits_on_the_offer(self):
        run(VENDOR + """
        settings.leaveLots = 3
        ctx.vendorBudget = 800
        local d = assert(M.evaluate(rows, ctx))
        assert(d.qty == 2 and d.cost == 800 and d.offer.qty == 27 and d.maxUnit == 400)
        money = 1000000
        F.Deals.fitWallet(d)
        assert(d.qty == 27 and d.maxUnit == 995)
        settings.leaveLots = 10
        ctx.vendorBudget = 0
        d = assert(M.evaluate(rows, ctx))
        assert(d.short and d.qty == 0 and d.offer.qty == 22)
        settings.leaveLots = 32
        local why = {}
        assert(not M.evaluate(rows, ctx, why) and why.vendor == 'leave')
        """)

    def test_exact_roi_is_inclusive_and_total_profit_is_still_required(self):
        run(VENDOR + """
        rows = { { unit = 500, qty = 1 }, { unit = 1025, qty = 30 } }
        ctx.vendor = 1050
        local d = assert(M.evaluate(rows, ctx))
        assert(d.qty == 21 and d.roi == 0.05 and d.profit == 1050)
        settings.vendorMinDeal = 1051
        local why = {}
        assert(not M.evaluate(rows, ctx, why) and why.vendor == 'total')
        """)

    def test_seller_exclusions_and_individual_auction_ids_survive_trimming(self):
        run(VENDOR + """
        F.Sellers.set('Excluded', true)
        rows[1].owner, rows[2].owner = 'Good', 'Excluded'
        local filtered = F.Sellers.buyRows(rows, ctx.kind)
        assert(M.evaluate(filtered, ctx).qty == 2)
        ctx.kind = 'gear'
        local gear = {}
        for i = 1, 32 do gear[i] = { unit = i <= 2 and 400 or 995, qty = 1, auctionID = 100 + i } end
        local d = assert(M.evaluate(gear, ctx))
        assert(#d.lots == 27 and #d.offer.lots == 27 and d.lots[27].auctionID == 127)
        """)
