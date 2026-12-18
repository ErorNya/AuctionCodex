"""All lists what the strategy pages list, each item once, and every count of it agrees."""
import unittest

from test_addon import SETUP, run


class AllCountTests(unittest.TestCase):
    def test_all_takes_in_the_review_leads_of_every_page_once(self):
        run(SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
        local function lead(key, mode, profit)
            return {key = key, id = tonumber(key:match('%d+')), mode = mode, review = true, qty = 1,
                cost = 100, profit = profit, exit = 300, kind = 'item'}
        end
        F.Scan.last = {at = now, scope = F.Engine.scope(), reviews = {
            vendor = {['i:31'] = lead('i:31', 'vendor', 50), ['i:32'] = lead('i:32', 'vendor', 40),
                      ['i:33'] = lead('i:33', 'vendor', 30)},
            flip = {['i:33'] = lead('i:33', 'flip', 90), ['i:34'] = lead('i:34', 'flip', 80)},
            disenchant = {}}}
        local all = UI.dealCount('all')
        local vendor, flip = UI.dealCount('vendor'), UI.dealCount('flip')
        assert(vendor == 3 and flip == 2, vendor .. ' ' .. flip)
        assert(all == 4, 'i:33 is on two pages and counts once in All: ' .. all)
        assert(all >= vendor and all >= flip)
        F.db.settings.allVendor = false
        assert(UI.dealCount('all') == 2, 'To vendor left out of All: ' .. UI.dealCount('all'))
        F.db.settings.allVendor = nil
        UI.menuBadges()
        local status_all = select(1, UI.dealCount('all'))
        assert(status_all == 4)""")


if __name__ == "__main__":
    unittest.main()
