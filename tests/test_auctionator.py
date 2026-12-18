"""Local price context, seller exclusions and reviewed shopping-list imports."""
import unittest

from test_addon import SETUP, run
from test_new_profile_preset import load


BASE = SETUP + """
local F=ForeverFlip
local S,UI,D,V=F.Shopping,F.UI,F.Deals,F.Sellers
local history=F.Data.market(F.db,F.Engine.scope()).history
local function checkErrors()
    local err=F.db.errors and F.db.errors[1]
    assert(not err,err and err.message)
end
"""

PRICE_DATABASE = """
local epoch=now-20*86400-8100
local price={l={},h={},a={},m=100000}
for i=0,21 do
    price.l[tostring(i)]=100+i
    price.h[tostring(i)]=10000+i
    price.a[tostring(i)]=i
end
local db={version=2,["10"]=price,["20"]=price,["gr:20:1"]=price}
AUCTIONATOR_PRICE_DATABASE={["Realm Alliance"]=db}
Auctionator={
    Database={db=db},Constants={IsForever=true,SCAN_DAY_0=epoch},
    Variables={GetConnectedRealmRoot=function() return "Realm Alliance" end},
    Utilities={SuffixBonusIDs={[12688]=1}}
}
"""
PRICES = BASE + PRICE_DATABASE

HOVER = """
GameTooltip.itemLink=link(10)
local function hover()
    tooltipLines={}
    for _, fn in ipairs(tooltipCalls) do fn(GameTooltip) end
    return table.concat(tooltipLines," | ")
end
"""

LISTS = BASE + """
local q='"Linen Cloth";;;;;;;;;1.25;;#;;4'
local input="My list^"..q
local old=C_Item.GetItemInfo
C_Item.GetItemInfo=function(id)
    if id=="Linen Cloth" then return old(10) end
    return old(id)
end
local apiCalls=0
AUCTIONATOR_SHOPPING_LISTS={{name="My list"},{name="temp",isTemporary=true}}
Auctionator={API={v1={
    GetShoppingListItems=function(caller,name)
        assert(caller=="ForeverFlip" and name=="My list")
        apiCalls=apiCalls+1
        return {q}
    end,
    ConvertFromSearchString=function(caller,query)
        assert(caller=="ForeverFlip" and query==q)
        apiCalls=apiCalls+1
        return {searchString="Linen Cloth",isExact=true,maxPrice=12500,quantity=4,categoryKey=""}
    end
}}}
"""


