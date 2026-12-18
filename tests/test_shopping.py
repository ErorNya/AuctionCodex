"""Shopping list, ignored items, learning from the player's searches, key bindings."""

import pathlib
import unittest

from test_addon import SETUP, run

SHOP = SETUP + '''local F=ForeverFlip
local Sh,D,T=F.Shopping,F.Deals,F.Trade
'''


class ShoppingTests(unittest.TestCase):
    def test_selected_list_rule_checks_and_buys_its_own_route(self):
        run(SHOP + """local UI=F.UI
        Sh.add('c:10',90,20,'Linen Cloth')
        UI.show('shop')
        UI.shopTable.rows[1]:Click()
        assert(D.search.key=='c:10' and not UI.shopBuy:IsEnabled())
        assert(UI.shopBar.glyph == 'scan-search' and UI.shopBar.summary:GetText()=='Checking live prices')
        assert(UI.shopCheck.codexIcon and UI.shopBuy.codexIcon and not UI.shopCheck:IsEnabled())
        assert(not lastCall('StartCommoditiesPurchase'))
        answer(); UI.refresh()
        assert(D.get('c:10','vendor') and D.buyHolding() and not D.buyHolding('c:10'))
        assert(UI.shopBuy:IsEnabled() and UI.shopBar:IsShown())
        assert(UI.shopBar.summary:GetText():find('15 units',1,true) and UI.shopBar.glyph == 'check')
        UI.shopBuy:Click()
        assert(T.op.route=='shop' and T.op.qty==15 and T.op.cost==900)
        fire('COMMODITY_PRICE_UPDATED',60,900); UI.refresh()
        assert(UI.shopBar.glyph == 'shopping-cart' and UI.shopCancel:IsVisible() and not UI.shopCheck:IsVisible())
        UI.shopBuy:Click()
        assert(not lastCall('ConfirmCommoditiesPurchase'), 'a double click cannot confirm')
        now=now+1; UI.shopBuy:Click()
        assert(lastCall('ConfirmCommoditiesPurchase') and Sh.saved('c:10').qty==20)
        T.onCommodityBought(); UI.refresh()
        assert(Sh.saved('c:10').qty==5 and not UI.shopBuy:IsEnabled())
        assert(F.Engine.char().positions['c:10'].mode=='shop')
        assert(not F.db.errors or not F.db.errors[1])
        """)

    def test_selected_single_item_only_buys_its_checked_auction(self):
        run(SHOP + """local UI=F.UI
        Sh.add('i:30',31000,1,'Linen Bag')
        UI.openShopping('i:30')
        assert(UI.shopSelected=='i:30' and D.search.key=='i:30')
        answer(); UI.refresh()
        assert(UI.shopBuy:IsEnabled())
        UI.shopTable.rows[1]:Click()
        assert(D.pending('i:30') and not UI.shopBuy:IsEnabled())
        run(1)
        answer(); UI.refresh(); UI.shopBuy:Click()
        assert(T.op and T.op.route=='shop' and T.op.cost==30000)
        assert(Sh.saved('i:30').qty==1)
        T.onItemBought(T.op.auctionID); UI.refresh()
        assert(not Sh.saved('i:30') and not UI.shopBar:IsShown() and UI.shopSelected==nil)
        """)

    def test_shop_quote_cannot_escape_the_active_rule(self):
        for action in ('UI.show("sell")', 'UI.show("shop:hidden")', 'UI.selectShopping("i:30")',
                       'Sh.add("c:10",55,3,"Linen Cloth"); UI.refresh()', 'UI.shopRemove:Click(); UI.refresh()'):
            with self.subTest(action=action):
                run(SHOP + """local UI=F.UI
                Sh.add('c:10',90,3,'Linen Cloth')
                Sh.add('i:30',31000,1,'Linen Bag')
                UI.openShopping('c:10'); answer(); UI.refresh(); UI.shopBuy:Click()
                fire('COMMODITY_PRICE_UPDATED',60,180); UI.refresh()
                assert(T.op.state=='quoted')
                """ + action + """
                assert(not T.op and not lastCall('ConfirmCommoditiesPurchase'))
                """)

    def test_competing_order_and_overpriced_checks_never_enable_list_buy(self):
        run(SHOP + """local UI=F.UI
        Sh.add('c:10',90,10,'Linen Cloth')
        Sh.order('c:10',100,20,'Linen Cloth',150)
        UI.openShopping('c:10'); answer(); UI.refresh()
        assert(D.forPurchase('c:10','shop').order)
        assert(not UI.shopBuy:IsEnabled() and not Sh.savedDeal('c:10'))
        Sh.orders['c:10']=nil
        Sh.add('c:10',55,3,'Linen Cloth')
        UI.shopCheck:Click(); run(1); answer(); UI.refresh()
        assert(not UI.shopBuy:IsEnabled())
        assert(UI.shopTable.rows[1].cols[4]:GetText():find('above your price',1,true))
        assert(not lastCall('StartCommoditiesPurchase'))
        """)

    def test_vendor_purchase_price_and_linen_recipe_from_the_book(self):
        run(SHOP + """local UI=F.UI
        addItem(2320,'Coarse Thread',2,'commodity')
        addItem(2589,'Linen Cloth',1,'commodity')
        addItem(2996,'Bolt of Linen Cloth',2,'commodity')
        addAuction(2320,11,10)
        addAuction(2589,18,40)
        addAuction(2996,40,20)
        F.Crafting.rememberMerchantPrice(2320,9)
        Sh.add('c:2320',9,2,'Coarse Thread')
        Sh.add('c:2996',52,8,'Bolt of Linen Cloth')
        fullScan()
        local sources=Sh.sources('c:2996')
        assert(sources.craft==36 and sources.parts[1].qty==2 and sources.parts[1].id==2589)
        assert(Sh.sources('c:2320').merchant==9 and F.AH.vendorPrice(2320)==2)
        UI.openShopping('c:2996'); answer(); UI.refresh()
        assert(UI.shopTable.rows[2].cols[5]:GetText()==F.Util.tableMoney(9))
        assert(UI.shopTable.rows[1].cols[6]:GetText()=='~'..F.Util.tableMoney(36))
        assert(UI.shopBar.detail:GetText():find('2 × Linen Cloth',1,true))
        assert(UI.shopIngredients:IsShown())
        UI.shopIngredients:Click()
        assert(UI.shopSelected=='c:2589' and D.pending('c:2589'))
        assert(Sh.saved('c:2589').qty==16 and Sh.saved('c:2589').max==18)
        assert(Sh.saved('c:2996').qty==8)
        """)

    def test_recipe_yield_missing_prices_and_explicit_caps(self):
        run(SHOP + """local UI=F.UI
        addItem(40,'Ingredient',1,'commodity')
        addItem(41,'Product',5,'commodity')
        Sh.add('c:41',40,7,'Product')
        F.Engine.char().recipes={[4001]={out=41,n=3,r={{40,2}}}}
        assert(not Sh.sources('c:41').craft and not Sh.shopIngredients('c:41'))
        Sh.add('c:40',9,2,'Ingredient')
        addAuction(40,12,10)
        fullScan()
        assert(Sh.sources('c:41').craft==8)
        assert(Sh.shopIngredients('c:41')=='c:40')
        assert(Sh.saved('c:40').qty==6 and Sh.saved('c:40').max==9)
        UI.openShopping('c:41')
        assert(UI.shopBar.detail:GetText():find('/ 3',1,true))
        """)

    def test_lot_at_or_below_the_wanted_price_is_a_shop_deal(self):
        run(SHOP + '''Sh.add('i:30',35000,nil,'Linen Bag');fullScan()
        local d=D.get('i:30');assert(d and d.mode=='shop' and d.cost==30000 and d.profit==5000,d and d.mode)''')

    def test_shop_quantity_limits_the_deal(self):
        run(SHOP + '''addItem(40,'Wool Cloth',0,'commodity');addAuction(40,100,50);Sh.add('c:40',120,7);fullScan()
        local d=D.get('c:40');assert(d and d.qty==7 and d.cost==700)''')

    def test_vendor_or_resale_deal_wins_over_the_shopping_entry(self):
        run(SHOP + '''Sh.add('c:10',200);fullScan();assert(D.get('c:10').mode=='vendor')''')

    def test_shop_purchase_is_not_posted_again(self):
        run(SHOP + '''local c=F.Data.char(F.db,F.Engine.owner())
        F.Data.addPosition(c,'i:30','Linen Bag',1,30000,'shop',35000,now);putBag(0,1,30,1)
        assert(#T.toPost()==0)''')

    def test_ignored_item_never_becomes_a_deal(self):
        run(SHOP + '''Sh.block('c:10','Linen Cloth');fullScan();assert(not D.get('c:10'))
        Sh.unblock('c:10');now=now+901;F.db.lastScan=0;fullScan();assert(D.get('c:10'))''')

    def test_search_field_follows_the_quantity_and_price_inputs(self):
        run(SHOP + '''local UI=F.UI; UI.show('shop')
        local item=UI.shopItem
        function item:GetHeight() return UI.PAGE_ROW end
        function item:GetLeft() return 254 end
        function item:GetRight() return UI.shopQty:IsShown() and 949.72 or 1157.72 end
        UI.layoutShopEntry()
        assert(item.codexField.art:IsShown())
        item:SetText('Silk Cloth')
        assert(UI.shopMax:IsShown() and UI.shopQty:IsShown())
        assert(not item.codexField.art:IsShown() and item.codexField.ring:IsShown())
        UI.shopMax:SetText('2s')
        item:SetText('')
        assert(not item.codexField.art:IsShown())
        UI.shopMax:SetText('')
        UI.layoutShopEntry()
        assert(item.codexField.art:IsShown() and not UI.shopQty:IsShown())
        for _,e in ipairs({item, UI.hiddenItem}) do
            e:GetScript('OnEditFocusGained')(e)
            e:SetText('Ore')
            e:SetText('')
            assert(not e.ghost:IsShown())
            e:GetScript('OnEditFocusLost')(e)
            assert(e.ghost:IsShown())
            e:SetText('Silk')
            assert(not e.ghost:IsShown())
        end''')

    def test_footer_refits_on_the_first_hidden_visit_and_reuses_the_remove_button(self):
        run(SHOP + '''local UI=F.UI; UI.show('shop')
        local remove, refresh=UI.shopRemove, UI.hiddenRefresh
        for _,b in ipairs({remove, refresh, UI.hiddenRemove}) do
            function b:GetHeight() return self.height end
            function b:GetWidth() return self.width end
        end
        UI.show('shop:hidden')
        local r, s=refresh.codexSlice, remove.codexSlice
        assert(r.art:IsShown() and UI.hiddenRemove.codexSlice.art:IsShown())
        local art=s.art
        assert(art:IsShown() and art.width==99)
        UI.show('shop')
        assert(s.art==art and art:IsShown() and art.width==95)
        UI.show('shop:hidden')
        assert(s.art==art and art:IsShown() and art.width==99)
        local u
        function art:SetTexCoord(x) u=x end
        -- The art is only cut again when the state changes: start from the other state.
        local start = not remove:IsEnabled()
        for _,enabled in ipairs({start,not start,start}) do
            u = nil
            remove:SetEnabled(enabled)
            UI.theme.variant(remove, nil)
            assert(art:IsShown() and u==(enabled and 202 or 882)/1024)
        end
        refresh:SetText('Обновить список скрытых товаров')
        UI.layoutShopButtons()
        assert(refresh.width>90 and not r.art:IsShown() and r.m:IsShown())
        refresh:SetText('Refresh')
        UI.layoutShopButtons()
        assert(refresh.width==90 and r.art:IsShown() and not r.m:IsShown())
        refresh.height=36
        r:show(true)
        assert(not r.art:IsShown() and r.m:IsShown())
        UI.theme.nativePixels=function() return false end
        s:show(true)
        assert(not art:IsShown() and s.m:IsShown())''')

    def test_shopping_page_adds_an_item_from_a_link(self):
        run(SHOP + '''local UI=F.UI;UI.show('shop')
        UI.shopItem:SetText(link(30));UI.shopMax:SetText('3g');UI.shopAdd:Click()
        assert(Sh.entry('i:30') and Sh.entry('i:30').max==30000)
        UI.refresh();assert(UI.shopTable.rows[1].key=='i:30')
        UI.shopTable.rows[1]:Click();UI.shopRemove:Click();assert(not Sh.entry('i:30'))''')

    def test_hidden_list_restores_the_original_rule_and_preserves_a_newer_rule(self):
        run(SHOP + '''local UI=F.UI
        Sh.add('c:10',nil,7,'Linen Cloth',190,82)
        UI.show('shop'); UI.shopTable.rows[1]:Click(); UI.shopIgnore:Click()
        assert(Sh.blocked('c:10') and not Sh.saved('c:10'))
        UI.show('shop:hidden')
        assert(UI.shopTable==UI.hiddenTable and UI.hiddenItem:IsShown())
        assert(UI.shopTable.rows[1].cols[1]:GetText()=='Shopping list')
        assert(UI.shopTable.headers[4]:GetText()=='Usual')
        UI.shopTable.rows[1]:Click(); UI.shopRemove:Click()
        local e=Sh.saved('c:10')
        assert(e.percent==82 and e.qty==7 and e.resell==190 and not Sh.blocked('c:10'))
        UI.show('shop'); assert(UI.shopTable==UI.watchTable)
        UI.shopTable.rows[1]:Click(); UI.shopIgnore:Click()
        Sh.add('c:10',888,2,'Linen Cloth')
        UI.show('shop:hidden'); UI.shopTable.rows[1]:Click(); UI.shopRemove:Click()
        assert(Sh.saved('c:10').max==888 and Sh.saved('c:10').qty==2)''')

    def test_hidden_add_and_remove_do_not_create_a_purchase_rule(self):
        run(SHOP + '''local UI=F.UI; UI.show('shop:hidden')
        UI.hiddenItem:SetText(link(30)); UI.shopAdd:Click(); UI.refresh()
        assert(Sh.blocked('i:30') and not Sh.saved('i:30'))
        UI.shopTable.rows[1]:Click(); UI.hiddenRemove:Click()
        assert(not Sh.blocked('i:30') and not Sh.saved('i:30'))
        UI.show('shop')
        assert(not UI.shopMax:IsShown() and not UI.shopQty:IsShown())
        UI.shopItem:SetText('Silk Cloth')
        assert(UI.shopMax:IsShown() and UI.shopQty:IsShown() and UI.shopIgnore:IsEnabled())''')

    def test_ignore_button_on_a_deal(self):
        run(SHOP + '''fullScan();local UI=F.UI;UI.show('deals:all');UI.selectDeal('c:10')
        UI.ignoreButton:Click();assert(Sh.blocked('c:10') and not D.get('c:10'))''')


