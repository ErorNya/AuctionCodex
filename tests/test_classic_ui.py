"""The original tab, compact window and dialogs running on the current trading engine."""

import unittest

from test_addon import HERE, SETUP, load_lua, lupa, toc_files
from test_site_demand import SITE


def classic(language="en", welcome=False):
    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    load_lua(lua, HERE / "mock.lua")
    for path in toc_files():
        load_lua(lua, path)
    lua.globals().savedLanguage = language
    lua.globals().showWelcome = welcome
    lua.execute("""
        ForeverFlipData = {settings={language=savedLanguage, classicUI=true}, introSeen=not showWelcome}
        fire('ADDON_LOADED','ForeverFlip')
        F, UI = ForeverFlip, ForeverFlip.UI
        assert(UI.classic and not UI.win and not UI.theme)
        local s=F.db.settings
        for k,v in pairs(F.Data.PRESETS.balanced) do s[k]=v end
        s.mode, s.vendorMargin, s.vendorMinDeal, s.vendorMinROI='expert',0,0,0
        fire('AUCTION_HOUSE_SHOW')
        if not showWelcome then UI.frame:Show() end
    """)
    lua.execute(SETUP)
    return lua


def clean(lua):
    lua.execute("assert(not (F.db.errors and F.db.errors[1]), F.db.errors and F.db.errors[1] and F.db.errors[1].message)")


