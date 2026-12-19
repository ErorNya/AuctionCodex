"""A preset changes the deals listed even when the scan's lots are no longer in memory."""

import unittest

from test_addon import QUIET_SETUP, run


class PresetLimits(unittest.TestCase):
    def test_stricter_limits_hold_deals_back_and_looser_ones_bring_them_again(self):
        run(QUIET_SETUP + '''
        local D, s = F.Deals, F.db.settings
        fullScan()
        F.Scan.last.groups = nil -- an older scan: nothing left to price again
        local before = #D.list
        assert(before > 0, 'the scan found deals')
        s.minProfit, s.minROI, s.vendorMinProfit, s.vendorMinDeal, s.vendorMinROI = 0, 0, 0, 0, 0
        F.Scan.onSettings(false)
        assert(#D.list == before, 'nothing below zero limits')
        s.minProfit, s.vendorMinDeal = 10 ^ 9, 10 ^ 9
        F.Scan.onSettings(false)
        assert(#D.list == 0, 'every deal held back: ' .. #D.list)
        s.minProfit, s.vendorMinDeal = 0, 0
        F.Scan.onSettings(false)
        assert(#D.list == before, 'all of them back: ' .. #D.list)''')

    def test_advisor_names_the_leads_to_review_beside_the_deals(self):
        run(QUIET_SETUP + '''
        fullScan()
        F.Deals.appendReviews = function() return 7 end
        for _, step in ipairs(F.Advisor.plan()) do
            if step.id == 'buy' then
                assert(step.reviews == 7 and step.count == #F.Deals.list)
            end
        end''')


if __name__ == "__main__":
    unittest.main()