class AuctionatorTests(unittest.TestCase):
    def test_new_profile_shows_labelled_prices_before_any_scan_without_advice(self):
        load(PRICE_DATABASE).execute("""
        addItem(10,"Linen Cloth",100,"commodity")
        fire("PLAYER_LOGIN")
        fire("PLAYER_ENTERING_WORLD",true,false)
        local F=ForeverFlip
        local UI,D=F.UI,F.Deals
        local key="c:10"
        local market=F.Data.market(F.db,F.Engine.scope())
        assert(not market.history[key] and not UI.scanDataAt() and not F.Scan.last)
        """ + HOVER + """
        local text=hover()
        assert(text:find("No auction scan data") and text:find("Auctionator median low"),text)
        assert(text:find(F.Util.money(114),1,true))
        assert(not text:find("Recommendation") and not text:find("Median AH price"))
        assert(not text:find("Sure") and not text:find("Est./day",1,true))
        F.db.settings.tooltipSelling=false
        assert(not hover():find("Auctionator"))
        F.db.settings.tooltipSelling=true
        F.Engine.house="Neutral"
        assert(not hover():find("Auctionator"))
        F.Engine.house=nil
        UI.showHistory(key)
        local frame=UI.historyFrame
        assert(#frame.chart.series.auctionator==14 and #frame.chart.series.usual==0)
        assert(frame.reference:GetText():find("Auctionator"))
        assert(not D.usualOf(key) and not D.sureOf(key,114,1,now))
        assert(not D.rateOf(key,nil,114,now,1).known)
        assert(not market.history[key] and not UI.scanDataAt() and not F.Scan.last)
        assert(not (F.db.errors and F.db.errors[1]))
        """)

    def test_expired_history_does_not_hide_the_reference_or_make_the_house_fresh(self):
        run(PRICES + HOVER + """
        local key="c:10"
        local today=math.floor(now/86400)
        local market=F.Data.market(F.db,F.Engine.scope())
        market.scannedAt=now-UI.STALE_AFTER
        local h={days={{d=today-14,m=300}},mo=F.Market.ringPut(nil,today-14,300,F.Market.MONTH_KEPT)}
        history[key]=h
        local text=hover()
        assert(text:find("Last auction scan data") and text:find("Auctionator median low"),text)
        assert(not text:find("Recommendation") and not text:find("Sure"))
        UI.showHistory(key)
        assert(UI.historyFrame.reference:GetText():find("Auctionator"))
        assert(UI.localHistory(key,{days={},hr="",mo=""},now).reference==114)
        S.add(key,nil,2,"Linen Cloth",nil,75)
        UI.refreshShop()
        assert(UI.shopInsight.source:GetText():find("Auctionator median low"))
        assert(UI.shopInsight.price:GetText()==F.Util.insightMoney(114))
        local month=F.Market.rangePrices(UI.shopInsight.h,now,"month")
        assert(#month==15 and month[1].v==300 and month[15].v==120)
        assert(S.entry(key).max==0 and not D.usualOf(key) and not D.sureOf(key,114,1,now))
        assert(not D.rateOf(key,h,114,now,1).known and UI.staleData(now)==market.scannedAt)
        assert(#h.days==1 and h.days[1].m==300 and not h.scan)
        checkErrors()
        """)

    def test_tooltip_drops_cached_advice_the_instant_the_house_expires(self):
        run(PRICES + HOVER + """
        local market=F.Data.market(F.db,F.Engine.scope())
        market.scannedAt=now-UI.STALE_AFTER+1
        local fresh=hover()
        assert(fresh:find("Recommendation") and fresh:find("Auctionator median low"),fresh)
        now=now+1
        local warning=hover()
        assert(warning:find("Last auction scan data") and warning:find("Auctionator median low"),warning)
        assert(not warning:find("Recommendation") and not warning:find("Sure"))
        checkErrors()
        """)

    def test_previous_day_and_new_quote_both_survive_without_external_prices(self):
        run(PRICES + """
        local today=math.floor(now/86400)
        local key="c:10"
        local h={days={{d=today-1,m=450,min=400}},scan={at=now,market=345,low=320}}
        history[key]=h
        for i=1,2 do
            local display=UI.chartHistory(key,h,now)
            assert(#display.days==2 and display.days[1].m==450 and display.days[2].m==345)
            assert(display.days[2].min==320 and not display.days[2].auctionator)
            UI.showHistory(key)
            local frame=UI.historyFrame
            assert(#frame.chart.series.usual==2 and not frame.chart.series.auctionator)
            assert(#h.days==1 and F.Market.usual(h)==345)
            Auctionator=nil
        end
        checkErrors()
        """)

    def test_only_daily_lows_in_a_detached_read_only_ui_series(self):
        run(PRICES + """
        assert(not history["c:10"])
        S.add("c:10",nil,2,"Linen Cloth",nil,75)
        F.Scan.last={scope=F.Engine.scope(),at=now}
        assert(#F.Share.snapshot().items==0)
        local h=UI.localHistory("c:10",nil,now)
        assert(h and #h.days==14 and h.days[1].min==107 and h.days[14].min==120)
        assert(h.days[14].d==math.floor(now/86400) and h.days[14].n==20)
        assert(not h.days[14].s and h.reference==114 and h.source=="Auctionator")
        assert(UI.localHistory("c:10",nil,now)==h)
        UI.showHistory("c:10")
        local w=UI.historyFrame
        assert(w.summary:GetText():find("Auctionator") and w.reference:GetText():find("Auctionator"))
        assert(not w.bars[#w.bars].sold:IsShown() and w.bars[#w.bars].cheap:IsShown())
        assert(not history["c:10"] and S.entry("c:10").max==0 and #F.Share.snapshot().items==0)
        assert(not UI.localHistory("c:10",{scan={market=500}},now))
        assert(not UI.localHistory("c:10",{days={{d=math.floor(now/86400),min=300}}},now))
        assert(not UI.localHistory("c:10",{shared={}},now))
        checkErrors()
        """)

    def test_first_scan_keeps_its_quote_and_uses_only_missing_auctionator_days_on_the_chart(self):
        run(PRICES + """
        local today=math.floor(now/86400)
        local h={scan={at=now,market=345,low=320},mo=F.Market.ringPut(nil,today,345,F.Market.MONTH_KEPT)}
        history["c:10"]=h
        local display=UI.chartHistory("c:10",h,now)
        assert(#display.days==14 and display.days[14].m==345 and display.days[14].min==320)
        assert(not display.externalDays[today] and display.externalDays[today-1])
        assert(not UI.localHistory("c:10",h,now) and not h.days)
        UI.showHistory("c:10")
        local w=UI.historyFrame
        assert(#w.chart.series.usual==1 and #w.chart.series.auctionator==13)
        assert(w.chart.legend:GetText():find("Auctionator") and not w.reference:GetText():find("Auctionator"))
        local todayBar,yesterdayBar=w.bars[#w.bars],w.bars[#w.bars-1]
        assert(todayBar.price:IsShown() and not yesterdayBar.price:IsShown())
        assert(not h.days and F.Market.usual(h)==345)
        h.days={{d=today,m=345,min=320,s=2}}
        UI.showHistory("c:10")
        assert(todayBar.sold:IsShown() and not yesterdayBar.sold:IsShown() and #h.days==1)
        h.days[2]={d=today-1,m=360,min=310}
        assert(UI.chartHistory("c:10",h,now)==h)
        checkErrors()
        """)

    def test_regionally_unique_names_must_match_the_active_game_rules_and_faction(self):
        run(PRICES + """
        GetRealmName=function() return "" end
        GetNormalizedRealmName=function() return "" end
        GetCurrentRegionName=function() return "EU" end
        F.db.realmName=nil
        RegionalUniqueNamesEnabled=function() return true end
        Enum.GameRule={PvPRuleset=1,RPRuleset=2,HardcoreRuleset=3}
        C_GameRules={IsGameRuleActive=function(rule) return rule==1 end}
        local root="PvP Alliance"
        Auctionator.Variables.GetConnectedRealmRoot=function() return root end
        for _, name in ipairs({"PvP Alliance","PvE Alliance","PvP Horde","HC Alliance"}) do
            AUCTIONATOR_PRICE_DATABASE[name]=db
        end
        assert(UI.localHistory("c:10",nil,now))
        root="PvE Alliance";assert(not UI.localHistory("c:10",nil,now))
        root="PvP Horde";assert(not UI.localHistory("c:10",nil,now))
        root="HC Alliance";assert(not UI.localHistory("c:10",nil,now))
        checkErrors()
        """)

    def test_active_database_scope_and_gear_translation_are_required(self):
        run(PRICES + """
        assert(UI.localHistory("g:20:#14296",nil,now))
        assert(not UI.localHistory("g:20:#1",nil,now))
        assert(not UI.localHistory("g:20:unknown",nil,now))
        assert(not F.Compat.auctionatorPrices({id=10},"Neutral",false))
        assert(not F.Compat.auctionatorPrices({id=10},"Alliance",true))
        C_AddOns={IsAddOnLoaded=function() return false end}
        assert(not UI.localHistory("c:10",nil,now))
        C_AddOns=nil
        Auctionator.Config={Get=function() return true end,Options={NO_PRICE_DATABASE="disabled"}}
        assert(not UI.localHistory("c:10",nil,now))
        Auctionator.Config=nil
        db.version=3
        assert(not UI.localHistory("c:10",nil,now))
        db.version=2; Auctionator.Database.db={}
        assert(not UI.localHistory("c:10",nil,now))
        Auctionator.Database.db=db; db.serialized=true
        assert(not UI.localHistory("c:10",nil,now))
        db.serialized=nil; Auctionator.Variables.GetConnectedRealmRoot=function() error("disabled") end
        assert(not UI.localHistory("c:10",nil,now))
        Auctionator=nil
        UI.showHistory("c:10")
        assert(not UI.historyFrame.summary:GetText():find("Auctionator"))
        checkErrors()
        """)

    def test_button_and_paste_have_the_same_review_and_copper_quantities(self):
        run(LISTS + """
        UI.show("shop")
        assert(UI.shopAuctionator:IsShown())
        UI.shopAuctionator:Click()
        local w=UI.shoppingDialog
        assert(w.rows[1].title:GetText()=="My list" and not w.rows[2].button:IsShown())
        w.rows[1].button:Click()
        assert(apiCalls==2 and not S.saved("c:10"))
        local first=w.preview.rows[1]
        assert(first.max==12500 and first.qty==4 and first.key=="c:10")
        w.close:Click()
        UI.shopImport:Click()
        UI.exportFrame.box:SetText(input)
        UI.exportFrame.import:Click()
        local e=w.preview.rows[1]
        assert(#w.preview.rows==1 and e.key==first.key and e.max==first.max and e.qty==first.qty)
        assert(e.state=="ready" and not S.saved("c:10"))
        w.apply:Click()
        assert(S.saved("c:10").max==12500 and S.saved("c:10").qty==4)
        assert(w.preview.counts.imported==1 and not w.apply:IsEnabled())
        checkErrors()
        """)

    def test_drafts_do_not_broaden_existing_rules_or_drop_filters(self):
        run(LISTS + """
        local p=S.preview(input..'^Linen Cloth;;;;;;;;0.1;^Linen Cloth;;;;;;;;;2;3^Unknown;;;;;;;;;1')
        assert(p.counts.ready==1 and p.counts.draft==3)
        assert(p.rows[2].reason=="price" and p.rows[2].min==1000 and p.rows[3].reason=="filters" and p.rows[4].reason=="unknown")
        S.add("c:10",5,1,"Linen Cloth")
        assert(S.applyPreview(p).conflict==1 and S.saved("c:10").max==5)
        S.remove("c:10")
        local dup=S.preview(input.."^Linen Cloth;;;;;;;;;3")
        assert(S.applyPreview(dup).conflict==2 and not S.saved("c:10"))
        S.block("c:10","Linen Cloth")
        assert(S.applyPreview(S.preview(input)).skipped==1 and not S.saved("c:10"))
        assert(S.preview("x^bad;id=10;qty=-2;max=90%").counts.skipped==1)
        assert(S.preview("x^Linen Cloth;;;;;;;;;2;;;;-2").counts.skipped==1)
        local many=S.preview("x"..string.rep("^"..q,501))
        assert(#many.rows==500 and many.extra==1)
        assert(S.preview(string.rep("x",100001)).error=="limit")
        Auctionator.API.v1.GetShoppingListItems=function() error("unloaded") end
        assert(S.preview(nil,"My list").error=="api")
        checkErrors()
        """)

    def test_price_range_is_identical_in_button_paste_preview_export_and_restoration(self):
        run(LISTS + """
        q='"Linen Cloth";;;;;;;;0.5;1.25;;#;;4'
        Auctionator.API.v1.ConvertFromSearchString=function(caller,term)
            assert(caller=="ForeverFlip" and term==q)
            return {searchString="Linen Cloth",isExact=true,minPrice=5000,maxPrice=12500,quantity=4}
        end
        local a=S.preview(nil,"My list")
        local b=S.preview("My list^"..q)
        for _,p in ipairs({a,b}) do
            local e=p.rows[1]
            assert(e.state=="ready" and e.min==5000 and e.max==12500 and e.qty==4)
        end
        UI.show("shop"); UI.previewShopping(b)
        local w=UI.shoppingDialog
        assert(w.rows[1].title:GetText():find("50s",1,true))
        w.apply:Click()
        local text=S.export()
        assert(text:find("min=5000;max=12500;qty=4",1,true),text)
        S.remove("c:10")
        assert(S.import(text)==1 and S.saved("c:10").min==5000)
        local old=S.saved("c:10")
        S.remove("c:10");S.block("c:10","Linen Cloth",old);S.unblock("c:10",true)
        assert(S.saved("c:10").min==5000)
        S.import("Forever Flip^Cloth;id=10;min=1;max=9000;qty=1")
        assert(S.saved("c:10").min==5000 and S.saved("c:10").max==12500)
        S.remove("c:10"); assert(S.applyPreview(S.preview(text)).imported==1)
        assert(S.saved("c:10").min==5000)
        checkErrors()
        """)

    def test_preview_and_saved_limits_keep_copper_even_in_short_money_style(self):
        run(LISTS + """
        F.db.settings.moneyStyle="short"
        UI.show("shop")
        for _,minimum in ipairs({"1.0001",""}) do
            local p=S.preview('My list^"Linen Cloth";;;;;;;;'..minimum..';7.552;;#;;22')
            UI.previewShopping(p)
            local w=UI.shoppingDialog
            local title=w.rows[1].title:GetText()
            local range=minimum~="" and "1.0001g – 7.552g" or "7.552g"
            assert(title:find("×22",1,true) and title:find(range,1,true),title)
            w.apply:Click()
            UI.refreshShop()
            local limit=UI.shopTable.rows[1].cols[1]:GetText()
            assert(limit==range:gsub(" ",""),limit)
            S.remove("c:10")
        end
        checkErrors()
        """)

    def test_invalid_or_inverted_price_ranges_are_skipped_and_missing_caps_can_be_supplied(self):
        run(LISTS + """
        local p=S.preview("List^Linen Cloth;;;;;;;;2;1^Linen Cloth;;;;;;;;-1;2^Linen Cloth;;;;;;;;.00001;2^Linen Cloth;;;;;;;;oops;2^Cloth;id=10;min=100;max=20^Cloth;id=10;min=bad;max=200")
        assert(S.applyPreview(p).skipped==6 and not S.saved("c:10"))
        local n,skipped=S.import("Forever Flip^Cloth;id=10;min=100;max=20^Cloth;id=10;min=bad;max=200")
        assert(n==0 and skipped==2)
        assert(not S.add("c:10",100,2,"Cloth",nil,nil,101))
        q='"Linen Cloth";;;;;;;;2;1;;#;;4'
        Auctionator.API.v1.ConvertFromSearchString=function()
            return {searchString="Linen Cloth",minPrice=20000,maxPrice=10000,quantity=4}
        end
        assert(S.preview(nil,"My list").counts.skipped==1)
        p=S.preview("List^Linen Cloth;;;;;;;;0.5;")
        UI.show("shop");UI.previewShopping(p)
        local w=UI.shoppingDialog
        w.rows[1].button:Click();w.price:SetText("20s");w.apply:Click()
        assert(not p.rows[1].max and not S.saved("c:10"))
        w.price:SetText("50s");w.apply:Click();w.apply:Click()
        assert(S.saved("c:10").min==5000 and S.saved("c:10").max==5000)
        checkErrors()
        """)

    def test_percentage_caps_keep_floors_and_stop_when_the_market_falls_below_them(self):
        run(BASE + """
        local p=S.preview("Forever Flip^Cloth;id=10;min=500;max=80%;qty=4")
        assert(S.applyPreview(p).imported==1)
        local h={scan={at=now,market=1000}}
        history["c:10"]=h
        local rows={{unit=500,qty=2},{unit=800,qty=2},{unit=801,qty=1}}
        local d=S.evaluate(rows,"c:10",100000)
        assert(d and d.qty==4 and d.cost==2600)
        assert(S.export():find("min=500;max=80%",1,true))
        S.widen("c:10",900,7,"Cloth")
        assert(S.entry("c:10").min==500 and S.entry("c:10").percent==80)
        assert(not S.add("c:10",400,5,"Cloth") and S.saved("c:10").min==500)
        h.scan.market=600
        assert(not S.evaluate(rows,"c:10",100000))
        checkErrors()
        """)

    def test_items_select_only_matching_auction_ids_and_matching_owners(self):
        run(BASE + """
        S.add("i:30",35000,1,"Linen Bag",nil,nil,25000)
        local rows={{unit=24000,qty=1,auctionID=11,owner="Low"},
            {unit=25000,qty=1,auctionID=12,owner="Valid"},{unit=35000,qty=1,auctionID=13,owner="Other"}}
        fullScan()
        D.verifyCallback("i:30",rows,true)
        local d=D.get("i:30")
        assert(d and d.mode=="shop" and d.lots[1].auctionID==12 and d.sellerLots[1].owner=="Valid")
        V.set("Valid",true)
        D.verifyCallback("i:30",rows,true)
        d=D.get("i:30")
        assert(d.cost==35000 and d.lots[1].auctionID==13 and d.sellerLots[1].owner=="Other")
        V.set("Other",true)
        assert(not D.get("i:30"))
        checkErrors()
        """)

    def test_commodity_floor_blocks_an_earlier_stack_login_matches_and_changed_quotes(self):
        run(BASE + """
        addItem(40,"Wool Cloth",0,"commodity")
        addAuction(40,100,20)
        assert(S.add("c:40",120,4,"Wool Cloth",nil,nil,90))
        fullScan()
        local rows={{unit=89,qty=2},{unit=90,qty=4},{unit=120,qty=4}}
        D.verifyCallback("c:40",rows,true)
        assert(not D.get("c:40") and not S.evaluate(rows,"c:40",100000))
        history["c:40"].days[1].min=89
        assert(not S.loginCheck() and UI.shoppingMatches()==0)
        UI.show("shop");UI.refreshShop()
        assert(UI.shopTable.rows[1].cols[4]:GetText():find("below your minimum",1,true))
        history["c:40"].days[1].min=90
        assert(UI.shoppingMatches()==0, "a recent live check supersedes the daily low")
        now=now+301
        assert(S.loginCheck() and UI.shoppingMatches()==1)
        rows={{unit=90,qty=2},{unit=120,qty=3},{unit=121,qty=2}}
        local T=F.Trade
        local function buy()
            D.verifyCallback("c:40",rows,true)
            assert(D.get("c:40").cost==420 and T.buy("c:40"))
        end
        buy();T.onQuote(80,320)
        assert(not T.op and lastCall("CancelCommoditiesPurchase") and not T.confirm())
        run(1.1);answer()
        buy();T.onQuote(100,400)
        assert(not T.op and not T.confirm())
        run(1.1);answer()
        buy();T.onQuote(105,420)
        S.add("c:40",120,4,"Wool Cloth",nil,nil,110)
        assert(not T.confirm() and not T.op)
        S.add("c:40",120,4,"Wool Cloth",nil,nil,90)
        buy();T.onQuote(105,420)
        assert(T.confirm() and lastCall("ConfirmCommoditiesPurchase"))
        checkErrors()
        """)

    def test_plain_ids_need_a_maximum_and_legacy_rules_preserve_suffixes_and_percent(self):
        run(BASE + """
        local p=S.preview("i:10, i:30")
        assert(p.counts.draft==2 and p.rows[1].reason=="price")
        UI.show("shop")
        UI.previewShopping(p)
        local w=UI.shoppingDialog
        w.rows[1].button:Click()
        w.price:SetText("80%")
        w.apply:Click()
        assert(p.counts.ready==1 and p.rows[1].percent==80 and not S.saved("c:10"))
        w.apply:Click()
        assert(S.saved("c:10").percent==80 and not S.saved("i:30"))
        local legacy=S.preview("Goldwright^Blade;id=20;s=14296;max=75%;qty=2^Bag;id=30;max=12500")
        assert(S.applyPreview(legacy).imported==2)
        assert(S.saved("g:20:#14296").percent==75 and S.saved("g:20:#14296").qty==2)
        assert(S.saved("i:30").max==12500)
        checkErrors()
        """)

    def test_ambiguous_names_require_explicit_variant_selection(self):
        run(BASE + """
        F.db.gearEndings={[20]={[101]="axe",[102]="axe"}}
        F.Util.endingsChanged()
        local p=S.preview('Raid^"Axe";;;;;;;;;1.25;;;;3')
        assert(p.rows[1].reason=="choose" and #p.rows[1].choices==2)
        UI.previewShopping(p)
        local w=UI.shoppingDialog
        w.rows[1].button:Click()
        w.rows[2].button:Click()
        w.apply:Click()
        assert(not S.saved("g:20:#101") and S.saved("g:20:#102").max==12500)
        checkErrors()
        """)

    def test_api_and_text_keep_the_same_numbered_gear_without_guessing_an_ending(self):
        run(LISTS + """
        F.db.gearEndings={[20]={[14296]="sword of healing"}}
        F.Util.endingsChanged()
        q='"Sword of Healing";;;;;;;;;1.25;;#;;4'
        Auctionator.API.v1.ConvertFromSearchString=function(caller,term)
            assert(caller=="ForeverFlip" and term==q)
            return {searchString="Sword of Healing",isExact=true,maxPrice=12500,quantity=4}
        end
        local a=S.preview(nil,"My list").rows[1]
        local b=S.preview("My list^"..q).rows[1]
        assert(a.key=="g:20:#14296" and a.key==b.key and a.max==b.max and a.qty==b.qty)
        local bare=S.preview("i:20").rows[1]
        assert(bare.key and not bare.key:find("i:20",1,true) and bare.reason=="price")
        checkErrors()
        """)

    def test_browse_identifies_an_unlearned_gear_suffix_without_merging_it_into_the_base(self):
        run(BASE + """
        enableBrowse(20)
        local p=S.preview('Gear^"Sword of Healing";;;;;;;;;1.25;;#;;4')
        C_AuctionHouse.GetBrowseResults=function()
            return {{itemKey={itemID=20,itemSuffix=14296}}}
        end
        C_AuctionHouse.GetItemKeyInfo=function()
            return {itemName="Sword of Healing",isEquipment=true}
        end
        assert(S.resolveDraft(p,p.rows[1],function() end))
        run(.1);browseAnswer()
        assert(p.rows[1].key=="g:20:#14296" and p.rows[1].state=="ready")
        S.applyPreview(p)
        assert(S.saved("g:20:#14296").max==12500)
        checkErrors()
        """)

    def test_an_uncached_name_uses_the_players_browse_queue_and_choice(self):
        run(BASE + """
        enableBrowse(20)
        local p=S.preview("Shopping^Linen;;;;;;;;;1.25;;;;3")
        assert(p.rows[1].reason=="unknown")
        local resolved=false
        assert(S.resolveDraft(p,p.rows[1],function() resolved=true end))
        run(.1);browseAnswer()
        assert(resolved and p.rows[1].reason=="choose" and #p.rows[1].choices==2)
        assert(not S.saved("c:10"))
        checkErrors()
        """)


