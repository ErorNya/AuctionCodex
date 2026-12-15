"""Realm reporting, display-only range selections and the optional panel display."""
import unittest
import xml.etree.ElementTree as ET

from test_addon import ADDON, SETUP, run, runtime


BASE = SETUP + '''
local F, D, A, UI = AuctionCodex, AuctionCodex.Data, AuctionCodex.Analytics, AuctionCodex.UI
local me, alt = F.Engine.char(), D.char(F.db, 'Realm-Alt')
local function buy(char, key, at, n, amount, side)
    D.addPosition(char, key, 'Linen Cloth', n, amount, 'flip', 150, at)
    D.log(char, {kind='buy', key=key, at=at, name='Linen Cloth', qty=n, amount=amount, scope=side})
end
local function sale(char, at, amount, profit)
    D.log(char, {kind='sell', key='c:10', name='Linen Cloth', qty=1, at=at, amount=amount, profit=profit})
end
local ctrl, shift = false, false
function IsControlKeyDown() return ctrl end
function IsShiftKeyDown() return shift end
'''


class RealmTests(unittest.TestCase):
    def test_strategy_period_matches_the_overview_on_both_boundaries(self):
        run(BASE + '''
        local day = 86400
        for _,days in ipairs({1,7,30}) do
            local stop = (math.floor(now / day) + 1) * day
            local start = stop - days * day
            if days == 1 then start,stop = A.dayStart(now) end
            local owner = 'Realm-Edge'..days
            local c = D.char(F.db, owner)
            buy(c, 'c:10', start - 1, 1, 500)
            buy(c, 'c:11', start, 1, 120)
            buy(c, 'c:12', now, 1, 130)
            buy(c, 'c:13', stop, 1, 600)
            local overview = A.results(days,now,owner)
            local strategy = A.strategies(days,now,owner)[1]
            assert(overview.spent == 250 and strategy.spent == overview.spent, days..': '..strategy.spent)
            assert(strategy.lots == 2 and strategy.held == 250)
        end
        ''')

    def test_partial_lot_strategy_costs_add_up_in_copper_across_characters(self):
        run(BASE + '''
        for _,c in ipairs({me,alt}) do
            buy(c, 'c:10', now-3600, 3, 100)
            local cost = D.sale(c, 'c:10', 'Linen Cloth', 1, 200, now-300)
            sale(c, now-300, 200, 200-cost)
        end
        for _,days in ipairs({7,30}) do
            local a,b = A.strategies(days,now)[1], A.strategies(days,now,'Realm-Alt')[1]
            local all = A.strategies(days,now,true)[1]
            assert(a.profit == 167 and b.profit == 167 and all.profit == a.profit + b.profit, all.profit)
            assert(all.held == 134 and all.held == a.held + b.held, all.held)
            assert(all.used + all.held == all.spent and all.profit == A.results(days,now,true).profit)
        end
        UI.show('stats'); UI.statsScope:Click(); UI.marketPanel:Show(); UI.viewButtons.strategies:Click()
        ctrl=true; UI.marketTable.rows[1]:Click()
        assert(UI.marketText:GetText():find('Profit 3s 34c'), UI.marketText:GetText())
        ''')

    def test_half_copper_rounds_toward_the_cost_of_the_units_sold(self):
        run(BASE + '''
        buy(alt, 'c:10', now-3600, 2, 101)
        local cost = D.sale(alt, 'c:10', 'Linen Cloth', 1, 200, now-300)
        sale(alt, now-300, 200, 200-cost)
        local s = A.strategies(7,now,true)[1]
        assert(cost == 51 and s.used == cost and s.held == 50 and s.profit == 149, s.profit)
        assert(s.held == A.results(7,now,true).held)
        ''')

    def test_rates_use_units_and_posts_and_calibration_keeps_sellers_apart(self):
        run(BASE + '''
        me.stats['c:10']={name='Linen Cloth',bought=10,sold=9,days=9,profit=105}
        alt.stats['c:10']={name='Linen Cloth',bought=1,sold=1,days=6,profit=-55}
        me.rates={['linen cloth']={sold=8,failed=2}}
        alt.rates={['linen cloth']={sold=1,failed=1}}
        local rows=A.itemStats(true)
        assert(#rows==1 and rows[1].profit==50 and rows[1].days==1.5 and rows[1].rate==0.75)
        local at=now-F.Market.SURE_HOURS*3600-5
        for i=1,A.CALIBRATION_MIN do
            D.log(me,{kind='post',key='c:10',qty=1,sure=0.8,at=at})
        end
        sale(alt,at+1,200,100)
        local cal=A.calibration(now,true)
        assert(cal and cal.observed==0)
        assert(A.summary(7,true).profit==A.results(7,now,true).profit)
        ''')

    def test_calendar_boundaries_daily_records_and_no_gold_requirement(self):
        run(BASE + '''
        local day = 86400
        local start = math.floor(now / day) * day
        sale(D.char(F.db, 'Realm-Two-Alt'), now, 9999, 9999)
        sale(D.char(F.db, 'Other-Alt'), now, 9999, 9999)
        sale(me, start - 30 * day, 100, 19)
        sale(me, start - 29 * day, 100, 17)
        sale(me, start - 6 * day, 100, 7)
        sale(alt, start - 7 * day, 100, 11)
        for i=1,501 do sale(alt, now, 100, 2) end
        D.log(alt, {kind='transfer',at=now,key='c:10',amount=999,profit=999,qty=1})
        assert(#alt.journal == 500 and #A.characters(true) == 2)
        for _,days in ipairs({7,30}) do
            local all = A.results(days,now,true)
            local a,b = A.results(days,now), A.results(days,now,'Realm-Alt')
            assert(all.profit == a.profit + b.profit and all.profit == (days==7 and 1009 or 1037))
            assert(all.sales == (days==7 and 502 or 504))
            for i,d in ipairs(all.days) do
                assert(d.profit == a.days[i].profit + b.days[i].profit)
            end
        end
        assert(A.results(1,now,true).profit==998)
        assert(A.realm(7,now).chars==2)
        local csv=A.csv(true)
        assert(csv:find('last_500') and csv:find('Realm%-Alt') and csv:find('Realm%-Me'))
        assert(not csv:find('Realm%-Two') and not csv:find('Other%-Alt'))
        assert(csv:find('first_local,last_local,coverage,timezone') and csv:find('transfer'))
        assert(A.csv(true)==csv and not A.csv():find('Realm%-Alt'))
        ''')

    def test_exact_realm_and_legacy_journals_are_read_only(self):
        run(BASE + '''
        GetRealmName = function() return 'Realm-Two' end
        local old = {journal={{kind='buy',at=now,key='c:10',qty=3,amount=100}}}
        F.db.chars['Realm-Two-Guest'] = old
        buy(me,'c:10',now,1,333)
        assert(A.results(7,now,true).spent==100)
        UI.show('journal'); UI.journalScope:Click()
        assert(UI.lotTable.total==1 and UI.lotTable.rows[1].cols[8]:GetText()=='Guest')
        UI.lotTable.rows[1]:Click()
        assert(not UI.journalResolve.held:IsEnabled() and not UI.journalResolve.held:IsShown())
        assert(old.daily==nil and old.lots==nil and old.stats==nil and old.positions==nil)
        ''')

    def test_duplicate_lot_ids_owner_filter_house_csv_and_safe_reconciliation(self):
        run(BASE + '''
        buy(me,'c:10',now,2,100,'Realm-Alliance')
        buy(alt,'c:10',now,3,200,'Realm-Horde')
        UI.show('journal'); UI.journalScope:Click()
        local t=UI.lotTable
        assert(t.total==2 and t.headers[9]:IsShown() and t.sorted[1].id==t.sorted[2].id)
        assert(t.sorted[1].owner=='Realm-Alt' and t.sorted[2].owner=='Realm-Me')
        t.rows[1]:Click()
        assert(UI.journalSelected.owner=='Realm-Alt' and t.rows[1].selected:IsShown())
        assert(not t.rows[2].selected:IsShown() and UI.journalHistory.lines[1]:find('Alt'))
        UI.journalResolve.held.scripts.OnClick(UI.journalResolve.held)
        assert(not alt.lots[1].reconciled and not me.lots[1].reconciled)
        UI.journalCharacter:Click()
        assert(t.total==1 and t.sorted[1].owner=='Realm-Alt')
        UI.journalCharacter:Click()
        UI.journalHouseButton:Click()
        assert(t.total==1 and t.sorted[1].owner=='Realm-Me')
        UI.exportButton:Click()
        local csv=UI.exportFrame.box:GetText()
        assert(csv:find('Alliance') and not csv:find('Horde'))
        UI.journalHouseButton:Click()
        assert(t.total==1 and t.sorted[1].owner=='Realm-Alt')
        UI.show('analytics')
        assert(UI.analyticsScope:GetText()=='All characters')
        assert(UI.overview.last[1].spent==300)
        UI.analyticsScope:Click()
        assert(UI.overview.last[1].spent==100)
        UI.show('stats'); UI.statsScope:Click()
        assert(UI.statsTable.sorted[1].bought==5 and UI.statsTable.sorted[1].stock==5)
        ''')


