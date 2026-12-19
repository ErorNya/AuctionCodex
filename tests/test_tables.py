import unittest

from test_addon import runtime


DEALS = '''
local F = ForeverFlip
local D, UI = F.Deals, F.UI
F.db.settings.autoVerify=false;F.db.settings.autoScan=false
addItem(10,'Zulu',500,'commodity');addItem(20,'Alpha',500,'commodity');addItem(30,'beta',500,'commodity')
local z={key='c:10',id=10,kind='commodity',link=link(10),mode='vendor',qty=1,cost=300,profit=100,maxUnit=300,exit=400,verified=now}
local a={key='c:20',id=20,kind='commodity',link=link(20):gsub('1eff00','ffff00'),mode='flip',qty=2,cost=200,profit=200,maxUnit=100,exit=250}
local b={key='c:30',id=30,kind='commodity',link=link(30):gsub('1eff00','000000'),mode='vendor',qty=2,cost=100,profit=50,maxUnit=50,exit=75,verified=now-100}
D.list={z,a,b};UI.refreshDeals()
local function click(label)
    -- Both layouts exist at once (the vendor filter has its own table): click the header of the
    -- table in view, the one the page is showing.
    local header = UI.dealView().frame
    for _,w in ipairs(widgets) do
        if w.template=='AuctionHouseTableHeaderStringTemplate' and w.parent==header and w:GetText()==label then w:Click();return end
    end
    error('missing deal header '..label)
end
local function keys()
    local t = UI.dealView()
    local out={}
    for _,r in ipairs(t.rows) do if r:IsShown() then out[#out+1]=r.key end end
    return table.concat(out,',')
end
'''


