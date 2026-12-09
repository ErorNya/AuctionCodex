"""The levelling planner: a route over the shipped recipe table at given prices."""
import unittest

from test_addon import SETUP, run


class LevellingTests(unittest.TestCase):
    def test_every_profession_has_a_route(self):
        run(SETUP + """local P = AuctionCodex.Levelling
        for _, line in ipairs(P.LINES) do
            local plan = P.plan({ line = line, skill = 1, target = 150, price = function() return 100 end,
                patternPrice = function() return 1000 end })
            assert(#plan.steps > 0 and plan.to > 1, line .. ' ' .. plan.to)
            local at = 1
            for _, s in ipairs(plan.steps) do
                if s.kind == 'craft' then
                    assert(s.from == at and s.to > s.from and s.crafts >= 1 and s.safe >= s.crafts, line)
                    at = s.to
                end
            end
            assert(at == plan.to and next(plan.materials))
            local list, total = P.shopping(plan, function() return 0 end, function() return 100 end)
            assert(#list > 0 and total > 0)
        end""")

    def test_what_is_owned_is_not_bought(self):
        run(SETUP + """local P = AuctionCodex.Levelling
        local function plan(have)
            return P.plan({ line = 129, skill = 1, target = 30, badLuck = false,
                price = function() return 100 end, have = have })
        end
        local list = P.shopping(plan(function() return 1000 end), function() return 1000 end,
            function() return 100 end)
        for _, row in ipairs(list) do assert(row.buy == 0, row.item) end
        local cheap = P.shopping(plan(nil), function() return 0 end, function() return 100 end)
        assert(cheap[1].item == 2589 and cheap[1].buy >= 29, cheap[1].item .. ' ' .. cheap[1].buy)""")

    def test_materials_in_the_mail_are_owned(self):
        run(SETUP + """local F = AuctionCodex
        local before = F.Levelling.have(2589)
        F.Engine.char().stock = { mail = { [2589] = 7 } }
        assert(F.Levelling.have(2589) == before + 7, F.Levelling.have(2589))""")

    def test_the_page_plans_and_lists(self):
        run(SETUP + """local F, UI = AuctionCodex, AuctionCodex.UI
        UI.attach()
        UI.show('levelling')
        UI.refreshLevelling()
        UI.levelFrom:SetText('1')
        UI.levelTo:SetText('60')
        UI.planLevelling()
        assert(UI.levelling.plan and UI.levelling.plan.to <= 60)
        UI.levelling.view = 'buy'
        UI.refreshLevelling()""")


if __name__ == "__main__":
    unittest.main()