class MeasureTests(unittest.TestCase):
    def test_automatic_price_results_switch_drops_hidden_selections(self):
        run(BASE + '''
        buy(me,'c:10',now-3600,2,100)
        local deals = {{key='c:10',price=100},{key='c:11',price=120}}
        local history = D.market(F.db, F.Engine.scope()).history
        history['c:10'] = {scan={low=101}}
        F.Deals.list = deals
        UI.show('stats')
        local prices, trades = UI.priceTable, UI.statsTable
        ctrl = true
        prices.rows[1]:Click()
        UI.refreshStats()
        assert(UI.statsText:GetText():find('Rows 1') and UI.statsText:GetText():find('1s 1c'))
        F.Deals.list = {}
        UI.refreshStats()
        assert(UI.tradeList:IsShown() and not UI.statsText:GetText():find('Rows 1'))
        trades.rows[1]:Click()
        assert(UI.statsText:GetText():find('Rows 1'))
        history['c:10'].scan.low = 502
        F.Deals.list = deals
        UI.refreshStats()
        assert(not UI.statsText:GetText():find('Rows 1'), UI.statsText:GetText())
        assert(not next(prices.measure.ids) and not prices.measure.anchor and not prices.rows[1].measureMark:IsShown())
        F.Deals.list = {}
        UI.refreshStats()
        assert(not UI.statsText:GetText():find('Rows 1'), UI.statsText:GetText())
        assert(not next(trades.measure.ids) and not trades.measure.anchor and not trades.rows[1].measureMark:IsShown())
        ''')

    def test_signed_copper_and_exact_incoming_and_outgoing_by_lot_owner(self):
        run(BASE + '''
        buy(me,'c:10',now,1,10001); buy(alt,'c:10',now,2,10002)
        me.lots[1].received=103
        UI.show('journal'); UI.journalScope:Click()
        ctrl=true; UI.lotTable.rows[1]:Click(); UI.lotTable.rows[2]:Click()
        local line=UI.journalHistory.lines[1]
        assert(line:find('Rows 2') and line:find('Cost 2g 0s 3c') and line:find('Received 1s 3c'),line)
        UI.lotTable.headers[9]:Click()
        assert(UI.journalHistory.lines[1]==line)
        UI.journalHouseButton:Click()
        assert(not next(UI.lotTable.measure.ids))
        me.stats['c:10'].profit=-20001; me.stats['c:10'].sold=1
        UI.show('stats'); UI.statsTable.rows[1]:Click()
        assert(UI.statsText:GetText():find('Profit -2g 0s 1c',1,true),UI.statsText:GetText())
        ''')

    def test_my_auctions_preserves_duplicate_items_and_drops_expired_ids(self):
        run(BASE + '''
        local a,b={key='c:10',id=10,qty=3,price=100,auctionID=11},{key='c:10',id=10,qty=4,price=200,auctionID=12}
        F.Trade.owned={a,b}
        UI.show('auctions')
        ctrl=true; UI.auctionTable.rows[1]:Click(); UI.auctionTable.rows[2]:Click()
        local line=UI.auctionTotal:GetText()
        assert(line:find('Rows 2') and line:find('units 7') and line:find('11s'),line)
        F.Trade.owned={b}; UI.refreshAuctions()
        assert(UI.auctionTotal:GetText():find('8s') and not UI.auctionTable.measure.ids[11])
        ''')

    def test_sorted_scroll_range_control_toggle_page_reset_and_link_precedence(self):
        run(BASE + '''
        for i=1,25 do buy(me,'c:'..i,now+i,2,100) end
        UI.show('journal')
        local t=UI.lotTable
        ctrl=true; t.rows[1]:Click(); ctrl=false
        assert(t.rows[1].measureMark:IsShown() and not UI.journalSelected)
        t.scroll(1)
        shift=true; t.rows[2]:Click(); shift=false
        local line=UI.journalHistory.lines[1]
        assert(line:find('Rows 5') and line:find('units 10') and line:find('Cost 5s') and line:find('Received'),line)
        ctrl=true; t.rows[2]:Click(); ctrl=false
        assert(UI.journalHistory.lines[1]:find('Rows 4'))
        t.headers[1]:Click()
        assert(UI.journalHistory.lines[1]:find('Rows 4'))
        shift=true; IsModifiedClick=function() return true end
        F.Compat.insertLink=function() return true end
        t.rows[2].link='item:10'; t.rows[2]:Click()
        assert(UI.journalHistory.lines[1]:find('Rows 4'))
        UI.show('journal:vendor'); UI.show('journal:all')
        assert(not next(t.measure.ids))
        ''')

    def test_selling_and_analytics_never_change_selected_trade_or_post(self):
        run(BASE + '''
        putBag(0,1,30,1); putBag(0,2,10,20)
        F.Trade.sellWay = function() return 'vendor',100,{vendor=100},{} end
        UI.show('sell')
        ctrl=true; UI.sellTable.rows[1]:Click(); ctrl=false
        shift=true; UI.sellTable.rows[2]:Click(); shift=false
        local line=UI.sellBox.lines[1]
        assert(line:find('Rows 2') and line:find('units 21') and line:find('21s'),line)
        assert(not UI.sellSelected and not F.Trade.pendingPost)
        buy(me,'c:10',now,3,100)
        local s=me.stats['c:10']; s.sold=2; s.profit=115
        UI.show('stats'); ctrl=true; UI.statsTable.rows[1]:Click(); ctrl=false
        line=UI.statsText:GetText()
        assert(line:find('Rows 1') and line:find('units 2') and line:find('Profit'),line)
        UI.marketPanel:Show(); sale(me,now,25,5)
        UI.viewButtons.results:Click()
        ctrl=true; UI.marketTable.rows[1]:Click(); ctrl=false
        assert(UI.marketText:GetText():find('Profit 5c'),UI.marketText:GetText())
        UI.viewButtons.strategies:Click()
        assert(not next(UI.marketTable.measure.ids))
        ''')


