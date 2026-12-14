"""Shopping list, ignored items, learning from the player's searches, key bindings."""

import pathlib
import unittest

from test_addon import SETUP, run

SHOP = SETUP + '''local F=AuctionCodex
local Sh,D,T=F.Shopping,F.Deals,F.Trade
'''


class ShoppingTests(unittest.TestCase):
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
        for _,enabled in ipairs({false,true,false}) do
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
        xml = (pathlib.Path(__file__).resolve().parent.parent / 'AuctionCodex' / 'Bindings.xml').read_text(encoding='utf-8')
        for name in ('keyBuy', 'keyPost', 'keyCancel', 'keyScan'):
            self.assertIn('AuctionCodex.Engine.%s()' % name, xml)
        run(SHOP + '''for _,n in ipairs({'keyBuy','keyPost','keyCancel','keyScan'}) do assert(type(F.Engine[n])=='function') end
        assert(BINDING_NAME_FOREVERFLIP_BUY=='Buy or confirm the selected deal')''')

    def test_buy_key_buys_then_confirms(self):
        run(SHOP + '''fullScan();local UI=F.UI;UI.show('deals:all');UI.selectDeal('c:10');answer()
        F.Engine.keyBuy();assert(lastCall('StartCommoditiesPurchase'))
        fire('COMMODITY_PRICE_UPDATED',60,900);F.Engine.keyBuy();assert(lastCall('ConfirmCommoditiesPurchase'))''')


if __name__ == '__main__':
    unittest.main()