class ClassicUI(unittest.TestCase):
    def test_classic_merchant_restores_only_native_controls_that_were_visible(self):
        lua = classic()
        lua.execute(r'''
            MerchantItem1 = CreateFrame('Frame'); MerchantItem1:Show()
            MerchantItem2 = CreateFrame('Frame'); MerchantItem2:Hide()
            MerchantRepairAllButton = CreateFrame('Frame'); MerchantRepairAllButton:Hide()
            fire('MERCHANT_SHOW')
            UI.merchantTab:Click()
            assert(not MerchantItem1:IsShown() and not MerchantItem2:IsShown())
            UI.merchantSelect(false)
            assert(MerchantItem1:IsShown() and not MerchantItem2:IsShown() and not MerchantRepairAllButton:IsShown())
        ''')
        clean(lua)

    def test_classic_approximate_sure_keeps_status_colour(self):
        lua = classic()
        lua.execute(r'''
            F.Deals.sure = function() return nil end
            F.Deals.sureOf = function() return 0.5, true end
            local text = UI.dealSureText({key='g:500:sword of the eagle', mode='flip', exit=25000}, now)
            assert(text:find('~50%', 1, true) and text:find(UI.C.gold, 1, true), text)
        ''')
        clean(lua)

    def test_classic_transfer_shows_selling_house_demand_and_scan_ages(self):
        lua = classic()
        lua.execute(r'''
            local now = F.Engine.clock()
            F.Transfer.trip = function() return nil end
            F.Transfer.plan = function()
                return {from='Me-Realm-Alliance', to='Me-Realm-Neutral', cost=100, profit=50, slots=1,
                    lines={{key='c:10', name='Linen Cloth', qty=2, max=40, sell=100, profit=20}}}
            end
            F.Transfer.scannedAt = function(scope) return scope == 'Me-Realm-Alliance' and now - 60 or now - 120 end
            F.Deals.houseSales = function() return 3.5, 0.5, true end
            UI.show('transfer'); UI.refresh()
            local row = UI.transferState.table.rows[1]
            assert(row.cols[5]:GetText():find('~3.5', 1, true), row.cols[5]:GetText())
            assert(row.cols[6]:GetText():find('~50%', 1, true), row.cols[6]:GetText())
            assert(not UI.transferState.totals:GetText():find('Alliance AH', 1, true))
            assert(UI.transferState.totals:GetText():find('min ago', 1, true))
        ''')
        clean(lua)

    def test_advisor_formatting_is_shared_with_the_modern_window(self):
        lua = classic()
        lua.execute(r'''
            assert(UI.common.returnText(0.35) == '+35%')
            assert(UI.common.returnText(9) == 'x10')
            assert(UI.common.returnText(12.4) == 'x13')
            assert(UI.common.houseName('realm-neutral') == 'neutral')
            assert(UI.common.houseName('realm-alliance') == 'alliance')
            assert(UI.common.houseName('realm') == 'realm')
        ''')
        clean(lua)

    def test_classic_tooltip_reuses_shared_price_and_money_formatting(self):
        lua = classic()
        lua.execute(r'''
            assert(UI.priceWhy == UI.common.priceWhy)
            assert(UI.signed == UI.common.signed)
            assert(UI.signed(125):sub(1, 10) == '|cff40ff40' and UI.signed(125):find('+', 11, true))
            assert(UI.signed(-125):sub(1, 10) == '|cffff6060' and UI.signed(-125):find('-', 11, true))
        ''')
        clean(lua)

    def test_classic_analytics_views_clear_rows_between_lists(self):
        lua = classic()
        lua.execute(r'''
            F.Analytics.market = function()
                return {gaps={{key='c:10', market=100, cheap=90, change=0.1, perDay=2}}, items=1}
            end
            UI.marketView = 'gaps'
            UI.refreshAnalytics()
            assert(UI.marketTable.rows[1]:IsShown() and not UI.marketTable.rows[2]:IsShown())
            UI.refreshResults({items={{key='c:10', profit=10, earned=20, sales=2, roi=0.5}}})
            assert(UI.marketTable.rows[1]:IsShown() and not UI.marketTable.rows[2]:IsShown())
            F.Analytics.strategies = function()
                return {{label='resale', profit=10, sold=1, qty=2, roi=0.5, perDay=1, lots=2, held=3, lost=4}}
            end
            UI.refreshStrategies(7)
            assert(UI.marketTable.rows[1]:IsShown() and not UI.marketTable.rows[2]:IsShown())
        ''')
        clean(lua)

    def test_classic_bid_pages_keep_their_compact_tables_and_footers(self):
        lua = classic()
        lua.execute(r'''
            assert(#UI.bidTable.rows == 15 and UI.bidText)
            assert(#UI.myBidTable.rows == 15 and UI.myBidText)
            assert(#UI.undercutTable.rows == 10 and UI.fightBox)
            UI.show('bids')
            assert(UI.bidButton:IsShown() and UI.bidCheckButton:IsShown())
            UI.show('mybids')
            assert(UI.myBidBuyout:IsShown() and UI.myBidAgain:IsShown())
        ''')
        clean(lua)

    def test_classic_item_action_opens_the_shopping_list_with_quantity(self):
        lua = classic()
        lua.execute(r'''
            F.Shopping.add('c:10', 500, 20, 'Linen Cloth')
            UI.shopLink('c:10', link(10), 7)
            assert(UI.section == 'shop' and UI.shopSelected == 'c:10')
            assert(UI.shopTable and UI.shopTable.rows[1].key == 'c:10')
            assert(UI.shopBar:IsShown(), 'the selected rule keeps its purchase controls')
        ''')
        clean(lua)

    def test_classic_item_action_can_start_a_new_shopping_rule(self):
        lua = classic()
        lua.execute(r'''
            UI.shopLink('c:10', link(10), 7)
            assert(UI.section == 'shop' and UI.shopItem:GetText() == 'Linen Cloth')
            assert(UI.shopQty:GetText() == '7' and UI.shopMax ~= nil)
            assert(F.Deals.search and F.Deals.search.key == 'c:10')
        ''')
        clean(lua)

    def test_classic_shopping_add_accepts_a_link_and_keeps_vendor_recipe_columns(self):
        lua = classic()
        lua.execute(r'''
            UI.show('shop')
            UI.shopItem:SetText(link(30)); UI.shopMax:SetText('3g'); UI.shopQty:SetText('2')
            UI.shopAdd:Click()
            assert(F.Shopping.saved('i:30') and F.Shopping.saved('i:30').max == 30000)
            UI.refresh()
            local row = UI.shopTable.rows[1]
            assert(row.cols[5]:GetText() ~= nil and row.cols[6]:GetText() ~= nil,
                'vendor and recipe estimates remain visible')
        ''')
        clean(lua)

    def test_classic_draft_uses_exact_key_and_edits_survive_refresh(self):
        lua = classic()
        lua.execute(r'''
            UI.shopLink('c:10', link(10), 7)
            F.Shopping.find = function() error('a draft already has its exact item key') end
            UI.shopMax:SetText('5s')
            UI.shopQty:SetText('0')
            UI.shopAdd:Click()
            assert(not F.Shopping.saved('c:10'))
            UI.shopQty:SetText('7')
            UI.shopAdd:Click()
            assert(F.Shopping.saved('c:10').qty==7)
            UI.shopBudget:SetText('1g')
            UI.refresh()
            assert(UI.shopBudget:GetText()=='1g')
            UI.shopPlan:Click()
            assert(F.Shopping.saved('c:10').plan.budget==10000)
        ''')
        clean(lua)

    def test_classic_my_bids_disables_a_planned_answer_and_shows_the_reason(self):
        lua = classic()
        lua.execute(r'''
            F.Bids.mine = function()
                return {{ auctionID = 77, key = 'i:30', id = 30, name = 'Linen Bag', qty = 1,
                    mine = 500, next = 700, buyout = 900, value = 2000, status = 'outbid',
                    advice = 'planned_later', waiting = 'hours', waitingArg = 23, live = true,
                    plan = { budget = 1000, spent = 0, perDay = 1 } }}
            end
            UI.show('mybids'); UI.refresh()
            UI.myBidTable.rows[1]:Click(); UI.refresh()
            assert(not UI.myBidAgain:IsEnabled() and not UI.myBidBuyout:IsEnabled())
            assert(UI.myBidText:GetText():find('waits until', 1, true))
        ''')
        clean(lua)

    def test_all_pages_and_dialogs_empty_and_after_a_scan(self):
        for language in ("en", "uk"):
            with self.subTest(language=language):
                lua = classic(language)
                lua.execute("""
                    local function visitAll()
                        local seen = {}
                        for _,group in ipairs(UI.GROUPS) do
                            local function visit(id)
                                assert(not seen[id], id .. ' is listed twice')
                                seen[id]=true
                                UI.show(id)
                                UI.refresh()
                                assert(UI.pages[UI.section]:IsShown() and UI.groupOf(id)==group, id)
                            end
                            for _,page in ipairs(group.pages) do
                                visit(page[1])
                                for _,kid in ipairs(page.kids or {}) do visit(kid[1]) end
                            end
                        end
                        assert(UI.groupOf('deals:disenchant').label=='Professions')
                        for _,st in ipairs(F.STRATEGIES) do
                            assert(seen['journal:'..st.id] and (not st.page or seen[st.page]),st.id)
                        end
                    end
                    visitAll()
                    fullScan()
                    visitAll()
                    UI.show('deals:all')
                    for _,action in ipairs({UI.showExport,UI.showReport,UI.showDump}) do
                        action()
                        assert(UI.exportFrame:IsShown())
                        UI.exportFrame.close:Click()
                        assert(not UI.exportFrame:IsShown())
                    end
                    UI.showHistory('c:10',link(10))
                    assert(UI.historyFrame:IsShown() and UI.historyFrame.book.rows[1].level)
                    UI.historyFrame.close:Click()
                    UI.launcherTooltip(UI.tab)
                    GameTooltip.itemLink=link(10)
                    tooltipLines={}
                    assert(#tooltipCalls==1)
                    tooltipCalls[1](GameTooltip)
                    assert(#tooltipLines>0)
                    fire('MAIL_SHOW');fire('MAIL_CLOSED')
                    fire('MERCHANT_SHOW');fire('MERCHANT_CLOSED')
                    fire('PLAYER_ENTERING_WORLD')
                """)
                clean(lua)

    def test_simple_expert_and_reopen_use_the_same_engine(self):
        lua = classic(welcome=True)
        lua.execute("""
            assert(UI.welcomeFrame:IsShown())
            UI.welcomeFrame.simpleChoice:Click()
            UI.frame:Hide()
            assert(UI.simple:IsShown() and F.Engine.screen().simple)
            for _,tab in ipairs({'sell','auctions','buy'}) do
                UI.simple.tabs[tab]:Click()
                UI.refresh()
                assert(UI.simpleState.tab==tab)
            end
            fullScan()
            F.Engine.emit('select','c:10')
            UI.refresh()
            assert(UI.simpleState.selected=='c:10')
            local tab=UI.tab
            fire('AUCTION_HOUSE_CLOSED')
            assert(not UI.simple:IsShown())
            fire('AUCTION_HOUSE_SHOW')
            assert(UI.simple:IsShown() and UI.tab==tab)
            UI.simple.expert:Click()
            assert(not UI.simple:IsShown() and F.db.settings.mode=='expert')
            assert(#F.Engine.listeners.select==2 and #tooltipCalls==1)
        """)
        clean(lua)

    def test_live_quote_confirmation_and_stale_selection(self):
        for simple in (False, True):
            with self.subTest(simple=simple):
                lua = classic()
                lua.globals().simple = simple
                lua.execute("""
                    fullScan()
                    local key='c:10'
                    F.Deals.verify(key); answer()
                    local buy
                    if simple then
                        UI.show('deals:flip') -- the hidden expert filter must not override Buy
                        UI.frame:Hide()
                        UI.showSimple()
                        F.Engine.emit('select',key)
                        buy=UI.simple.main
                    else
                        UI.show('deals:vendor')
                        UI.selectDeal(key)
                        buy=UI.buyButton
                    end
                    UI.refresh()
                    assert(buy:IsEnabled())
                    buy:Click()
                    assert(lastCall('StartCommoditiesPurchase')[3]==15)
                    fire('COMMODITY_PRICE_UPDATED',60,900)
                    UI.refresh()
                    assert(F.Trade.op.state=='quoted' and buy:IsEnabled())
                    buy:Click()
                    assert(not lastCall('ConfirmCommoditiesPurchase'))
                    run(1)
                    buy:Click()
                    assert(lastCall('ConfirmCommoditiesPurchase'))
                    fire('COMMODITY_PURCHASE_SUCCEEDED')
                    local stock=F.Data.char(F.db,F.Engine.owner()).positions[key]
                    assert(stock.qty==15 and stock.cost==900)
                """)
                clean(lua)

    def test_another_route_of_the_same_item_never_confirms_the_quote(self):
        lua = classic()
        lua.execute("""
            fullScan()
            F.Deals.verify('c:10'); answer()
            UI.show('deals:vendor')
            UI.selectDeal('c:10')
            UI.buyButton:Click()
            fire('COMMODITY_PRICE_UPDATED',60,900)
            run(1)
            assert(F.Trade.op.state=='quoted')
            F.Trade.op.route='flip'
            local _,ready=UI.buyState(F.Deals.get('c:10'))
            assert(not ready)
            UI.confirmButton:Click()
            UI.buyDeal('c:10')
            assert(not lastCall('ConfirmCommoditiesPurchase'))
            assert(lastCall('CancelCommoditiesPurchase') and not F.Trade.op)
        """)
        clean(lua)

    def test_post_one_item_and_cancel_an_owned_auction(self):
        lua = classic()
        lua.execute("""
            fullScan()
            F.Scan.last.groups=nil
            putBag(0,1,30,1)
            UI.show('sell')
            for _,row in ipairs(UI.sellTable.rows) do
                if row.key=='i:30' then row:Click(); break end
            end
            run(1.1);answer();UI.refresh()
            assert(UI.sellPrice:GetText()~='' and not lastCall('PostItem'))
            UI.postButton:Click()
            assert(lastCall('PostItem') and not UI.sellSelected)
            fire('AUCTION_HOUSE_AUCTION_CREATED',777)
            owned={{auctionID=5,itemKey={itemID=10},quantity=20,buyoutAmount=150,status=0,timeLeftSeconds=7200}}
            fire('OWNED_AUCTIONS_UPDATED')
            UI.show('auctions')
            UI.auctionTable.rows[1]:Click()
            assert(UI.cancelAuction:IsEnabled() and not lastCall('CancelAuction'))
            UI.cancelAuction:Click()
            assert(lastCall('CancelAuction')[2]==5)
        """)
        clean(lua)

    def test_summary_stops_above_the_mode_button_and_recovers(self):
        lua = classic()
        lua.execute(r"""
            fullScan()
            UI.show('deals:all')
            local capacity = 3
            UI.leftPanel.GetHeight=function()
                return -UI.summaryTop + UI.SUMMARY_BOTTOM + capacity * UI.SUMMARY_LINE
            end
            UI.refreshSummary()
            assert(select(2,UI.summary:GetText():gsub('\n',''))==2)
            capacity=0
            UI.refreshSummary()
            assert(not UI.summary:IsShown() and UI.summary:GetText()=='')
            capacity=12
            UI.refreshSummary()
            assert(UI.summary:IsShown() and UI.summary:GetText():find('Sniper'))
        """)
        clean(lua)

    def test_site_history_ranges_local_priority_and_missing_buckets(self):
        for language in ("en", "uk"):
            with self.subTest(language=language):
                lua = classic(language)
                lua.execute("""
                    local M, scope = F.Market, F.Engine.scope()
                    local market = F.Data.market(F.db,scope)
                    local hour,day=math.floor(now/3600),math.floor(now/86400)
                    local h={days={{d=day,min=79,s=7}},shared={from='community',at=now,m=100}}
                    market.siteAt,market.history['c:10']=now,h
                    for i=29,0,-1 do h.sharedDays=M.ringPut(h.sharedDays,day-i,100+i,30) end
                    for i=23,0,-1 do h.siteHours=M.ringPut(h.siteHours,hour-i,100+i,24) end
                    h.hr=M.ringPut(nil,hour,112,24)
                    h.mo=M.ringPut(nil,day,111,30)
                    local original=h.sharedDays
                    UI.showHistory('c:10',link(10))
                    local w=UI.historyFrame
                    assert(w.range=='month' and not w.ranges.month:IsEnabled())
                    assert(#w.chart.series.usual==30 and #w.bars==30)
                    assert(w.chart.series.usual[30].v==111 and w.bars[30].sold:IsShown())
                    assert(w.bars[30].cheap:IsShown() and w.bars[30].price:IsShown())
                    assert(not w.bars[1].cheap:IsShown() and not w.bars[1].sold:IsShown())
                    w.ranges.week:Click()
                    assert(w.range=='week' and #w.chart.series.usual==7)
                    assert(not w.bars[8].price:IsShown() and w.bars[7].sold:IsShown())
                    w.ranges.hours:Click()
                    assert(w.range=='hours' and #w.chart.series.usual==24)
                    assert(w.summary:GetText():find(F.Locale.text('Hourly prices • yellow: usual • blue: cheapest'),1,true))
                    assert(w.chart.series.usual[24].v==112)
                    assert(not w.bars[24].cheap:IsShown() and not w.bars[24].sold:IsShown())
                    UI.hoverChart(w.chart,UI.CHART.width)
                    assert(w.chart.cross:IsShown() and w.chart.read:GetText():find(date('%H:%M',hour*3600),1,true))
                    w.ranges.month:Click()
                    assert(not w.chart.cross:IsShown() and w.chart.read:GetText()=='')
                    assert(h.sharedDays==original and not h.days[1].m)
                    UI.showHistory('c:20',link(20))
                    assert(w.chart.empty:IsShown() and not w.bars[30].price:IsShown())
                    local other={siteHours=M.ringPut(nil,hour-4,120,24)}
                    other.siteHours=M.ringPut(other.siteHours,hour-1,102,24)
                    market.history['c:20']=other
                    w.ranges.hours:Click()
                    assert(w.key=='c:20' and #w.chart.series.gaps>0 and #w.chart.series.usual==2)
                    assert(w.bars[20].price:IsShown() and w.bars[23].price:IsShown())
                    assert(not w.bars[21].price:IsShown() and not w.bars[22].price:IsShown())
                """)
                clean(lua)

    def test_observed_times_change_with_range_and_keep_posting_forecast_separate(self):
        lua = classic()
        lua.execute(r"""
            local market,M,U=F.Data.market(F.db,F.Engine.scope()),F.Market,F.Util
            local day,hour=math.floor(now/86400),math.floor(now/3600)
            local h={days={{d=day,min=12}},t={site=true,w={1,1.2,1,1},p={1,1,1},wn={1,1,1,1},pn={2,2,2}}}
            market.history['c:10']=h
            for _,p in ipairs({{29,61},{22,170},{6,90},{5,152},{3,90},{0,102}}) do
                h.sharedDays=M.ringPut(h.sharedDays,day-p[1],p[2],30)
            end
            for _,p in ipairs({{23,92},{19,124},{6,101},{1,124}}) do
                h.siteHours=M.ringPut(h.siteHours,hour-p[1],p[2],24)
            end
            h.hr=M.ringPut(nil,hour-6,75,24)
            UI.showHistory('c:10',link(10))
            local w=UI.historyFrame
            local forecast=w.reference:GetText()
            assert(
                forecast:find('Site estimate')
                    and (forecast:find('AM') or forecast:find('PM') or forecast:find('Any time')),
                forecast
            )
            local function observed(unit,low,lowPrice,high,highPrice)
                local fmt=unit==3600 and '%d.%m %H:%M' or '!%d.%m'
                local buy,sell=w.timing:GetText():match('([^\n]+)\n([^\n]+)')
                assert(buy and buy:find('Best time to buy') and buy:find('Observed low'))
                assert(sell and sell:find('Best time to sell') and sell:find('Observed high'))
                assert(buy:find(date(fmt,low*unit),1,true) and buy:find(U.exactMoney(lowPrice),1,true),buy)
                assert(sell:find(date(fmt,high*unit),1,true) and sell:find(U.exactMoney(highPrice),1,true),sell)
                assert(w.reference:GetText()==forecast)
            end
            observed(86400,day-29,61,day-22,170)
            w.ranges.week:Click()
            observed(86400,day-3,90,day-5,152)
            w.ranges.hours:Click()
            observed(3600,hour-6,75,hour-1,124)
            w.ranges.month:Click()
            observed(86400,day-29,61,day-22,170)
            UI.showHistory('c:20',link(20))
            assert(w.timing:GetText()=='')
            market.history['c:20']={days={{d=day-1,min=50},{d=day,min=50}}}
            UI.showHistory('c:20',link(20))
            assert(w.timing:GetText():find('Cheapest') and w.timing:GetText():find('Same price'))
            assert(not w.timing:GetText():find('Best time'))
            w.ranges.hours:Click()
            assert(w.timing:GetText()=='')
        """)
        clean(lua)

    def test_best_time_distinguishes_flat_partial_and_missing_patterns(self):
        lua = classic()
        lua.execute("""
            local market=F.Data.market(F.db,F.Engine.scope())
            local h={scan={at=now,market=100}}
            market.scannedAt=now
            market.history['c:10']=h
            UI.showHistory('c:10',link(10))
            local w=UI.historyFrame
            assert(w.timing:GetText():find('Only one price') and w.reference:GetText():find('not enough scans'))
            h.t={site=true,w={1,1,1,1},p={1,1,1},wn={1,1,1,1},pn={2,2,2}}
            UI.showHistory('c:10',link(10))
            assert(w.timing:GetText():find('Only one price') and w.reference:GetText():find('No clear pattern'))
            for _,axis in ipairs({'p','w'}) do
                h.t[axis][2]=1.20
                UI.showHistory('c:10',link(10))
                local t=w.timing:GetText()
                assert(t:find('Only one price') and not t:find('Best time'))
                local expected = axis == 'p' and '6 AM - 12 PM' or 'Any time'
                assert(w.reference:GetText():find(expected, 1, true), w.reference:GetText())
                assert(w.reference:GetText():find('Site estimate'))
                UI.tipCache=nil
                tooltipLines={}
                GameTooltip.itemLink=link(10)
                tooltipCalls[1](GameTooltip)
                assert(table.concat(tooltipLines,' '):find(axis=='p' and '~6 AM - 12 PM' or '~Any time',1,true))
                h.t[axis][2]=1
            end
        """)
        clean(lua)

    def test_classic_tooltip_coin_markup_and_repeated_hover(self):
        for language in ("en", "uk"):
            with self.subTest(language=language):
                lua = classic(language)
                lua.execute(SITE[len(SETUP):] + r"""
                    measureText,F.Util.coins=true,true
                    UI.tipTextWidth("")
                    -- Simulate a hidden FontString counting raw texture file names.
                    UI.tipMeter.GetUnboundedStringWidth=function(self)
                        local text=self:GetText()
                        local _,letters=text:gsub("[^\128-\191]", "")
                        return letters*6
                    end
                    local coins=F.Util.money(435)
                    assert(coins:find("|T",1,true))
                    assert(UI.tipTextWidth(coins)==4*6+2*11)
                    F.Util.moneyIcons=nil
                    assert(UI.tipTextWidth(F.Util.money(435))==4*6+2*10)
                    GameTooltip.itemLink=link(10)
                    local function hover()
                        tooltipLines={}
                        tooltipCalls[1](GameTooltip)
                        local top,bottom=tooltipLines[1],tooltipLines[#tooltipLines]
                        assert(top:find("===.*FOREVER FLIP") and bottom:find(" X "))
                        assert(UI.tipTextWidth(top)<=420 and UI.tipTextWidth(bottom)<=420)
                        assert(math.abs(UI.tipTextWidth(top)-UI.tipTextWidth(bottom))<=6)
                        local tip=table.concat(tooltipLines," | ")
                        assert(tip:find(UI.siteDemandNote(),1,true) and tip:find("|T",1,true))
                        return tip
                    end
                    local first=hover()
                    assert(hover()==first)
                    UI.tipCache=nil
                    assert(hover()==first)
                    local found=false
                    for i,c in ipairs(UI.tipCache.calls) do
                        if c[2]:find(F.Locale.text("Median AH price"),1,true) then
                            local nextLine=UI.tipCache.calls[i+1]
                            assert(c[1]=="AddDoubleLine" and c[3]:find("|T",1,true))
                            assert(nextLine[1]=="AddLine" and nextLine[6]==true)
                            assert(nextLine[2]:find(F.Locale.text("shared by"),1,true))
                            found=true
                        end
                    end
                    assert(found)
                """)
                clean(lua)

    def test_classic_tooltip_wraps_wide_pairs_and_bounds_unreliable_measurements(self):
        lua = classic()
        lua.execute("""
            measureText,CHAR_WIDTH=true,11
            local rec,out=UI.tipRecorder(),UI.tipRecorder()
            local value="(14 min ago, shared by Site)  2s 25c"
            UI.tipPair(rec,"Median AH price",value,1,1,1)
            assert(rec.calls[1][1]=="AddDoubleLine")
            out.Show=function() end
            out.NumLines=function() error("restricted") end
            out.GetName=function() error("restricted") end
            UI.tipBlock(out,rec.calls,"Alliance AH")
            assert(out.calls[2][1]=="AddLine" and out.calls[2][6]==true)
            assert(out.calls[2][2]:find(value,1,true))
            for _,width in ipairs({0.01,0,-1,math.huge,1e9,false}) do
                UI.tipMeter.GetUnboundedStringWidth=function(self)
                    if width==false then error("restricted") end
                    return width*#self:GetText()
                end
                UI.tipMeter.GetStringWidth=function() end
                UI.tipRules,out.calls=nil,{}
                UI.tipBlock(out,rec.calls,"Neutral AH")
                assert(#out.calls==3 and out.calls[1][2]:find("NEUTRAL AH"))
                for _,line in ipairs({out.calls[1][2],out.calls[3][2]}) do
                    assert(select(2,line:gsub("=",""))<=66)
                end
            end
        """)
        clean(lua)

    def test_site_demand_labels_on_history_tooltip_price_check_and_sell(self):
        lua = classic()
        lua.execute(SITE + """
            local h=F.db.markets[scope].history[key]
            tooltipLines={}
            GameTooltip.itemLink=link(10)
            for _, fn in ipairs(tooltipCalls) do fn(GameTooltip) end
            local tip=table.concat(tooltipLines, ' | ')
            assert(tip:find('shared by Site',1,true),tip)
            assert(tip:find('Estimated sales / day',1,true) and tip:find(UI.siteDemandNote(),1,true),tip)
            UI.showHistory(key,link(10))
            local w=UI.historyFrame
            assert(w.summary:GetText():find('(Site)',1,true),w.summary:GetText())
            F.db.settings.autoScan=false
            F.db.settings.autoVerify=false
            putBag(0,1,10,2)
            F.AH.invalidateBags()
            UI.show('sell')
            UI.selectSell(F.AH.bagItems()[1])
            assert(UI.sellSelected and UI.sellSelected.key==key)
            UI.refreshSell()
            UI.sellPrice:SetText('2s')
            UI.refreshSell()
            local msg=UI.sellBox.full()
            assert(msg:find(UI.siteDemandNote(),1,true),msg)
            assert(msg:find(UI.C.warn..'~2.0|r',1,true),msg)
            local check=table.concat(UI.checkLines(D.checkAt(key,100,2,nil,nil,at+4*3600)),' | ')
            assert(check:find(UI.C.dim..'~4.0|r',1,true) and check:find('Site (old data)',1,true),check)
            M.recordSales(h,{},900,now)
            UI.showHistory(key,link(10))
            assert(w.summary:GetText():find('(FF + Site)',1,true),w.summary:GetText())
        """)
        clean(lua)

    def test_classic_advisor_plan_has_no_sniper_learning_or_reset_controls(self):
        lua = classic()
        lua.execute("""
            UI.show('advisor:plan')
            UI.refresh()
            assert(not UI.advisorButtons.sniper)
            assert(not UI.advisorButtons.adaptive)
            assert(not UI.advisorReset)
            assert((UI.advisorText:GetText() or '') == '')
        """)
        clean(lua)

    def test_classic_advisor_can_remove_a_site_section(self):
        lua = classic()
        lua.execute('''
            ForeverFlipPlans={generated=now,plans={{id=77,title='Classic plan',state='active',scope=F.Engine.scope(),
                items={{item=10,action='buy_and_sell',quantity=2,max=100,target=120}}}}}
            StaticPopupDialogs={};local asked
            StaticPopup_Show=function(name) asked=name end
            UI.show('advisor:plan');UI.refresh()
            local item
            for _,r in ipairs(UI.advisorTables.plan.rows) do
                if r:IsShown() and r.action=='siteitem' then item=r end
            end
            assert(item,'site section is shown')
            item.scripts.OnClick(item,'RightButton')
            assert(asked=='FOREVERFLIP_ADVISOR_DELETE','section asks first')
            StaticPopupDialogs[asked].OnAccept();UI.refresh()
            assert(#F.Plans.list(F.Engine.scope())==0,'section is hidden')
        ''')
        clean(lua)