class TableTests(unittest.TestCase):
    def test_icon_border_tracks_row_pitch_and_compact_mode_without_moving_the_item(self):
        runtime().execute(DEALS + """
        local t=UI.dealTable
        local row=t.rows[1]
        local rim,icon=row.rim,row.icon
        local side=icon.width
        local u,v,y
        local key,enter=row.key,row:GetScript("OnEnter")
        function rim:SetPoint(point,anchor,other,x,offset)
            assert(point=="CENTER" and anchor==icon and other=="CENTER" and x==0)
            y=offset
        end
        function rim:SetTexCoord(l,r,top,bottom)
            assert(l*1024==992 and r*1024==1023)
            u,v=top*256,bottom*256
        end
        for i=0,3 do
            UI.theme.positionItemRim(rim, icon, 200.5, 200+i/4, side)
            assert(y==.5 and u==128+32*i and v==u+32)
            assert(icon.width==side and icon.height==side and rim.width==31 and rim.height==32)
        end
        F.db.settings.compactRows=true
        t.window(D.list)
        assert(icon.width==math.floor(t.rowHeight*.75) and icon.width<side)
        assert(math.abs(rim.width/31-icon.width/side)<.0001 and rim.height<t.rowHeight)
        F.db.settings.compactRows=false
        t.window(D.list)
        assert(icon.width==side and rim.width==31 and rim.height==32)
        assert(row.key==key and row:GetScript("OnEnter")==enter)
        """)

    def test_icon_border_follows_the_real_texture_when_a_row_is_recycled(self):
        runtime().execute(DEALS + """
        enableHooks()
        local owner=UI.dealTable.rows[1]
        local icon=owner:CreateTexture()
        function icon:SetTexture(file) self.file=file end
        local rim=UI.theme.itemRim(owner,icon,false,true)
        assert(not rim:IsShown())
        icon:SetTexture(1234)
        assert(rim:IsShown() and icon.file==1234)
        icon:SetTexture(nil)
        assert(not rim:IsShown())
        icon:SetTexture(5678)
        assert(rim:IsShown() and icon.file==5678)
        """)

    def test_strategy_explanation_adjusts_at_the_same_width_without_stale_line_breaks(self):
        runtime().execute("""
        local UI=ForeverFlip.UI
        UI.show('deals:disenchant')
        local t=UI.dealTable
        local fs=t.empty
        measureText=true
        local top
        function fs:GetWidth() return 420 end
        function fs:SetPoint(point,anchor,side,x,y)
            if point=='TOPLEFT' then top=y end
        end
        local function topAfter(message)
            fs:SetText(message)
            t.showEmpty()
            return top
        end
        local wrapped=topAfter(string.rep('long message ',8))
        local short=topAfter('No deals')
        assert(short and wrapped and wrapped>short)
        assert(topAfter('First line\\nSecond line')==wrapped)
        assert(topAfter('Try again')==short)
        assert(fs:IsShown() and fs:GetText()=='Try again')
        """)

    def test_sell_table_swaps_the_empty_rule_for_live_price_rows(self):
        runtime().execute("""
        local F = ForeverFlip
        local UI, A, T = F.UI, F.AH, F.Trade
        local place, head, empty, final = UI.theme.tableRule
        function UI.theme.tableRule(rule, anchor, origin, depth, style, ...)
            if style == 0 then head = rule
            elseif style == 3 and depth > 100 then empty = rule
            elseif style == 3 then final = rule end
            return place(rule, anchor, origin, depth, style, ...)
        end
        addItem(71, "Copper Ore", 8, "commodity")
        putBag(0, 1, 71, 3)
        UI.win.show("sell")
        assert(head and head:IsShown() and empty and empty:IsShown())
        local item = A.bagItems()[1]
        T.prices[item.key] = {at=now, rows={{unit=18, qty=4, timeLeft=7200}}}
        UI.selectAuctionItem(item)
        assert(not empty:IsShown() and final and final:IsVisible())
        local last = final
        UI.win.show("buy")
        UI.win.show("sell")
        assert(empty:IsShown() and not last:IsVisible())
        """)

    def test_summary_coins_keep_amounts_and_switch_back_to_letters(self):
        runtime().execute(DEALS + """
        local U, s = F.Util, F.db.settings
        U.coins = true
        for _, style in ipairs({"coins", "letters", "short"}) do
            s.moneyStyle = style
            for _, amount in ipairs({0, 7, 103, 10509, -507, -10008}) do
                local function digits(text)
                    return text:gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
                end
                assert(digits(U.tileMoney(amount)) == digits(U.money(amount)))
                if style ~= "coins" then assert(U.tileMoney(amount) == U.money(amount)) end
            end
            UI.refreshDeals()
            local totals = UI.kpis.tiles
            assert(totals[2].value:GetText() == U.tileMoney(z.cost + a.cost + b.cost))
            assert(totals[3].value:GetText() == U.tileMoney(z.profit + a.profit + b.profit))
        end
        assert(U.tileMoney(nil) == "?")
        D.list={}
        UI.refreshDeals()
        assert(UI.kpis.tiles[2].value:GetText() == U.tileMoney(0))
        """)

    def test_loss_rows_do_not_cancel_actionable_profit_or_expected_headlines(self):
        runtime().execute(DEALS + """
        local U=F.Util
        local loss={key='c:10',id=10,kind='commodity',mode='vendor',qty=1,cost=1000,profit=-900,exit=100,verified=now}
        local gain={key='c:20',id=20,kind='commodity',mode='vendor',qty=1,cost=100,profit=250,exit=350,verified=now}
        D.list={loss,gain}
        UI.show('deals:all');UI.refreshDeals()
        assert(UI.kpis.tiles[3].value:GetText()==U.tileMoney(250),UI.kpis.tiles[3].value:GetText())
        assert(UI.kpis.tiles[4].value:GetText()==U.tileMoney(250),UI.kpis.tiles[4].value:GetText())
        local totals=UI.dealTotals(D.list,now,true)
        assert(totals.profit==-650 and totals.positiveProfit==250,totals.profit..' '..totals.positiveProfit)
        """)

    def test_final_column_tracks_the_scrollbar_after_sort_and_resize(self):
        runtime().execute(DEALS + """
        UI.show("shop")
        local t=UI.shopTable
        local n=#t.headers
        local price=t.rows[1].cols[n-1]
        local list={a,b,z}
        t.window(list)
        assert(price.ffRight>0 and not t.bar:IsShown())
        t.setSort(n,true)
        assert(t.headers[n].Arrow:IsShown())
        for i=4,#t.rows+1 do list[i]=a end
        t.window(list)
        assert(price.ffRight==-6 and t.bar:IsShown())
        t.setSort(1,false)
        t.window({})
        assert(not t.headers[n].Arrow:IsShown() and not t.bar:IsShown())
        t.window({b})
        assert(price.ffRight>0 and not t.bar:IsShown())
        """)

    def test_all_filters_preserve_dedicated_routes_and_order(self):
        runtime().execute(DEALS + """
        UI.show("settings")
        local s=F.db.settings
        local flip=UI.strategySwitches.allFlip
        assert(flip:GetChecked() and #UI.dealsForView("all")==3)
        flip:SetChecked(false);flip:Click()
        assert(s.allFlip==false and #UI.dealsForView("all")==2)
        assert(#D.list==3 and #D.visible("all")==3 and #UI.dealsForView("flip")==1)
        assert(D.list[1]==z and D.list[2]==a and D.list[3]==b)
        UI.show("deals:all")
        assert(keys()=="c:10,c:30" and not UI.order("deals")[a.key])
        UI.show("deals:flip")
        assert(keys()=="c:20")
        UI.show("settings")
        flip:SetChecked(true);flip:Click()
        UI.allFilters[2]:SetText("0.02")
        UI.allFilters[1]:SetText("100")
        UI.show("settings:safety")
        assert(UI.saveButton:IsEnabled() and UI.allFilters[2]:GetText()=="0.02")
        UI.show("settings")
        assert(#UI.dealsForView("all")==3 and s.allMaxGold==nil)
        UI.saveButton:Click()
        assert(s.allMaxGold==0.02 and s.allMinSure==0.9 and not UI.saveButton:IsEnabled())
        assert(not UI.matchesAll(z,now) and UI.matchesAll(b,now))
        s.allMinSure=0
        assert(UI.matchesAll(a,now))
        s.allHideWeak=true
        assert(not UI.matchesAll(a,now) and UI.matchesAll(b,now))
        UI.resetSettings()
        -- Careful's limits hold back what no longer meets them; the rest stays listed.
        local held=0
        for _ in pairs(D.heldByLimits.deals) do held=held+1 end
        assert(#UI.dealsForView("all")+held==3 and flip:GetChecked())
        """)

    def test_market_order_is_separate_from_deal_sort_and_respects_header_clicks(self):
        runtime().execute(DEALS + """
        D.list={b,z,a}
        UI.show("stats")
        local t=UI.priceTable
        assert(t.sorted[1].key==z.key and t.sorted[2].key==a.key and t.sorted[3].key==b.key)
        t.headers[1]:Click()
        assert(t.sorted[1].key==a.key and t.sorted[3].key==z.key)
        assert(D.list[1]==b and D.list[2]==z and D.list[3]==a)
        """)

    def test_resale_layout_reuses_the_meter_and_restores_all_columns(self):
        runtime().execute(DEALS + '''
        local t=UI.dealTable
        local first=t.rows[1]
        local meter=first.sureBar.track
        local price=first.cols[2]
        local width,edge=t.headers[3].columnWidth,price.ffRight
        local sure=first.cols[6]
        local original=sure:GetSize()
        for i=1,3 do
            UI.show("deals:flip")
            assert(UI.dealView()==t and keys()=="c:20")
            -- Resale and All use the same seven-column table, so switching strategies must not
            -- move the money columns or the Sure bar.
            assert(t.headers[3].columnWidth==width and price.ffRight==edge)
            assert(sure:GetSize()==sure.ffWidth-UI.SURE_BAR-7)
            assert(first.sureBar.track==meter)
            UI.show("deals:vendor")
            assert(UI.dealView()==UI.vendorTable and keys()=="c:10,c:30")
            UI.show("deals:all")
            assert(UI.dealView()==t and price.ffRight==edge)
            assert(t.headers[3].columnWidth==width and sure:GetSize()==original)
            assert(first.sureBar.track==meter and D.list[1]==z)
        end
        ''')

    def test_default_profit_sort_is_a_view_and_does_not_reorder_verification_queue(self):
        runtime().execute(DEALS + '''
        assert(keys()=='c:20,c:10,c:30',keys())
        assert(D.list[1]==z and D.list[2]==a and D.list[3]==b)
        ''')

    def test_header_clicks_sort_plain_names_and_all_numeric_columns_in_both_directions(self):
        runtime().execute(DEALS + '''
        click('Name');assert(keys()=='c:20,c:30,c:10',keys())
        click('Name');assert(keys()=='c:10,c:30,c:20',keys())
        click('Avg each');assert(keys()=='c:30,c:20,c:10',keys())
        click('Avg each');assert(keys()=='c:10,c:20,c:30',keys())
        click('Qty');assert(keys()=='c:10,c:20,c:30',keys())
        click('Qty');assert(keys()=='c:20,c:30,c:10',keys())
        click('Sells at');assert(keys()=='c:30,c:20,c:10',keys()) -- per unit: 75, 250, 400
        click('Sells at');assert(keys()=='c:10,c:20,c:30',keys())
        click('Profit');assert(keys()=='c:20,c:10,c:30',keys())
        click('Profit');assert(keys()=='c:30,c:10,c:20',keys())
        click('Status');assert(keys()=='c:10,c:30,c:20',keys())
        click('Status');assert(keys()=='c:20,c:10,c:30',keys()) -- c:10 and c:30 are both fresh now: a tie, by key
        ''')

    def test_sort_survives_refresh_filter_switches_and_live_data_changes(self):
        runtime().execute(DEALS + '''
        click('Avg each');UI.refresh();assert(keys()=='c:30,c:20,c:10')
        UI.show('deals:vendor');assert(keys()=='c:30,c:10')
        UI.show('deals:flip');assert(keys()=='c:20')
        UI.show('deals:all');assert(keys()=='c:30,c:20,c:10')
        a.cost=5;UI.refresh();assert(keys()=='c:20,c:30,c:10')
        ''')

    def test_sort_happens_before_scrolling_and_ties_stay_deterministic(self):
        runtime().execute(DEALS + '''
        D.list={}
        for id=39,10,-1 do
            addItem(id,'Item '..id,100,'commodity')
            D.list[#D.list+1]={key='c:'..id,id=id,kind='commodity',mode='vendor',qty=1,cost=id,profit=10,maxUnit=id,exit=id+10}
        end
        UI.refreshDeals();local seen={}
        local step=#UI.dealTable.rows
        local pages=math.ceil(30/step)
        for page=1,pages do
            for _,r in ipairs(UI.dealTable.rows) do
                if r:IsShown() then seen[r.key]=true end -- the last screen may overlap the one before
            end
            if page<pages then assert(UI.dealTable.bar.thumb:IsShown());UI.dealTable.offset=UI.dealTable.offset+step;UI.refresh() end
        end
        local count=0;for _ in pairs(seen) do count=count+1 end;assert(count==30)
        click('Avg each');assert(UI.dealTable.offset==0 and UI.dealTable.rows[1].key=='c:10','a new sort starts at the top')
        click('Avg each');assert(UI.dealTable.rows[1].key=='c:39')
        click('Profit');assert(UI.dealTable.rows[1].key=='c:10')
        click('Profit');assert(UI.dealTable.rows[1].key=='c:10')
        ''')

    def test_inactive_headers_have_no_native_handler_or_visible_sort_arrow(self):
        runtime().execute(DEALS + '''
        -- Two tables share the Deals page (the vendor filter has its own columns). Only the one in
        -- view sorts: a click on any other table's header leaves every arrow where it was.
        local dealHeader = UI.dealView().frame
        local before = {}
        for _,w in ipairs(widgets) do
            if w.template=='AuctionHouseTableHeaderStringTemplate' then before[w] = w.Arrow:IsShown() end
        end
        for _,w in ipairs(widgets) do
            if w.template=='AuctionHouseTableHeaderStringTemplate' and w.parent~=dealHeader then
                w:Click()
                assert(w.Arrow:IsShown()==before[w], 'another table must not sort')
            end
        end
        local active=0
        for _,w in ipairs(widgets) do
            if w.template=='AuctionHouseTableHeaderStringTemplate' and w.parent==dealHeader and w.Arrow:IsShown() then active=active+1 end
        end
        assert(active==1)
        ''')


