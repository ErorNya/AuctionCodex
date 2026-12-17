import unittest

from test_addon import SETUP, run
from test_site_plans import PLANS


PREFERENCE = SETUP + """
local F=ForeverFlip
local T,c,key=F.Trade,F.Engine.char(),'i:30'
putBag(0,1,30,1)
local function hold(mode,strategy)
    return F.Data.addPosition(c,key,'Linen Bag',1,500,mode,5000,now,nil,'addon',nil,strategy)
end
local function market(price,sure)
    T.prices[key]={at=now,rows={{unit=price,qty=1}}}
    F.Deals.sureAt=function() return sure end
    F.Deals.qualityAt=function() return {reliable=sure~=nil} end
end
local function check(way,chosen,strategy)
    local name,_,_,routes,manual,active=T.sellWay(key,30,1)
    assert(name==way and manual==chosen and active==strategy, tostring(name)..' '..tostring(active))
    assert(routes.vendor and routes.auction and routes.preferred and routes.strategy)
    local ah=way=='auction' and 1 or 0
    assert(#T.toPost()==ah, 'bought queue')
    assert(#T.toPostAll(true)==ah, 'AH queue')
    assert(#T.toPostAll()==ah, 'bulk queue')
    assert(#T.vendorSellList()==1-ah, 'merchant queue')
    return routes
end
"""

PURCHASE = """
local key='c:10'
local function order(d,mode)
    d.key,d.kind,d.id,d.verified=key,'commodity',10,now
    D.list={d}
    assert(T.buy(key,mode))
    assert(T.op.route==mode)
    fire('COMMODITY_PRICE_UPDATED',60,T.op.cost)
    assert(T.confirm())
end
local function settled(d,mode)
    order(d,mode)
    T.onCommodityBought()
    return c.positions[key],c.journal[#c.journal]
end
local rows={{qty=3,unit=60}}
local vendor={mode='vendor',qty=3,cost=180,exit=100,lots=rows,profit=120}
"""


