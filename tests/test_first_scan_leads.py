"""First-scan opportunities stay out of automatic checks, quotes and spending."""

import unittest
from test_addon import run, runtime


COLD = """
local F=ForeverFlip
local D,UI,S,T=F.Deals,F.UI,F.Scan,F.Trade
local s=F.db.settings
s.sniper=false
s.vendorMinProfit,s.vendorMinDeal,s.vendorMinROI=5,1000,0.05
s.minProfit,s.minROI=50,0.1
addItem(500,'Wool',1050,'commodity')
addAuction(500,1000,1,'A')
addAuction(500,1500,6,'B')
addAuction(500,1550,3,'C')
addAuction(500,1600,12,'D')
fullScan()
local k='c:500'
"""


class FirstScanLeadTests(unittest.TestCase):
    def test_clicking_a_review_row_updates_queued_check_and_result_without_a_timer(self):
        for route in ("vendor", "flip"):
            with self.subTest(route=route):
                runtime().execute(COLD + """
                local mode = ...
                UI.show('deals:' .. mode)
                local row = UI.dealView().rows[1]
                throttleReady = false
                row:Click()
                assert(UI.selected == k and row.selected:IsVisible() and UI.status:GetText() == 'queued')
                throttleReady = true
                F.Engine.update(.01)
                F.Engine.update(.01)
                assert(UI.status:GetText() == 'checking...' and D.pending(k))
                answer()
                F.Engine.update(.01)
                assert(not D.pending(k) and D.review(k, mode).checkedAt)
                assert(UI.status:GetText() ~= 'checking...' and UI.buyButton:GetText() == 'Review only')
                assert(not T.op and not UI.buyButton:IsEnabled() and not lastCall('StartCommoditiesPurchase'))
                """, route)

    def test_explicit_vendor_approval_requires_a_second_exact_check_and_a_separate_buy_click(self):
        run(COLD + """
        UI.show('deals:vendor')
        UI.selectDeal(k,true)
        assert(D.pending(k) and not UI.approveVendor:IsEnabled())
        answer(); UI.refresh()
        assert(UI.approveVendor:IsShown() and UI.approveVendor:IsEnabled() and not UI.buyButton:IsShown())
        assert(not UI.buyButton:IsEnabled() and not D.forPurchase(k,'vendor'))
        UI.approveVendor:Click()
        assert(D.pending(k) and not T.op and not UI.buyButton:IsEnabled())
        now=now+1; D.step(); answer(); UI.refresh()
        local approved=assert(D.forPurchase(k,'vendor'))
        assert(approved.verified and approved.profit==50 and not D.review(k,'vendor'))
        assert(UI.dealStateText(approved):find('ready') and UI.buyButton:IsEnabled())
        assert(UI.dealSorted[1]==approved and not UI.approveVendor:IsShown() and UI.buyButton:IsShown())
        assert(s.vendorMinDeal==1000 and not T.op and not lastCall('StartCommoditiesPurchase'))
        assert(not D.best('vendor') and #T.runTargets()==0)
        UI.buyButton:Click()
        assert(T.op and T.op.state=='quote' and T.op.key==k and T.op.route=='vendor')
        fire('COMMODITY_PRICE_UPDATED',1000,1000)
        assert(T.matchesQuote(k,'vendor'))
        UI.selectDeal(nil)
        assert(not T.op and not T.canBuy(approved) and D.review(k,'vendor'))
        """)

    def test_unit_limit_shows_a_profitable_review_without_changing_vendor_scan_counts(self):
        run(COLD.replace("1050,'commodity'", "1002,'commodity'") + """
        assert(S.last.stats.belowVendor==1 and S.last.stats.vendorDeals==0)
        assert(S.last.stats.vendorReasons.unit==1 and D.review(k,'vendor').review=='unit')
        UI.show('deals:vendor'); UI.selectDeal(k,true); answer(); UI.refresh()
        assert(UI.dealBox.rowTexts[1]:GetText():find('Minimum profit per unit'))
        UI.approveVendor:Click(); now=now+1; D.step(); answer(); UI.refresh()
        local approved=assert(D.forPurchase(k,'vendor'))
        assert(approved.profit==2 and T.canBuy(approved) and s.vendorMinProfit==5)
        now=now+D.FRESH+1
        assert(not D.forPurchase(k,'vendor') and not T.buy(k,'vendor') and D.review(k,'vendor'))
        """)

    def test_approval_rejects_price_increases_stock_changes_and_merchant_refusals(self):
        for change in ('auctions[1].buyout=1001', 'auctions[1].count=2; auctions[1].buyout=2000', 'F.AH.noteRefused(500)',
                       'money=0', 'UI.selectDeal(nil)', 's.reviewLeads=false'):
            with self.subTest(change=change):
                run(COLD + """
                UI.show('deals:vendor'); UI.selectDeal(k,true); answer(); UI.refresh()
                UI.approveVendor:Click()
                """ + change + """
                now=now+1; D.step(); answer(); UI.refresh()
                assert(not D.forPurchase(k,'vendor') and not T.buy(k,'vendor') and not T.op)
                """)

    def test_review_summary_follows_the_strategy_and_refreshes_the_open_tooltip(self):
        run(COLD + """
        S.last.stats={belowVendor=1134,vendorReasons={unit=1130,total=4},vendorDeals=0,
            salesReady=27515,resaleReasons={not_selling=13553,budget=7544,no_gap=6524},resaleDeals=0}
        function GameTooltip:SetOwner(owner) self.owner=owner end
        function GameTooltip:IsOwned(owner) return self.owner==owner end
        UI.show('deals:vendor')
        local hint,box=UI.dealHint,UI.dealBox
        local first=box.rowTexts[1]:GetText()
        assert(first:find('Select an item') and first:find('Last full scan'),first)
        assert(first:find('1130 below minimum profit per unit') and first:find('4 below minimum total profit'),first)
        assert(box.full():find('1134 below vendor price') and box.full():find('Current minimums'))
        -- Only reviews: the button opens the first one, it buys nothing.
        assert(not UI.selected and UI.buyButton:GetText()=='Review the first deal' and not T.op)
        hint:GetScript('OnEnter')(hint)
        assert(GameTooltip:GetText()==box.full())
        S.last.stats.vendorReasons={total=7,unit=2}
        UI.refresh()
        assert(GameTooltip:GetText()==box.full() and not box.full():find('1130'))
        local text=box.text:GetText()
        assert(text:find('7 below minimum total profit')<text:find('2 below minimum profit per unit'))
        hint:GetScript('OnLeave')(hint)
        assert(not GameTooltip:IsShown())
        UI.show('deals:flip')
        assert(box.text:GetText():find('Select an item') and box.text:GetText():find('13553'))
        assert(box.full():find('7544 over budget') and box.full():find('6524 without a price gap'))
        assert(not box.full():find('vendor price') and not UI.selected)
        UI.selectDeal(k)
        assert(not box.full():find('13553') and not UI.buyButton:IsEnabled() and not T.op)
        UI.show('deals:all')
        assert(box.full():find('Select an item') and box.full():find('each item once'))
        assert(not box.full():find('Last full scan'))
        """)

    def test_review_hint_does_not_attribute_old_or_foreign_stats_to_this_scan(self):
        run(COLD + """
        S.last.stats={reasons={budget=99},vendorReasons={total=0,unknown=12}}
        assert(not UI.reviewLines(true) and not UI.reviewLines(false))
        S.last.stats.vendorReasons={unit=42}
        S.last.scope='other'
        assert(not UI.reviewLines(true))
        """)

    def test_one_reset_has_two_distinct_review_prices_and_no_automatic_buy(self):
        run(COLD+"""
        assert(D.route(D.get(k,'all'),'median'))
        assert(D.review(k,'vendor').profit==50)
        local resale=assert(D.review(k,'flip'))
        assert(resale.exit<1500 and resale.profit>0 and not resale.sure and not resale.perDay)
        for _,mode in ipairs({'flip','vendor'}) do
            UI.show('deals:'..mode)
            assert(UI.dealCount(mode)==1 and #UI.dealSorted==1)
            assert(UI.dealSorted[1].review and not UI.dealExpected(UI.dealSorted[1],now))
            local tiles=UI.kpis.tiles
            assert(tiles[1].value:GetText()=="1" and tiles[1].sub:GetText()=="No qualifying deals")
            assert(tiles[2].value:GetText()==F.Util.tileMoney(0) and tiles[3].value:GetText()==F.Util.tileMoney(0))
            assert(#select(2,UI.statusTargets())==1 and UI.dealCount(mode,nil,true)==0)
            UI.selectDeal(k)
            assert(not UI.buyButton:IsEnabled())
            if mode=='flip' then
                assert(D.pending(k))
                answer()
            end
            assert(not D.pending(k) and D.review(k,mode).checkedAt)
            assert(not D.forPurchase(k,mode) and not D.best(mode) and not T.buy(k,mode))
            assert(not T.op and #T.runTargets()==0)
            assert(UI.dealBox.full():find('only'))
            if mode=='vendor' then
                assert(UI.approveVendor:IsShown() and UI.approveVendor:IsEnabled() and not UI.buyButton:IsShown())
            else
                assert(UI.buyButton:IsShown() and UI.buyButton:GetText()=='Review only')
            end
            assert(not UI.dealBox.full():find('Adjust Vendor limits'))
        end
        assert(#D.list==1 and UI.dealCount('all')==1)
        UI.show('deals:all')
        assert(UI.kpis.tiles[1].label:GetText()==UI.theme.caps("Deals"))
        assert(not UI.selected and not UI.buyButton:IsEnabled() and not T.op)
        assert(UI.dealBox.full():find('each item once'))
        """)

    def test_bulk_vendor_review_stays_read_only_until_an_exact_price_qualifies(self):
        run(COLD + """
        enableBrowse()
        D.BULK_MIN=2
        addItem(501,'Linen',1050,'commodity')
        addAuction(501,1000,1)
        D.verifyCallback('c:501',{{unit=1000,qty=1}},true)
        auctions={auctions[1],auctions[5]}
        D.review(k,'vendor').limitsChanged=true
        UI.show('deals:vendor')
        assert(UI.dealStateText(D.review(k,'vendor')):find('check again'))
        assert(UI.dealBox.full():find('Select an item') and not UI.dealBox.full():find('vendor limits'))
        UI.checkStatuses()
        assert(D.batch.bulk and D.batch.total==2)
        browseAnswer()
        D.step()
        local r=assert(D.review(k,'vendor'))
        assert(D.batch.done==2 and D.batch.provisional==2 and not D.batch.active)
        assert(r.provisional and r.browseUnit==1000 and not r.verified and not r.checkedAt)
        assert(not D.forPurchase(k,'vendor') and not T.buy(k,'vendor'))
        now=now+1
        UI.selectDeal(k)
        assert(D.search and D.search.key==k)
        answer()
        r=assert(D.review(k,'vendor'))
        assert(r.checkedAt and not r.provisional and not r.limitsChanged)
        assert(not T.buy(k,'vendor') and not T.op)
        auctions[1].buyout=50
        now=now+1
        UI.checkStatuses()
        browseAnswer()
        D.step()
        assert(D.search and D.search.key==k)
        answer()
        assert(D.batch.done==2 and not D.batch.active and not D.review(k,'vendor'))
        local d=assert(D.forPurchase(k,'vendor'))
        assert(d.profit==1000 and T.canBuy(d) and not T.op)
        """)

    def test_large_available_quantity_requires_exact_lots_even_with_small_previous_profit(self):
        run(COLD + """
        enableBrowse()
        D.BULK_MIN=2
        addItem(501,'Linen',1050,'commodity')
        addAuction(501,1000,1)
        D.verifyCallback('c:501',{{unit=1000,qty=1}},true)
        UI.show('deals:vendor')
        UI.checkStatuses()
        browseAnswer()
        D.step()
        assert(D.search and D.search.key==k)
        answer()
        assert(D.batch.exact==1 and D.batch.provisional==1)
        assert(D.review(k,'vendor').checkedAt and not D.forPurchase(k,'vendor'))
        assert(T.canBuy(D.forPurchase(k,'median')))
        """)

    def test_failed_check_cannot_leave_other_routes_buyable(self):
        run(COLD + """
        D.verifyCallback(k,{{unit=1000,qty=1},{unit=1500,qty=6},{unit=1550,qty=3}},true)
        assert(T.canBuy(D.forPurchase(k,'median')) and D.review(k,'vendor').checkedAt)
        assert(D.verify(k))
        local read=F.AH.rows
        F.AH.rows=function() error('price unavailable') end
        answer()
        F.AH.rows=read
        local r=assert(D.review(k,'vendor'))
        local d=assert(D.forPurchase(k,'median'))
        assert(not T.canBuy(d) and d.checkFailed and not d.verified)
        assert(not r.checkedAt and r.checkFailed and UI.dealStateText(r):find('retry'))
        """)

    def test_duration_change_keeps_vendor_verification_and_open_vendor_quote(self):
        run(COLD + """
        s.vendorMinDeal=0
        D.verifyCallback(k,{{unit=1000,qty=1},{unit=1500,qty=6},{unit=1550,qty=3}},true)
        local d=assert(D.forPurchase(k,'vendor'))
        local alt=assert(D.forPurchase(k,'median'))
        assert(T.canBuy(d) and T.canBuy(alt))
        assert(T.buy(k,'vendor'))
        fire('COMMODITY_PRICE_UPDATED',1000,1000)
        local original=T.op
        assert(original and original.state=='quoted')
        UI.setDuration(s.duration==1 and 2 or 1)
        assert(S.repricing and not alt.verified)
        while S.repricing do S.step() end
        local live=assert(D.forPurchase(k,'vendor'))
        assert(live.verified==d.verified and live.verified and not live.limitsChanged)
        assert(T.op==original and T.matchesQuote(k,'vendor'))
        T.cancel()
        """)

    def test_review_rows_reprice_only_after_explicit_limits_and_require_fresh_checks(self):
        run(COLD+"""
        s.reviewLeads=false
        assert(UI.dealCount('vendor')==0 and not D.review(k,'flip'))
        s.reviewLeads=true
        assert(UI.dealCount('vendor')==1)
        assert(s.vendorMinDeal==1000 and s.vendorMinROI==0.05)
        UI.applyPreset('aggressive')
        run(1)
        local d=assert(D.forPurchase(k,'vendor'))
        assert(d.profit==50 and not d.verified and not T.canBuy(d))
        assert(not D.review(k,'vendor') and UI.dealCount('vendor')==1)
        """)

    def test_negative_checks_seller_exclusions_and_reload(self):
        run(COLD+"""
        S.save()
        S.last,D.list=nil,{}
        assert(S.restore(F.Engine.scope()))
        assert(D.review(k,'vendor') and D.review(k,'flip'))
        assert(F.Sellers.set('A',true))
        assert(not D.review(k,'vendor') and not D.review(k,'flip'))
        assert(F.Sellers.set('A',false))
        D.verifyCallback(k,{},true)
        assert(not D.review(k,'vendor') and not D.review(k,'flip'))
        """)

    def test_duration_changes_recalculate_deposits_from_each_control(self):
        for page, action in (
            ("settings:safety", "UI.settingDurations[3]:Click()"),
            ("sell", "UI.durations[3]:Click()"),
            ("simple", "UI.setMode('simple'); UI.simple.tabs.sell:Click(); UI.simple.post.durations[3]:Click()"),
        ):
            with self.subTest(page=page):
                run(COLD.replace("fullScan()", "C_AuctionHouse.CalculateCommodityDeposit=nil\ns.duration=1\nfullScan()") + """
                D.verifyCallback(k,{{unit=1000,qty=1},{unit=1500,qty=6},{unit=1550,qty=3}},true)
                local d=assert(D.forPurchase(k,'median'))
                assert(T.canBuy(d) and D.review(k,'flip'))
                UI.show('""" + page + """')
                """ + action + """
                assert(s.duration==3 and S.repricing and not T.canBuy(d))
                while S.repricing do S.step() end
                assert(not D.forPurchase(k,'median') and not D.review(k,'flip') and D.review(k,'vendor'))
                UI.setDuration(3)
                assert(not S.repricing)
                """)

    def test_selected_reviews_never_trigger_buy_keys_or_delay_unrelated_checks(self):
        run(COLD + """
        addItem(501,'Cloth',2500,'commodity')
        D.verifyCallback('c:501',{{unit=1000,qty=5}},true)
        D.verifyCallback(k,{{unit=1000,qty=1},{unit=1500,qty=6},{unit=1550,qty=3}},true)
        assert(T.canBuy(D.forPurchase(k,'median')) and T.canBuy(D.forPurchase('c:501','vendor')))
        UI.frame:Show()
        UI.show('deals:vendor')
        UI.selectDeal(k)
        assert(D.review(k,'vendor') and #T.runTargets()==1)
        assert(not D.buyHolding('c:501'))
        F.Engine.keyBuy()
        F.Engine.keyBuyNext()
        assert(not T.op and not T.run and not D.pending(k) and UI.selected==k)
        assert(F.Engine.message=='review_only' and not lastCall('StartCommoditiesPurchase'))
        assert(not UI.buyButton:IsShown() and UI.approveVendor:IsShown() and UI.approveVendor:IsEnabled()
            and UI.vendorLimitsButton==nil)
        UI.show('settings:safety')
        assert(UI.section=='settings' and not UI.selected)
        F.Engine.keyBuy()
        assert(not T.op and not lastCall('StartCommoditiesPurchase'))
        """)

    def test_review_and_outdated_rows_do_not_emit_alerts(self):
        run(COLD + """
        s.alerts,s.alertMinProfit=true,0
        local d=assert(D.forPurchase(k,'median'))
        D.alerted={}
        assert(not D.alert(D.review(k,'vendor')))
        S.onSettings()
        assert(d.limitsChanged and not D.alert(d) and not next(D.alerted))
        """)

    def test_stricter_settings_invalidate_a_verified_purchase_and_an_open_quote(self):
        run(COLD+"""
        UI.applyPreset('aggressive')
        run(1)
        D.verifyCallback(k,{{unit=1000,qty=1},{unit=1500,qty=6},{unit=1550,qty=3}},true)
        local d=assert(D.forPurchase(k,'vendor'))
        assert(d.verified and T.canBuy(d))
        assert(T.buy(k,'vendor'))
        fire('COMMODITY_PRICE_UPDATED',1000,1000)
        assert(T.op.state=='quoted')
        UI.applyPreset('careful')
        assert(not T.op and not T.confirm() and not T.canBuy(d))
        assert(not lastCall('ConfirmCommoditiesPurchase'))
        while S.repricing do S.step() end
        assert(not D.forPurchase(k,'vendor') and D.review(k,'vendor'))
        """)

    def test_changed_leave_quantity_reprices_but_display_filters_do_not(self):
        run(COLD+"""
        UI.applyPreset('aggressive')
        run(1)
        assert(D.forPurchase(k,'vendor'))
        UI.show('settings:safety')
        for _,e in ipairs(UI.safetyBoxes) do
            if e.field[1]=='leaveLots' then e:SetText('1') end
        end
        UI.saveButton:Click()
        assert(S.repricing)
        while S.repricing do S.step() end
        assert(not D.forPurchase(k,'vendor') and not D.review(k,'vendor'))
        UI.show('settings')
        for _,e in ipairs(UI.settingBoxes) do
            if e.field[1]=='allMaxGold' then e:SetText('5') end
        end
        UI.saveButton:Click()
        assert(not S.repricing)
        """)

    def test_expired_scan_requires_fresh_live_check_after_limits_change(self):
        run(COLD+"""
        now=now+301
        local rows={{unit=1000,qty=1},{unit=1500,qty=6},{unit=1550,qty=3}}
        D.verifyCallback(k,rows,true)
        local d=assert(D.forPurchase(k,'median'))
        assert(T.canBuy(d))
        S.onSettings()
        assert(not S.repricing and d.limitsChanged and not T.canBuy(d))
        assert(UI.dealDetail(d)[1]:find('current listings'))
        assert(D.review(k,'vendor').limitsChanged)
        assert(not T.buy(k,'median') and not T.op)
        D.verifyCallback(k,rows,true)
        d=assert(D.forPurchase(k,'median'))
        assert(not d.limitsChanged and T.canBuy(d) and not D.review(k,'vendor').limitsChanged)
        """)

    def test_recovered_review_has_no_identifiable_owner_after_new_seller_exclusion(self):
        run("enableTimeLeft()\n"+COLD+"""
        S.save()
        local scope=F.Engine.scope()
        F.Data.market(F.db,scope).last.reviews=nil
        S.last,D.list=nil,{}
        assert(S.restore(scope))
        while S.last.restoreReviews do S.step() end
        assert(D.review(k,'vendor').recovered and D.review(k,'flip').recovered)
        assert(F.Sellers.set('A',true))
        assert(not D.review(k,'vendor') and not D.review(k,'flip'))
        UI.show('deals:all')
        assert(not UI.dealBox.full():find('additional offers'))
        assert(UI.dealCount("vendor")==0 and UI.dealCount("flip")==0)
        """)

    def test_late_deposit_regroups_a_multi_route_deal_without_losing_other_routes(self):
        run(COLD+"""
        local d=D.forPurchase(k,'median')
        local function row(mode,profit)
            return {key=k,kind="commodity",id=500,mode=mode,profit=profit,cost=1000,qty=1,
                found=now,risk=100,exit=1000+profit}
        end
        C_AuctionHouse.CalculateCommodityDeposit=nil
        d.risk,d.profit,d.vendor,d.ev=100,300,nil,250
        local flip,vendor,shop,de=row('flip',900),row('vendor',450),row('shop',25),row('disenchant',100)
        flip.alt,flip.median,flip.others=vendor,d,{shop,de}
        D.add(flip,F.Engine.scope())
        D.priceDeposits(k,1050,1050,S.last,{})
        local lead=D.get(k,'all')
        assert(lead==vendor and not D.route(lead,'median') and D.route(lead,'flip')==flip)
        local seen,count={},0
        for route in D.eachRoute(lead) do
            assert(not seen[route])
            seen[route],count=true,count+1
        end
        assert(count==4 and seen[shop] and seen[de] and seen[vendor] and seen[flip])
        S.save()
        """)

    def test_removed_review_clears_selection_and_does_not_return_on_repricing(self):
        run(COLD+"""
        UI.show('deals:vendor')
        UI.selectDeal(k)
        local before=F.Engine.version
        D.verifyCallback(k,{},true)
        assert(F.Engine.version>before and not D.review(k,'vendor'))
        UI.refresh()
        assert(not UI.selected and not UI.checkButton:IsEnabled() and not UI.buyButton:IsEnabled())
        UI.applyPreset('aggressive')
        while S.repricing do S.step() end
        assert(not D.get(k) and not D.review(k,'flip') and not D.review(k,'vendor'))
        """)

    def test_late_deposit_and_legacy_reload_reject_only_unprofitable_resales(self):
        for restore in (False, True):
            with self.subTest(restore=restore):
                run(COLD.replace("fullScan()", """
                C_AuctionHouse.CalculateCommodityDeposit=nil
                F.db.vendor[500]=nil
                local info=F.AH.clientVendorPrice
                local known=F.AH.vendorKnown
                F.AH.clientVendorPrice=function() return nil end
                F.AH.vendorKnown=function() return false end
                fullScan()
                F.AH.clientVendorPrice=info
                F.AH.vendorKnown=known
                """)+"""
                assert(D.forPurchase(k,'median').risk==100 and D.review(k,'flip'))
                """+("""
                S.save()
                S.last,D.list=nil,{}
                assert(S.restore(F.Engine.scope()))
                while S.last.checkDeposits do S.step() end
                """ if restore else """
                fire('ITEM_DATA_LOAD_RESULT',500,true)
                """)+"""
                assert(not D.forPurchase(k,'median') and not D.review(k,'flip'))
                assert(D.review(k,'vendor').profit==50 and not T.buy(k,'vendor'))
                local stats=S.last.stats
                assert(stats.resetDeals==0 and stats.resetNoSales==0 and stats.resetNoSure==0 and stats.resetWeak==0)
                assert(stats.medianReasons.deposit==1 and stats.depositDrops==1)
                assert(stats.resaleReasons.collecting==1 and not stats.resaleReasons.deposit)
                fire('ITEM_DATA_LOAD_RESULT',500,true)
                assert(stats.depositDrops==1)
                UI.show('settings:developer')
                assert(UI.scanMetrics.resetDeals:GetText()=='0' and UI.scanMetrics.depositDrops:GetText()=='1')
                """)

    def test_live_check_at_scan_time_cannot_change_full_scan_totals(self):
        run(COLD + """
        now=S.last.at
        local stats=S.last.stats
        local old=stats.resetDeals
        assert(old==1)
        C_AuctionHouse.CalculateCommodityDeposit=nil
        items[500].cached=false
        F.db.vendor[500]=nil
        local rows={{unit=1000,qty=1},{unit=1500,qty=6},{unit=1550,qty=3}}
        D.verifyCallback(k,rows,true)
        local d=assert(D.forPurchase(k,'median'))
        assert(d.found==S.last.at and d.pendingDeposit and not T.canBuy(d))
        items[500].cached=true
        fire('ITEM_DATA_LOAD_RESULT',500,true)
        assert(not D.forPurchase(k,'median') and not T.op)
        assert(stats.resetDeals==old and stats.depositDrops==0)
        """)

    def test_exact_check_waits_for_missing_deposit_even_without_a_previous_full_scan(self):
        for state in ("S.last=nil", "S.last.pendingDeposits=nil"):
            with self.subTest(state=state):
                run(COLD + """
                C_AuctionHouse.CalculateCommodityDeposit=nil
                items[500].cached=false
                F.db.vendor[500]=nil
                """ + state + """
                local rows={{unit=1000,qty=1},{unit=1500,qty=6},{unit=1550,qty=3}}
                D.verifyCallback(k,rows,true)
                local d=assert(D.forPurchase(k,'median'))
                assert(d.pendingDeposit and not d.verified and not T.canBuy(d))
                assert(not T.buy(k,'median') and not T.op)
                assert(not select(2,UI.buyState(d)))
                assert(UI.dealDetail(d)[1]:find('deposit'))
                items[500].cached=true
                fire('ITEM_DATA_LOAD_RESULT',500,true)
                assert(not D.forPurchase(k,'median') and not T.op)
                assert(not lastCall('StartCommoditiesPurchase'))
                """)

    def test_zero_vendor_value_unlocks_fresh_verification_and_known_deposits_skip_wait(self):
        run(COLD + """
        items[500].cached=false
        F.db.vendor[500]=nil
        local rows={{unit=1000,qty=1},{unit=1500,qty=6},{unit=1550,qty=3}}
        D.verifyCallback(k,rows,true)
        local d=assert(D.forPurchase(k,'median'))
        assert(d.verified and not d.pendingDeposit and T.canBuy(d))
        C_AuctionHouse.CalculateCommodityDeposit=nil
        D.verifyCallback(k,rows,true)
        d=assert(D.forPurchase(k,'median'))
        assert(d.pendingDeposit and not T.canBuy(d))
        items[500].vendor=0
        items[500].cached=true
        fire('ITEM_DATA_LOAD_RESULT',500,true)
        assert(not d.pendingDeposit and not T.canBuy(d))
        D.verifyCallback(k,rows,true)
        assert(T.canBuy(D.forPurchase(k,'median')))
        """)

    def test_late_price_retains_valid_routes_with_correct_net_and_no_duplicate_adjustment(self):
        run(COLD+"""
        C_AuctionHouse.CalculateCommodityDeposit=nil
        local d=D.forPurchase(k,'median')
        d.risk,d.profit,d.vendor,d.ev,d.verified=100,2000,nil,900,now
        D.priceDeposits(k,1050,1050,S.last,{})
        assert(d.risk==628 and d.profit==1472 and d.ev==372 and not d.verified)
        assert(d.roi==d.profit/d.cost and D.forPurchase(k,'median')==d and D.review(k,'vendor'))
        D.priceDeposits(k,1050,1050,S.last,{})
        assert(d.profit==1472)
        """)

    def test_watched_unsold_and_zero_prices_do_not_create_review_leads(self):
        run(COLD+"""
        local m=F.Market
        local ctx={kind='commodity',usual=1550,history={flow={hours=2}},budget=10000,itemBudget=10000,
            settings=s,now=now}
        local rows={{unit=1000,qty=1},{unit=1500,qty=5},{unit=1550,qty=10}}
        assert(not m.listingLead(rows,ctx))
        ctx.history={}
        assert(m.listingLead(rows,ctx))
        rows[1].unit=0
        assert(not m.listingLead(rows,ctx))
        """)

    def test_legacy_recovery_is_local_and_never_treats_saved_lots_as_checked(self):
        run("enableTimeLeft()\n"+COLD+"""
        S.save()
        local scope=F.Engine.scope()
        local m=F.Data.market(F.db,scope)
        m.last.reviews=nil
        S.last,D.list=nil,{}
        assert(S.restore(scope) and S.last.restoreReviews)
        local before=#calls
        while S.last.restoreReviews do S.step() end
        assert(D.review(k,'vendor') and D.review(k,'flip') and #D.list==1)
        assert(not D.forPurchase(k,'flip') and not T.buy(k,'vendor'))
        assert(not S.last.groups and not D.pending(k) and not T.op and #calls==before)
        D.verifyCallback(k,{},true)
        S.save()
        S.last=nil
        assert(S.restore(scope) and not S.last.restoreReviews)
        assert(not D.review(k,'vendor') and not D.review(k,'flip'))
        """)

    def test_exclude_incomplete_old_owned_bought_or_rechecked_saved_rows(self):
        for reason in ("h.units=h.units+1","h.scan.low=1001","m.last.partial=true",
                       "now=now+S.LOOK_MAX+1","m.last.ownUnits[k]=1",
                       "F.Engine.char().journal={{kind='buy',key=k,scope=scope,at=F.Engine.clock(),qty=1}}",
                       "F.Sellers.set('A',true)","m.last.unread={[500]=true}","recheck=true"):
            with self.subTest(reason=reason):
                run("enableTimeLeft()\n"+COLD+"""
                S.save()
                local scope=F.Engine.scope()
                local m=F.Data.market(F.db,scope)
                local h=m.history[k]
                now=now+60
                m.last.reviews=nil
                S.last,D.list=nil,{}
                local recheck=false
                """+reason+"""
                assert(S.restore(scope))
                if recheck then D.verifyCallback(k,{},true) end
                while S.last.restoreReviews do S.step() end
                assert(not D.review(k,'vendor') and not D.review(k,'flip'))
                """)

    def test_one_high_ask_or_a_single_seller_is_not_support(self):
        run(COLD+"""
        local function check(p,q,a,b)
            local rows={{unit=1000,qty=1},{unit=p,qty=5,owner=a},{unit=q,qty=4,owner=b}}
            local why={}
            local reviews=D.reviewIndex()
            D.evaluate({key=k,id=500,kind='commodity',market=1600,rows=rows},1050,{},now,{why=why,reviews=reviews})
            return reviews.flip[k]
        end
        assert(not check(1500,2400,'A','B'))
        assert(not check(1500,1550,'A','A'))
        assert(not check(2800,3000,'A','B'))
        assert(check(1500,1550,'A','B'))
        """)

    def test_sales_upgrade_the_resale_without_removing_a_vendor_review(self):
        run(COLD+"""
        local h=F.Data.market(F.db,F.Engine.scope()).history[k]
        F.Market.recordSales(h,{[1500]=10},1800,now)
        D.verifyCallback(k,{{unit=1000,qty=1},{unit=1500,qty=5},{unit=1600,qty=10}},true)
        assert(D.forPurchase(k,'flip') and not D.review(k,'flip'))
        assert(D.review(k,'vendor') and not D.forPurchase(k,'vendor'))
        UI.show('deals:flip')
        assert(#select(2,UI.statusTargets())==1)
        """)
