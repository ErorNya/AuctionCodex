"""An item with no sale measured, its own or similar items', still gets Est./day and Sure."""

import unittest

from test_addon import QUIET_SETUP, run


class ListingFalls(unittest.TestCase):
    def test_falls_of_the_listed_count_give_an_approximate_rate_and_sure(self):
        run(QUIET_SETUP + '''
        local D, M = F.Deals, F.Market
        local today = math.floor(now / 86400)
        local h = { days = {}, scan = { at = now, market = 1000, low = 900, above = { 3, 3, 3, 0 } } }
        for i, n in ipairs({ 6, 4, 5, 3, 3 }) do
            h.days[i] = { d = today - 5 + i, m = 1000, min = 900, n = n }
        end
        local fell, watched, sold = M.listingFalls(h, now, 14)
        assert(fell == 1 and watched == 4 and sold == nil, tostring(fell) .. ' ' .. tostring(watched))
        F.Data.market(F.db, F.Engine.scope()).history['g:999:#0'] = h
        local e = D.rateOf('g:999:#0', h, 1000, now, 1)
        assert(e.known and e.perDay == D.CHURN_SHARE and e.sibling, tostring(e.perDay))
        local sure, approx = D.sureOf('g:999:#0', 1000, 1, now)
        assert(sure and sure > 0 and approx, tostring(sure))
        assert(M.listingFalls({ days = { { d = today, n = 4 } } }, now, 14) == nil, 'one day measures nothing')
        ''')



class SiteStock(unittest.TestCase):
    def test_stock_review_lists_what_the_site_says_the_account_still_holds(self):
        run(QUIET_SETUP + '''
        local A, scope = F.Advisor, F.Engine.scope()
        addItem(2589, 'Linen Cloth', 10, 'commodity')
        ForeverFlipPlans = { plans = {}, sells = {
            { scope = scope, item = 2589, held = 40, cost = 3600, expired = 2 },
            { scope = 'Elsewhere-Horde', item = 2590, held = 5, cost = 100, expired = 0 },
        } }
        local held = F.Plans.held()
        assert(#held == 1 and held[1].item == 2589 and held[1].held == 40)
        local rows = A.positions()
        assert(#rows == 1 and rows[1].site and rows[1].qty == 40 and rows[1].unit == 90, tostring(rows[1] and rows[1].unit))
        assert(rows[1].verdict == 'sell_now' or rows[1].verdict == 'vendor', rows[1].verdict)
        ForeverFlipPlans = nil
        assert(#A.positions() == 0)
        ''')


if __name__ == "__main__":
    unittest.main()