class PreferenceTests(unittest.TestCase):
    def test_disenchant_stock_is_held_until_an_explicit_sale_choice(self):
        run(PREFERENCE + """
        hold('disenchant')
        market(3900)
        local quote=T.quote
        T.quote=function(...)
            local q=quote(...)
            q.best,q.value,q.disenchant='disenchant',10000,10000
            return q
        end
        local UI=F.UI
        UI.show('sell')
        UI.sellTable.rows[1]:Click()
        UI.refresh()
        assert(T.sellWay(key,30,1)=='disenchant')
        assert(#T.toPost()==0 and #T.toPostAll()==0 and #T.vendorSellList()==0)
        assert(UI.chooseAH:IsShown() and UI.chooseVendor:IsShown())
        UI.chooseAH:Click()
        check('auction',true)
        UI.chooseVendor:Click()
        check('vendor',true)
        UI.sellSureReset:Click()
        assert(T.sellWay(key,30,1)=='disenchant')
        assert(#T.toPost()==0 and #T.toPostAll()==0 and #T.vendorSellList()==0)
        """)

    def test_personal_shopping_inventory_stays_out_of_all_automatic_sales(self):
        run(PREFERENCE + """
        local p=hold('shop')
        market(3900)
        local function protected()
            for _,route in ipairs({'auction','vendor'}) do
                T.setRouteChoice(key,route)
                assert(not select(5,T.sellWay(key,30,1)))
                assert(#T.toPost()==0 and #T.toPostAll()==0 and #T.toPostAll(true)==0)
                assert(#T.vendorSellList()==0)
            end
        end
        protected()
        hold('vendor')
        hold('flip','median')
        assert(p.mode=='shop' and p.qty==3)
        protected()
        """)

    def test_tied_routes_prefer_the_purchase_until_manually_overridden(self):
        run(PREFERENCE + """
        hold('vendor')
        market(3900)
        local r=check('vendor',false,'vendor')
        assert(r.both and r.verdict.way=='undecided')
        T.setRouteChoice(key,'auction')
        assert(check('auction',true).preferred=='vendor')
        T.setRouteChoice(key,nil)
        check('vendor',false,'vendor')
        """)

    def test_fresh_profitable_market_can_redirect_vendor_stock(self):
        run(PREFERENCE + """
        hold('vendor')
        market(30000,0.95)
        assert(check('auction',false).preferred=='vendor')
        T.setRouteChoice(key,'vendor')
        check('vendor',true)
        T.setRouteChoice(key,nil)
        now=now+301
        assert(T.sellWay(key,30,1)=='vendor' and #T.vendorSellList()==1)
        """)

    def test_fresh_collapse_can_redirect_a_reset_but_not_its_manual_override(self):
        run(PREFERENCE + """
        hold('flip','median')
        market(3900)
        check('auction',false,'median')
        market(900)
        local r=check('vendor',false)
        assert(r.strategy=='median' and r.preferred=='auction')
        T.setRouteChoice(key,'auction')
        check('auction',true)
        T.setRouteChoice(key,nil)
        market(3900)
        check('auction',false,'median')
        """)

    def test_manual_choice_precedes_disenchanting_and_vendor_marks(self):
        run(PREFERENCE + """
        hold('flip')
        market(3900)
        F.db.toVendor={[key]=now}
        local quote=T.quote
        T.quote=function(...)
            local q=quote(...)
            q.best,q.value,q.disenchant='disenchant',10000,10000
            return q
        end
        T.setRouteChoice(key,'auction')
        check('auction',true)
        T.setRouteChoice(key,'vendor')
        check('vendor',true)
        """)

    def test_a_vendor_lot_does_not_replace_an_existing_resale_exit(self):
        run(PREFERENCE + """
        local p=hold('flip','median')
        F.Data.addPosition(c,key,'Linen Bag',1,100,'vendor',2000,now+1)
        assert(p.mode=='flip' and p.strategy=='median' and p.exit==5000)
        assert(c.lots[2].mode=='vendor')
        """)

    def test_sell_buttons_override_a_bought_route_and_reset_it(self):
        run(PREFERENCE + """
        hold('vendor')
        market(3900)
        local UI=F.UI
        UI.show('sell')
        UI.sellTable.rows[1]:Click()
        UI.refresh()
        assert(UI.chooseAH:IsShown() and UI.chooseVendor:IsShown())
        assert(not UI.sellSureReset:IsShown())
        UI.chooseAH:Click()
        assert(UI.sellSureReset:IsShown() and UI.sellSureReset:IsEnabled())
        assert(not UI.sellBox.full():find('sell it to any vendor',1,true))
        check('auction',true)
        UI.sellSureReset:Click()
        assert(not UI.sellSureReset:IsShown())
        check('vendor',false,'vendor')
        """)

    def test_sale_refresh_shares_one_quote_across_all_buttons(self):
        run(PREFERENCE + """
        hold('flip')
        market(3900)
        local UI=F.UI
        UI.show('sell')
        local quote,read=T.quote,0
        T.quote=function(...)
            read=read+1
            return quote(...)
        end
        UI.refreshSell()
        assert(read==1, read)
        market(900)
        UI.refreshSell()
        assert(read==2 and not UI.postNext:IsEnabled(), read)
        """)