class SniperControlTests(unittest.TestCase):
    def test_top_toggle_and_settings_checkbox_stay_synchronized_during_scan(self):
        runtime().execute('''
        local F,UI=ForeverFlip,ForeverFlip.UI
        assert(type(UI.sniperButton)=='table','missing top sniper toggle')
        assert(not F.db.settings.sniper,'a new player has no sniper running')
        F.Deals.setSniper(true);UI.refresh()
        assert(UI.sniperButton:GetText()=='Sniper: ON' and UI.sniperBox:GetChecked())
        UI.sniperButton:Click()
        assert(not F.db.settings.sniper and not UI.sniperBox:GetChecked())
        assert(UI.sniperButton:GetText()=='Sniper: OFF')
        assert(F.Scan.start())
        UI.sniperBox:SetChecked(true);UI.sniperBox:Click();UI.refresh()
        assert(F.db.settings.sniper and UI.sniperButton:GetText()=='Sniper: ON')
        UI.sniperButton:Click();assert(not F.db.settings.sniper and not UI.sniperBox:GetChecked())
        F.Locale.apply('uk');UI.refresh()
        assert(UI.sniperButton:GetText()=='Снайпер: ВИМК')
        ''')

    def test_manual_check_can_queue_behind_background_and_rejects_duplicates(self):
        runtime().execute(DEALS + '''
        D.search={key='c:999',source='sniper',at=now}
        UI.selected='c:10';UI.refreshDeals()
        assert(UI.checkButton:IsEnabled(),'background must allow a manual request')
        UI.checkButton:Click();assert(D.pending('c:10'))
        assert(not UI.checkButton:IsEnabled(),'queued request must disable duplicates')
        local found=false
        for _,r in ipairs(UI.dealTable.rows) do
            if r.key=='c:10' then found=true;local t=r.cols[7]:GetText();assert(t:find('queued') or t:find('checking'),t) end
        end
        assert(found)
        ''')

    def test_check_button_waits_for_scan_and_trade_but_not_other_background_work(self):
        runtime().execute(DEALS + '''
        UI.selected='c:10';F.Trade.op={state='quote'};UI.refreshDeals();assert(not UI.checkButton:IsEnabled())
        F.Trade.op=nil;assert(F.Scan.start());UI.refreshDeals();assert(not UI.checkButton:IsEnabled())
        ''')

    def test_sell_price_check_queues_behind_another_background_search(self):
        runtime().execute('''
        local F,UI=ForeverFlip,ForeverFlip.UI
        F.db.settings.autoVerify=false;F.db.settings.autoScan=false
        addItem(10,'Linen Cloth',100,'commodity');putBag(0,1,10,5)
        UI.show('sell');UI.sellSelected=F.AH.bagItems()[1]
        F.Deals.search={key='c:999',source='sniper',at=now}
        UI.refreshSell();assert(UI.sellCheck:IsEnabled())
        UI.sellCheck:Click();assert(F.Deals.pending('c:10'))
        assert(not UI.sellCheck:IsEnabled())
        local t=UI.sellText:GetText();assert(t:find('queued') or t:find('checking') or t:find('Reading'),t)
        ''')


