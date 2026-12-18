"""The Modern price history popup uses the chart's selected time range and source."""

import unittest

from test_addon import run
from test_auctionator import BASE, PRICES
from test_classic_ui import classic, clean
from test_crafting import CRAFT


class ModernHistoryTests(unittest.TestCase):
    def test_product_and_reagent_history_leave_the_plan_selection_untouched(self):
        run(CRAFT + """
        fire('TRADE_SKILL_SHOW')
        local UI=F.UI
        local function open(row,key)
            row.scripts.OnClick(row,'RightButton')
            local w=UI.historyFrame
            assert(w and w:IsShown() and w.key==key, w and w.key)
            w:Hide()
        end
        UI.show('crafting')
        open(UI.craftTable.rows[1],'c:50')
        assert(not UI.craftSelected)
        addItem(2589,'Linen Cloth',10,'commodity')
        F.Levelling.price=function() return 120 end
        F.Levelling.have=function() return 2 end
        UI.show('levelling')
        local state=UI.levelling
        state.line=129
        UI.levelFrom:SetText('1')
        UI.levelTo:SetText('30')
        UI.levelPlan:Click()
        local item=state.plan.steps[1].recipe.item
        addItem(item,'Bandage',10,'commodity')
        open(UI.levelTable.rows[1],'c:'..item)
        assert(not state.step)
        UI.levelTable.rows[1]:Click()
        assert(state.detail.lines.full():find('Net per item', 1, true))
        local material
        for _,cell in ipairs(state.detail.lines.cells) do
            if cell.target:IsShown() then material=cell.target break end
        end
        assert(material and material.material.id==2589)
        open(material, 'c:2589')
        assert(state.step)
        assert(state.detail.lines.full():find('Net per item', 1, true))
        material.scripts.OnEnter(material)
        assert(tooltipLines[#tooltipLines]:find('Right%-click for price history'))
        material.scripts.OnLeave(material)
        local opened
        UI.shopLink=function(key, link, qty) opened={key=key, qty=qty} end
        material:Click()
        assert(opened.key=='c:2589' and opened.qty==state.step.materials[1][2]-2)
        UI.levelView:Click()
        open(UI.levelBuyTable.rows[1],'c:2589')
        assert(not state.material)
        """)

    def test_recipe_material_opens_the_draft_with_the_quantity_for_that_material(self):
        run(CRAFT + """
        fire('TRADE_SKILL_SHOW')
        local UI=F.UI
        UI.show('crafting')
        UI.craftTable.rows[1]:Click()
        local box=UI.craftDetail.lines
        local recipe=UI.craftSelected
        box.set(UI.craftPlanLines(recipe, nil), recipe)
        local function click(qty)
            for _,cell in ipairs(box.cells) do
                if cell.target:IsShown() then
                    assert(cell.target.material.id==10 and cell.target.material.qty==qty)
                    cell.target:Click()
                    assert(UI.section=='shop' and UI.shopDraft.key=='c:10')
                    assert(tonumber(UI.shopQty:GetText())==qty and not F.Shopping.saved('c:10'))
                    return
                end
            end
            error('missing ingredient')
        end
        click(2)
        UI.show('crafting')
        local plan={crafts=4,profit=1,spend=120,limit='stock',
            materials={{id=10,per=2,held=3,buy=5,make=0,guessed=true,maxPrice=24,spend=120}}}
        box.set(UI.craftPlanLines(recipe,plan), recipe)
        click(5)
        """)

    def test_right_click_in_the_simple_window_keeps_the_purchase_selection(self):
        run(BASE + """
        F.db.settings.mode='simple'
        fullScan()
        UI.showSimple()
        UI.frame:Hide()
        UI.refresh()
        local row=UI.simple.rows[1]
        assert(row:IsShown() and row.key)
        row.scripts.OnClick(row,'RightButton')
        assert(UI.historyFrame:IsShown() and UI.historyFrame.key==row.key and not UI.simpleState.selected)
        checkErrors()
        """)

    def test_dragging_and_hovering_the_same_hour_at_two_prices_in_both_styles(self):
        check = """
        local F,UI=ForeverFlip,ForeverFlip.UI
        local h=F.Data.market(F.db,F.Engine.scope()).history
        h['c:10']={scan={at=now,market=240,low=170}}
        UI.showHistory('c:10')
        local w=UI.historyFrame
        local moving
        function w:StartMoving() moving=true end
        function w:StopMovingOrSizing() moving=false end
        w.scripts.OnDragStart(w)
        assert(moving)
        w.scripts.OnDragStop(w)
        assert(moving==false)
        w.ranges.hours:Click()
        local chart=w.chart
        assert(w.bars[24].cheap:IsShown() and #chart.dots==2)
        local yellow,blue=chart.dots[1],chart.dots[2]
        assert(yellow.x==blue.x and yellow.y>blue.y)
        local x,y=blue.x,blue.y
        function GetCursorPosition() return (x+50)*1.5,(y+75)*1.5 end
        function chart:GetEffectiveScale() return 1.5 end
        function chart:GetLeft() return 50 end
        function chart:GetBottom() return 75 end
        chart.scripts.OnEnter(chart)
        chart.scripts.OnUpdate()
        assert(chart.read:GetText():find('Cheapest') and chart.read:GetText():find(F.Util.exactMoney(170),1,true))
        y=yellow.y
        chart.scripts.OnUpdate()
        assert(chart.read:GetText():find('Usual price') and chart.read:GetText():find(F.Util.exactMoney(240),1,true))
        chart.scripts.OnLeave(chart)
        assert(not chart.cross:IsShown() and chart.read:GetText()=='')
        chart.scripts.OnEnter(chart)
        chart.scripts.OnUpdate()
        assert(chart.cross:IsShown())
        local t=math.floor(now/3600)*3600-1800
        local s=F.Market.priceSeries({{d=math.floor(t/3600),m=200,min=100}},{{at=t,unit=100,n=39}},now,24,3600)
        UI.drawPriceChart(w,s)
        local scan=chart.dots[#chart.dots]
        UI.hoverChart(chart,scan.x,scan.y)
        assert(chart.read:GetText():find('39 listed') and chart.read:GetText():find(F.Util.stamp(t),1,true))
        """
        run(BASE + check)
        lua = classic()
        lua.execute(check)
        clean(lua)

    def test_ranges_switch_observations_without_changing_the_reference(self):
        run(BASE + """
        local M,U=F.Market,F.Util
        local day,hour=math.floor(now/86400),math.floor(now/3600)
        local h={days={{d=day,min=79,s=7}},shared={from='community',at=now,m=100}}
        local market=F.Data.market(F.db,F.Engine.scope())
        market.siteAt,history['c:10']=now,h
        for i=29,0,-1 do h.sharedDays=M.ringPut(h.sharedDays,day-i,100+i,30) end
        for i=23,0,-1 do h.siteHours=M.ringPut(h.siteHours,hour-i,100+i,24) end
        h.hr=M.ringPut(nil,hour-2,85,24)
        h.mo=M.ringPut(nil,day,111,30)
        local original=h.sharedDays
        UI.showHistory('c:10',link(10))
        local w=UI.historyFrame
        local reference=w.reference:GetText()
        local function check(range,n,unit,low,high)
            assert(w.range==range and not w.ranges[range]:IsEnabled())
            assert(w.chart.series.unit==unit and #w.chart.series.usual==n)
            assert(w.timing:GetText():find('Observed low') and w.timing:GetText():find('Observed high'))
            assert(w.timing:GetText():find(U.exactMoney(low),1,true),w.timing:GetText())
            assert(w.timing:GetText():find(U.exactMoney(high),1,true),w.timing:GetText())
            assert(w.reference:GetText()==reference and w.link==link(10))
        end
        check('month',30,86400,101,129)
        assert(w.summary:GetText():find('units sold per day') and not w.summary:GetText():find('Sells at %-'))
        assert(#w.bars==30 and w.bars[30].price:IsShown() and w.bars[30].cheap:IsShown())
        assert(w.bars[30].sold:IsShown() and not w.bars[1].sold:IsShown())
        w.ranges.week:Click()
        check('week',7,86400,101,111)
        assert(w.bars[7].sold:IsShown() and not w.bars[8].price:IsShown())
        w.ranges.hours:Click()
        check('hours',24,3600,85,123)
        assert(w.summary:GetText():find('Hourly prices') and not w.summary:GetText():find('units sold per day'))
        assert(not w.bars[24].cheap:IsShown() and not w.bars[24].sold:IsShown())
        UI.hoverChart(w.chart,UI.CHART.width)
        assert(w.chart.cross:IsShown() and w.chart.read:GetText():find(date('%H:%M',hour*3600),1,true))
        UI.showHistory('c:20')
        assert(w.range=='hours' and w.chart.empty:IsShown() and w.timing:GetText()=='')
        assert(not w.chart.cross:IsShown() and w.chart.read:GetText()=='')
        assert(h.sharedDays==original and not h.days[1].m)
        checkErrors()
        """)

    def test_imported_lows_are_daily_only_and_never_fill_missing_hours(self):
        run(PRICES + """
        local key,M='c:10',F.Market
        UI.showHistory(key)
        local w=UI.historyFrame
        assert(w.timing:GetText():find('Auctionator') and w.chart.legend:GetText():find('Auctionator'))
        w.ranges.week:Click()
        assert(#w.chart.series.auctionator==7 and #w.chart.series.usual==0)
        UI.hoverChart(w.chart,UI.CHART.width)
        assert(w.chart.read:GetText():find('Auctionator'))
        w.ranges.hours:Click()
        assert(w.chart.empty:IsShown() and w.summary:GetText()=='' and w.timing:GetText()=='')
        assert(not w.chart.legend:GetText():find('Auctionator') and not history[key])
        local hour=math.floor(now/3600)
        local h={shared={from='community',at=now,m=385},siteHours=M.ringPut(nil,hour-3,328,24)}
        local market=F.Data.market(F.db,F.Engine.scope())
        history[key],market.siteAt=h,now
        UI.showHistory(key)
        assert(#w.chart.series.usual==2 and #w.chart.series.gaps>0 and not w.chart.series.auctionator)
        assert(w.bars[21].price:IsShown() and not w.bars[22].price:IsShown() and w.bars[24].price:IsShown())
        assert(w.chart.series.usual[2].v==385 and not h.days)
        w.ranges.month:Click()
        assert(#w.chart.series.auctionator==13 and #w.chart.series.usual==1)
        assert(w.timing:GetText():find('Only one price') and not w.timing:GetText():find('Auctionator'))
        checkErrors()
        """)
