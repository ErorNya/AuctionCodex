"""The levelling planner: a route over the shipped recipe table at given prices."""
import unittest

from test_addon import SETUP, run


class LevellingTests(unittest.TestCase):
    def test_every_profession_has_a_route(self):
        run(SETUP + """local P = ForeverFlip.Levelling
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
        run(SETUP + """local P = ForeverFlip.Levelling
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
        run(SETUP + """local F = ForeverFlip
        local before = F.Levelling.have(2589)
        F.Engine.char().stock = { mail = { [2589] = 7 } }
        assert(F.Levelling.have(2589) == before + 7, F.Levelling.have(2589))""")

    def test_route_and_material_selection_share_the_panel_above_the_chart(self):
        run(SETUP + """
        local F, UI = ForeverFlip, ForeverFlip.UI
        local P, state = F.Levelling, UI.levelling
        addItem(2589,'Linen Cloth',10,'commodity')
        P.have=function() return 2 end
        P.price=function() return 120 end
        P.listed=function() return 3 end
        UI.show('levelling')
        assert(not state.detail:IsShown() and not UI.levelShop:IsEnabled() and not UI.levelView:IsEnabled())
        state.line=129
        UI.levelFrom:SetText('1')
        UI.levelTo:SetText('30')
        UI.levelPlan:Click()
        local detail, plan = state.detail, state.plan
        assert(plan and #plan.steps>0 and detail:IsVisible())
        assert(detail.layoutHeight==UI.craftDetail.layoutHeight)
        assert(detail.title:GetText():find('First Aid') and detail.metrics:GetText():find('Recipes'))
        assert(detail.lines.full():find('Net cost') and detail.lines.full():find('shown in red'))
        assert(UI.levelShop:IsEnabled() and UI.levelView:IsEnabled())
        UI.levelTable.rows[1]:Click()
        assert(state.step==plan.steps[1] and detail.lines.full():find('Linen Cloth'))
        assert(state.insight.name:GetText()=='Linen Cloth' and not state.insight.prompt:IsShown())
        UI.levelTable.rows[1]:Click()
        assert(not state.step and detail.lines.full():find('Net cost'))
        UI.levelView:Click()
        assert(state.view=='buy' and not state.step)
        UI.levelBuyTable.rows[1]:Click()
        assert(state.material==2589 and detail.title:GetText():find('Linen Cloth'))
        assert(detail.lines.full():find('Last scan found 3 units') and detail.lines.full():find('entire plan'))
        assert(state.insight.empty:GetText()~='Select an item to see its prices.')
        UI.levelBuyTable.rows[1]:Click()
        assert(not state.material and detail.lines.full():find('Net cost') and state.insight.prompt:IsShown())
        UI.levelRoute:Click()
        assert(not state.plan and not detail:IsShown() and not UI.levelShop:IsEnabled())
        assert(state.view=='route' and state.routeFrame:IsShown())
        """)

    def test_route_values_all_materials_once_and_reprices_when_shopping_changes(self):
        run(SETUP + """
        local P=ForeverFlip.Levelling
        local rate=10
        local function have() return 2 end
        local function price() return rate end
        local plan=P.plan({line=129,skill=1,target=20,have=have,price=price})
        local s=plan.steps[1]
        assert(s.crafts>=1 and #s.materials>0 and s.costPerCraft==10)
        rate=20
        local list=P.shopping(plan,have,price)
        assert(s.costPerCraft==20 and list[1].cost==(list[1].need-2)*20)
        rate=nil
        P.shopping(plan,have,price)
        assert(not s.costPerCraft)
        """)

    def test_shop_is_unavailable_for_owned_or_unpriced_materials(self):
        run(SETUP + """
        local F, UI = ForeverFlip, ForeverFlip.UI
        local P, state = F.Levelling, UI.levelling
        addItem(2589,'Linen Cloth',10,'commodity')
        UI.show('levelling')
        state.line=129
        P.have=function() return 0 end
        P.price=function() return nil end
        UI.levelFrom:SetText('-1')
        UI.levelTo:SetText('30')
        UI.planLevelling()
        assert(UI.levelFrom:GetText()=='1' and state.plan.from==1)
        assert(not UI.levelShop:IsEnabled() and state.detail.lines.full():find('estimate excludes'))
        P.price=function() return 100 end
        P.have=function() return 1000 end
        UI.refreshLevelling()
        assert(not UI.levelShop:IsEnabled() and state.detail.lines.full():find('already have'))
        P.have=function() return 0 end
        UI.refreshLevelling()
        assert(UI.levelShop:IsEnabled() and state.detail.lines.full():find('Linen Cloth'))
        """)

    def test_the_page_plans_and_lists(self):
        run(SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
        UI.attach()
        UI.show('levelling')
        UI.refreshLevelling()
        UI.levelFrom:SetText('1')
        UI.levelTo:SetText('60')
        UI.planLevelling()
        assert(UI.levelling.plan and UI.levelling.plan.to <= 60)
        UI.levelling.view = 'buy'
        UI.refreshLevelling()""")



class LevellingPageTests(unittest.TestCase):
    PLAN = SETUP + '''local F, UI = ForeverFlip, ForeverFlip.UI
    local P, state = F.Levelling, UI.levelling
    addItem(2589, 'Linen Cloth', 10, 'commodity')
    for _ = 1, 4 do addAuction(2589, 120, 50) end
    fullScan()
    P.have = function() return 0 end
    UI.show('levelling')
    state.line = 129
    UI.levelFrom:SetText('1'); UI.levelTo:SetText('30')
    UI.levelPlan:Click()
    '''

    def test_shop_materials_buys_on_the_levelling_page(self):
        run(self.PLAN + '''assert(UI.levelShop:IsEnabled())
        UI.levelShop:Click()
        assert(UI.section == 'levelling' and UI.materialPopup and UI.materialPopup:IsShown() and not UI.materialRun,
            'the material review opens on Levelling')
        assert(not F.Shopping.saved('c:2589'), 'the material order stays on Levelling')
        UI.materialPopup.confirm:Click()
        assert(UI.materialRun and UI.materialRun.owner == 'level', 'it starts after confirmation')
        UI.refresh()
        assert(UI.levelShop:GetText():find('Linen Cloth', 1, true) and UI.levelStop:IsShown() and not UI.levelPlan:IsShown())
        UI.levelStop:Click(); UI.refresh()
        assert(not UI.materialRun and UI.levelPlan:IsShown())''')

    def test_the_route_shows_where_a_product_sells(self):
        run(self.PLAN + '''local t = UI.levelTable
        assert(#t.headers >= 7 or t.headers[7], 'Sells at, Est./day and Sure columns')
        local r = t.rows[1]
        assert(r.cols[5]:GetText() and r.cols[6]:GetText() and r.cols[7]:GetText())''')

    def test_the_materials_hover_is_one_row_each_dearest_first_and_capped(self):
        run(self.PLAN + '''local lines = { 'Training 1g' }
        for i = 1, 30 do
            UI.materialLine(lines, 'Buy ' .. i .. ' x Cloth Have 0 Need ' .. i .. ' Each 1s Cost ' .. i .. 's',
                2589, i .. ' x Cloth', 'Have 0', 'Each 1s', 'Cost ' .. i .. 's', i, i * 100, i .. 's')
        end
        state.detail.lines.set(lines, 'hover')
        tooltipLines = {}
        state.detail.scripts.OnEnter(state.detail)
        local all = table.concat(tooltipLines, '|')
        assert(not all:find('Have 0', 1, true), 'no Have/Need/Each per line: ' .. all)
        assert(#tooltipLines <= UI.MATERIAL_TIP_ROWS + 2, #tooltipLines)
        assert(all:find('30 x Cloth', 1, true) and all:find('and 18 more', 1, true), all)''')


if __name__ == "__main__":
    unittest.main()