if __name__ == '__main__':
    unittest.main()


class NativeScrollBarTests(unittest.TestCase):
    def test_scrollbar_works_like_the_auction_house_one(self):
        runtime().execute(DEALS + '''
        local bar = UI.dealTable.bar
        D.list = {}
        UI.refreshDeals()
        assert(not bar.thumb:IsShown() and not bar.back:IsEnabled() and not bar.forward:IsEnabled(), 'nothing to scroll')
        for id = 39, 10, -1 do
            addItem(id, 'Item ' .. id, 100, 'commodity')
            D.list[#D.list + 1] = { key = 'c:' .. id, id = id, kind = 'commodity', mode = 'vendor', qty = 1, cost = id, profit = 10, maxUnit = id, exit = id + 10 }
        end
        UI.refreshDeals()
        assert(bar.thumb:IsShown() and not bar.back:IsEnabled() and bar.forward:IsEnabled())
        bar.forward:Click(); assert(UI.dealTable.offset == 1, 'the down arrow scrolls one row')
        bar.back:Click(); assert(UI.dealTable.offset == 0)
        for _ = 1, 40 do bar.forward:Click() end
        assert(UI.dealTable.offset == 30 - #UI.dealTable.rows and not bar.forward:IsEnabled(), 'stops at the last row')
        ''')