class SellerTests(unittest.TestCase):
    def test_identity_is_per_realm_and_house_and_unknown_never_counts_as_ignored(self):
        run(BASE + """
        assert(V.set("  Alice   Fox  ",true))
        assert(V.ignored("Alice Fox-Realm") and not V.ignored("Alice Fox-Other"))
        assert(V.status({owners={"Alice Fox","Bob"}})=="mixed")
        V.set("Bob-Realm",true)
        assert(V.status({owners={"Alice Fox","Bob"}})=="blocked")
        assert(V.status({owners={"Alice Fox",""}})=="unknown")
        assert(V.status({owners={}})=="unknown" and V.status({})=="unknown")
        F.Engine.house="Neutral"
        assert(not V.ignored("Bob") and #V.names()==0)
        F.Engine.house="Alliance"
        assert(#V.names()==2 and V.set("BOB",false))
        assert(not V.ignored("Bob"))
        checkErrors()
        """)

    def test_scan_and_final_check_filter_buying_only_and_never_skip_commodity_prices(self):
        run(BASE + """
        V.set("Seller",true)
        addAuction(10,80,2,"Other")
        addAuction(30,500,1,"Seller")
        addAuction(30,900,1,"Other")
        fullScan()
        assert(not D.get("c:10"))
        local group=F.Scan.last.groups["c:10"]
        assert(group.rows[1].unit==60 and group.rows[1].owner=="Seller")
        assert(history["c:10"].days[1].min==60 and D.get("i:30").cost==900)
        local rows={{unit=60,qty=2,owners={"Other"}},{unit=70,qty=2,owners={"Seller"}},
            {unit=80,qty=100,owners={"Other"}}}
        D.verifyCallback("c:10",rows,true)
        local d=D.get("c:10")
        assert(d and d.qty==2 and d.cost==120 and #d.rows==3)
        rows[1].owners={"Seller","Other"}
        D.verifyCallback("c:10",rows,true)
        local names,uncertain=V.details(D.get("c:10"))
        assert(uncertain and #names==2)
        V.set("Other",true)
        assert(not D.get("c:10") and not D.get("i:30") and not F.Trade.canBuy(d))
        V.set("Seller",false)
        D.verifyCallback("c:10",rows,true)
        assert(D.get("c:10").cost==260)
        checkErrors()
        """)

    def test_mixed_owners_beyond_the_scan_limit_still_count_at_the_same_price(self):
        run(BASE + """
        local k="c:10"
        V.set("Seller",true)
        for i=1,40 do addAuction(10,60,1,"Seller") end
        addAuction(10,60,1,"Other")
        fullScan()
        local g=F.Scan.last.groups[k]
        assert(#g.rows==40 and D.get(k),"mixed price hidden at the scan limit")
        local names,uncertain=V.details(D.get(k))
        assert(#names==2 and uncertain)
        D.remove(k)
        assert(D.addFound(k,60,now)==k)
        V.set("Other",true)
        assert(not D.evaluate(g,100,history[k],now) and not D.addFound(k,60,now))
        checkErrors()
        """)

    def test_truncated_exact_rows_retain_the_whole_boundary_price_ownership(self):
        run(BASE + """
        local k="c:10"
        V.set("Seller",true)
        fullScan()
        local rows={}
        for i=1,41 do rows[i]={unit=60,qty=1,owners={"Seller"}} end
        rows[42]={unit=60,qty=1,owners={"Other"}}
        rows[43]={unit=90,qty=1,owners={"Third"}}
        D.verifyCallback(k,rows,true)
        assert(D.get(k) and D.get(k).verified)
        D.remove(k)
        local g=F.Scan.last.checkedGroups[k]
        assert(#g.rows==41 and D.addFound(k,60,now)==k,"mixed price hidden by a shorter copy")
        local d=D.evaluate(g,100,history[k],now)
        assert(d and #V.details(d)==2)
        assert(#rows[41].owners==1 and rows[41].owners[1]=="Seller")
        V.set("Other",true)
        assert(not D.addFound(k,60,now) and not D.evaluate(g,100,history[k],now))
        checkErrors()
        """)

    def test_quick_scan_remembers_rejected_price_until_the_next_check_without_full_scan_rows(self):
        for setup in ("", "fullScan(); F.Scan.save(); F.Scan.last=nil; assert(F.Scan.restore(F.Engine.scope()))",
                      "fullScan(); now=now+301; F.Scan.step()"):
            with self.subTest(setup=setup):
                run(BASE + setup + """
                enableBrowse(2)
                assert(not (F.Scan.last and F.Scan.last.groups))
                assert(F.Sniper.startQuick())
                V.set("Seller",true)
                local k="c:10"
                local rows={{unit=60,qty=3,owners={"Seller"}}}
                D.verifyCallback(k,rows,true)
                assert(not D.get(k))
                F.Sniper.read({{id=10,minPrice=60,qty=3}})
                assert(not D.get(k),"anonymous browse revived an excluded seller")
                assert(#F.Sniper.candidates>0,"exact checks must still run")
                assert(D.addFound(k,55,now)==k,"another price could be a different owner")
                D.verifyCallback(k,rows,true)
                assert(not D.get(k))
                rows={{unit=60,qty=3,owners={"Seller","Other"}}}
                D.verifyCallback(k,rows,true)
                assert(D.get(k) and D.get(k).verified)
                D.remove(k)
                assert(D.addFound(k,60,now)==k,"mixed owners supersede an earlier exclusion")
                checkErrors()
                """)

    def test_quick_scan_rejected_low_is_local_to_this_house_and_temporary(self):
        run(BASE + """
        enableBrowse(2)
        assert(F.Sniper.startQuick())
        local k="c:10"
        D.verifyCallback(k,{{unit=60,qty=3,owners={"Seller"}}},true)
        assert(D.get(k))
        V.set("Seller",true)
        assert(not D.get(k) and not D.addFound(k,60,now))
        V.set("Seller",false)
        assert(D.addFound(k,60,now)==k)
        V.set("Seller",true)
        D.verifyCallback(k,{{unit=60,qty=3,owners={"Seller"}}},true)
        F.Engine.house="Neutral"
        D.replace({},F.Engine.scope())
        V.set("Seller",true)
        assert(D.addFound(k,60,now)==k,"other house has no owner evidence")
        F.Engine.house="Alliance"
        D.replace({},F.Engine.scope())
        now=now+301
        assert(D.addFound(k,60,now)==k,"old ownership is no longer evidence")
        checkErrors()
        """)

    def test_gear_browse_checks_all_endings_before_relisting_an_excluded_price(self):
        run(BASE + """
        enableBrowse(2)
        V.set("Seller",true)
        fullScan()
        assert(F.Sniper.startQuick())
        local a=F.Util.key("gear",20,"Northern Shortsword of Healing")
        local b=F.Util.key("gear",20,"Northern Shortsword of Nature Protection")
        assert(not D.get(a) and not D.get(b))
        F.Sniper.read({{id=20,minPrice=400,qty=1}})
        assert(not D.get(a) and not D.get(b),"the only known 400c seller is ignored")
        assert(#F.Sniper.candidates>=2,"verify each ending")
        F.Sniper.judged[b]=nil
        F.Sniper.read({{id=20,minPrice=400,qty=1}})
        assert(not D.get(b),"the ignored ending can be on a recheck cooldown")
        D.verifyCallback(b,{{unit=400,qty=1,owner="Other"}},true)
        assert(D.get(b) and D.get(b).verified)
        D.remove(b)
        assert(D.addFound({a,b},400,now,true)==b,"another ending at the same price is allowed")
        checkErrors()
        """)

    def test_ignoring_the_known_owner_removes_an_existing_anonymous_browse_result(self):
        run(BASE + """
        fullScan()
        local k="c:10"
        D.remove(k)
        assert(D.addFound(k,60,now)==k)
        local a=F.Util.key("gear",20,"Northern Shortsword of Healing")
        local b=F.Util.key("gear",20,"Northern Shortsword of Nature Protection")
        assert(D.addFound(b,400,now,true)==b)
        V.set("Seller",true)
        assert(not D.get(k),"anonymous result left in the list")
        assert(not D.get(a) and not D.get(b),"wrong ending left in the list")
        checkErrors()
        """)

    def test_bid_search_and_offer_revalidate_all_known_owners(self):
        run(BASE + """
        enableTimeLeft()
        local a=addAuction(30,0,1,"Good")
        a.minBid=500;a.timeLeft=1
        local b=addAuction(30,0,1,"Ignored")
        b.minBid=300;b.timeLeft=1
        V.set("Ignored",true)
        fullScan()
        local B=F.Bids
        assert(#B.current()==1 and B.get("i:30").owner=="Good")
        local old=C_AuctionHouse.GetItemSearchResultInfo
        C_AuctionHouse.GetItemSearchResultInfo=function(key,i)
            local r=old(key,i)
            if r then r.owners={r.auctionID==a.id and "Good" or "Ignored"} end
            return r
        end
        B.check("i:30");run(.1);answer()
        assert(B.offer("i:30").auctionID==a.id)
        V.set("Good",true)
        assert(not B.offer("i:30") and not B.place("i:30") and #B.current()==0)
        checkErrors()
        """)

    def test_commodity_quote_cancels_and_sniper_checks_reuse_every_live_owner(self):
        run(BASE + """
        fullScan()
        local item=F.Util.parseKey("c:10")
        local get=C_AuctionHouse.GetCommoditySearchResultInfo
        C_AuctionHouse.GetCommoditySearchResultInfo=function(id,i)
            local r=get(id,i)
            if r then r.owners={"A","B"} end
            return r
        end
        V.set("A",true)
        local rows,complete=F.AH.rows(item)
        D.verifyCallback("c:10",rows,complete)
        local d=D.get("c:10")
        assert(d and d.cost==900 and d.sellerLots[1].owners[2]=="B")
        assert(F.Trade.buy("c:10"))
        F.Trade.onQuote(60,900)
        assert(F.Trade.op.state=="quoted")
        V.set("Other",true)
        assert(F.Trade.op.state=="quoted" and not lastCall("CancelCommoditiesPurchase"))
        V.set("B",true)
        assert(not F.Trade.op and not F.Trade.confirm() and lastCall("CancelCommoditiesPurchase"))
        assert(not D.get("c:10"))
        assert(not D.addFound("c:10",60,now) and not D.get("c:10"))
        D.addFound("c:10",55,now)
        assert(D.get("c:10").quick and not F.Trade.canBuy(D.get("c:10")))
        D.verifyCallback("c:10",rows,complete)
        assert(not D.get("c:10"))
        checkErrors()
        """)

    def test_neutral_house_cannot_reuse_faction_deals_bids_or_pending_imports(self):
        run(BASE + """
        fullScan()
        local rows={{unit=60,qty=3,owners={"Seller"}}}
        D.verifyCallback("c:10",rows,true)
        local d=D.get("c:10")
        assert(F.Trade.canBuy(d))
        assert(F.Trade.buy("c:10"))
        F.Trade.onQuote(60,180)
        assert(F.Trade.op.state=="quoted")
        local p=S.preview("List^Bag;id=30;max=2200")
        myBids={{auctionID=11,itemKey={itemID=30},bidAmount=200,minBid=220,buyoutAmount=300,owners={"Seller"}}}
        F.Bids.onLive()
        local c=F.Engine.char()
        c.bids[11].outbid=now
        F.Engine.house="Neutral"
        assert(not F.Trade.confirm() and not F.Trade.op and lastCall("CancelCommoditiesPurchase"))
        assert(V.set("Seller",true))
        assert(not F.Trade.canBuy(d))
        assert(not F.Bids.answer(11,"buyout") and not lastCall("PlaceBid"))
        assert(#F.Bids.mine()==0)
        now=now+20;myBids={};F.Bids.onLive()
        assert(c.bids[11] and S.applyPreview(p).draft==1 and not S.saved("i:30"))
        F.Engine.house="Alliance"
        assert(D.get("c:10")==d and not V.ignored("Seller"))
        assert(F.Bids.mine()[1].status=="outbid")
        assert(S.applyPreview(p).imported==1)
        checkErrors()
        """)

    def test_ignored_competitor_caps_resale_and_cannot_be_outbid(self):
        run(BASE + """
        V.set("Seller",true)
        local original={{unit=900,qty=1,owner="Other"},{unit=4900,qty=1,owner="Seller"},
                        {unit=7800,qty=16,owner="Third"}}
        local rows,excluded=V.buyRows(original,"item")
        assert(#rows==2 and #original==3 and excluded==4900)
        local h={};F.Market.recordSales(h,{[7800]=30},24*3600,now);h.sales.pairs=4
        local ctx={kind="item",budget=1000000,history=h,market=7800,now=now,excludedUnit=excluded,
                   settings={minProfit=100,minROI=0.2}}
        local d=F.Market.evaluate(rows,ctx)
        assert(d and d.mode=="flip" and d.exit==4899)
        myBids={{auctionID=11,itemKey={itemID=30},bidAmount=200,minBid=220,buyoutAmount=300,owners={"Seller"}}}
        F.Bids.onLive()
        local current=F.Bids.mine()[1]
        assert(current.seller=="blocked" and current.advice=="ignored")
        assert(not F.Bids.answer(11,"buyout") and not lastCall("PlaceBid"))
        checkErrors()
        """)

    def test_deals_rivals_and_settings_share_one_reversible_local_list(self):
        run(BASE + """
        fullScan()
        UI.show("deals:vendor")
        UI.selected="c:10";UI.refresh()
        assert(UI.ignoreSeller:IsEnabled())
        UI.ignoreSeller:Click()
        local w=UI.shoppingDialog
        w.rows[1].button:Click()
        assert(V.ignored("Seller") and not D.get("c:10"))
        UI.show("settings")
        UI.ignoredSellers:Click()
        w.rows[1].button:Click()
        assert(not V.ignored("Seller"))
        F.Advisor.rivals=function() return {{name="Seller",keys={"c:10"},items=1,under=1,cheapest=3,at=now}} end
        UI.show("advisor:rivals")
        UI.advisorButtons.sellers:Click()
        w.rows[1].button:Click()
        assert(V.ignored("Seller"))
        checkErrors()
        """)