class PurchaseTests(unittest.TestCase):
    def test_simple_buy_keys_ignore_a_hidden_expert_route(self):
        run(PLANS + PURCHASE + """
        local d=assert(Sh.evaluate(rows,key,100000))
        d.key,d.kind,d.id,d.verified=key,'commodity',10,now
        vendor.key,vendor.kind,vendor.id,vendor.verified=key,'commodity',10,now
        d.others={vendor}
        D.list={d}
        D.view='vendor'
        F.Engine.screenReader=function()
            return {simple=true,section='deals',selected=key,filter='all'}
        end
        F.Engine.keyBuyNext()
        assert(T.op.route=='shop')
        fire('COMMODITY_PRICE_UPDATED',60,T.op.cost)
        F.Engine.keyBuy()
        assert(lastCall('ConfirmCommoditiesPurchase'))
        """)

    def test_independent_purchase_does_not_consume_orders_or_site_plan(self):
        run(PLANS + PURCHASE + """
        assert(Sh.order(key,100,10,'Linen Cloth',150))
        local p,e=settled(vendor,'vendor')
        assert(p.mode=='vendor' and e.plan==nil and P.bought(7,10)==0)
        assert(Sh.orderEntry(key).qty==10)
        """)

    def test_vendor_plan_is_booked_as_vendor_stock_even_on_late_settlement(self):
        run(PLANS + PURCHASE + """
        assert(P.bought(7,10)==0)
        order(assert(Sh.evaluate(rows,key,100000)),'shop')
        now=now+31
        T.step()
        T.settle(1,true)
        local p=c.positions[key]
        assert(p.mode=='vendor' and p.strategy=='vendor')
        assert(P.bought(7,10)==3 and Sh.entry(key).qty==37)
        """)

    def test_fight_order_consumes_only_its_own_units_after_late_settlement(self):
        run(PLANS + PURCHASE + """
        assert(Sh.order(key,100,10,'Linen Cloth',150))
        order(assert(Sh.evaluate(rows,key,100000)),'shop')
        now=now+31
        T.step()
        T.settle(1,true)
        assert(c.positions[key].mode=='flip' and P.bought(7,10)==0)
        assert(Sh.orderEntry(key).qty==7)
        """)

    def test_vendor_run_cannot_confirm_a_shopping_quote_for_the_same_item(self):
        run(PLANS + PURCHASE + """
        assert(Sh.order(key,100,10,'Linen Cloth',150))
        local d=assert(Sh.evaluate(rows,key,100000))
        d.key,d.kind,d.id,d.verified=key,'commodity',10,now
        D.list={d}
        assert(T.buy(key,'shop'))
        fire('COMMODITY_PRICE_UPDATED',60,T.op.cost)
        T.run={key=key,skipped={},bought=0,clicked=now}
        assert(T.runState()~='confirm')
        T.runClick()
        assert(not lastCall('ConfirmCommoditiesPurchase'))
        """)

    def test_hardware_keys_never_confirm_another_strategy_for_the_same_item(self):
        for action in ('keyBuy', 'keyBuyNext'):
            with self.subTest(action=action):
                run(PLANS + PURCHASE + """
                local d=assert(Sh.evaluate(rows,key,100000))
                d.key,d.kind,d.id,d.verified=key,'commodity',10,now
                vendor.key,vendor.kind,vendor.id,vendor.verified=key,'commodity',10,now
                vendor.others={d}
                D.list={vendor}
                assert(T.buy(key,'shop'))
                fire('COMMODITY_PRICE_UPDATED',60,T.op.cost)
                assert(T.matchesQuote(key,'shop') and not T.matchesQuote(key,'vendor'))
                assert(not T.matchesQuote('i:30','shop'))
                F.UI.selected=key
                D.view='vendor'
                F.Engine.""" + action + """()
                assert(not lastCall('ConfirmCommoditiesPurchase') and not T.op)
                """)

    def test_provisional_prices_cannot_be_bought_even_with_an_old_verified_stamp(self):
        run(PLANS + PURCHASE + """
        vendor.key,vendor.kind,vendor.id,vendor.verified,vendor.provisional=key,'commodity',10,now,now
        D.list={vendor}
        assert(not T.canBuy(vendor) and not T.buy(key,'vendor'))
        assert(not lastCall('StartCommoditiesPurchase'))
        """)

    def test_new_limits_or_source_make_a_saved_commodity_quote_invalid(self):
        for change in (
            "Sh.add(key,55,10,'Cloth')",
            "Sh.add(key,90,1,'Cloth')",
            "Sh.order(key,90,10,'Cloth',150)",
            "Sh.remove(key)",
        ):
            with self.subTest(change=change):
                run(PLANS + PURCHASE + """
                assert(Sh.add(key,90,10,'Cloth'))
                local d=assert(Sh.evaluate(rows,key,100000))
                d.key,d.kind,d.id,d.verified=key,'commodity',10,now
                D.list={d}
                assert(T.buy(key,'shop'))
                fire('COMMODITY_PRICE_UPDATED',60,T.op.cost)
                assert(T.op.state=='quoted')
                """ + change + """
                assert(not T.confirm() and not T.op)
                assert(not lastCall('ConfirmCommoditiesPurchase'))
                """)

    def test_canceled_undercut_is_never_filled_from_a_saved_shopping_rule(self):
        run(PLANS + PURCHASE + """
        assert(Sh.add(key,100,10,'Linen Cloth',150))
        assert(Sh.order(key,100,10,'Linen Cloth',150))
        local d=assert(Sh.evaluate(rows,key,100000))
        d.key,d.kind,d.id,d.verified=key,'commodity',10,now
        D.list={d}
        Sh.orders[key]=nil
        assert(not T.canBuy(d) and not T.buy(key,'shop'))
        assert(Sh.saved(key).qty==10)
        """)

    def test_transfer_purchase_updates_the_trip_only(self):
        run(PLANS + PURCHASE + """
        local trip={from=F.Engine.scope(),to='Neutral',at=now,items={}}
        trip.items[key]={max=90,qty=10,bought=0,sell=150,net=120}
        F.db.trip=trip
        local p,e=settled(assert(Sh.evaluate(rows,key,100000)),'shop')
        assert(p.strategy=='transfer' and F.Transfer.carrying(key))
        assert(trip.items[key].bought==3 and e.plan==nil)
        assert(#T.toPost()==0 and #T.vendorSellList()==0)
        """)