class BrokerTests(unittest.TestCase):
    def test_embedded_dependencies_create_one_object_fire_callbacks_and_open(self):
        lua = runtime()
        lua.execute('strmatch=string.match; securecallfunction = function(fn, ...) return fn(...) end')
        root = ADDON / 'Libs'
        for script in ET.parse(root / 'Libs.xml').getroot():
            path = root / script.attrib['file'].replace('\\', '/')
            if 'LibAHTab' not in path.parts:
                lua.execute(path.read_text(encoding='utf-8'))
        lua.execute('''
        local F, UI = AuctionCodex, AuctionCodex.UI
        local lib = LibStub:GetLibrary("LibDataBroker-1.1")
        money=30000
        UI.enteredWorld()
        local broker=lib:GetDataObjectByName("Auction Codex")
        assert(broker and broker.type=="data source" and broker.gold==30000)
        UI.enteredWorld(); assert(UI.broker==broker)
        local seen
        lib.RegisterCallback({}, "LibDataBroker_AttributeChanged_Auction Codex_text", function(_,name,k,v) seen=v end)
        money=50000; F.Deals.list={{},{}}; F.Scan.last={at=now-120}
        UI.updateBroker()
        assert(seen==broker.text and seen:find("2 deals") and seen:find("2 min ago") and broker.gold==50000,seen)
        local clicked
        UI.openFromButton=function(button) clicked=button end
        broker.OnClick(nil,"LeftButton"); assert(clicked=="LeftButton")
        local tip={}; broker.OnTooltipShow({AddLine=function(_,line) table.insert(tip,line) end})
        assert(tip[2]==seen)
        ''')