class LearningTests(unittest.TestCase):
    def test_player_search_verifies_a_deal_at_once(self):
        run(SHOP + '''fullScan();D.list={}
        fire('COMMODITY_SEARCH_RESULTS_UPDATED',10)
        local d=D.get('c:10');assert(d and d.verified==time() and T.canBuy(d))''')

    def test_learning_can_be_switched_off(self):
        run(SHOP + '''fullScan();D.list={};F.db.settings.learnBrowsing=false
        fire('COMMODITY_SEARCH_RESULTS_UPDATED',10);assert(not D.get('c:10'))''')


class BindingTests(unittest.TestCase):
    def test_bindings_file_calls_existing_functions(self):
        xml = (pathlib.Path(__file__).resolve().parent.parent / 'ForeverFlip' / 'Bindings.xml').read_text(encoding='utf-8')
        for name in ('keyBuy', 'keyPost', 'keyCancel', 'keyScan'):
            self.assertIn('ForeverFlip.Engine.%s()' % name, xml)
        run(SHOP + '''for _,n in ipairs({'keyBuy','keyPost','keyCancel','keyScan'}) do assert(type(F.Engine[n])=='function') end
        assert(BINDING_NAME_FOREVERFLIP_BUY=='Buy or confirm the selected deal')''')

    def test_buy_key_buys_then_confirms(self):
        run(SHOP + '''fullScan();local UI=F.UI;UI.show('deals:all');UI.selectDeal('c:10');answer()
        F.Engine.keyBuy();assert(lastCall('StartCommoditiesPurchase'))
        fire('COMMODITY_PRICE_UPDATED',60,900);F.Engine.keyBuy();assert(lastCall('ConfirmCommoditiesPurchase'))''')


if __name__ == '__main__':
    unittest.main()
