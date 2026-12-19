"""Shopping list, ignored items, learning from the player's searches, key bindings.

Shopping lists: a price as a percentage of the normal one, text export and import, and the line
at login.

Items are found for the shopping list by name, ID or Shift-click; the sniper can skip equipment."""

import pathlib
import unittest

from test_addon import SETUP, run


SHOP = SETUP + '''local F=ForeverFlip
local Sh,D,T=F.Shopping,F.Deals,F.Trade
'''


class ShoppingTests(unittest.TestCase):
    def test_bad_quantity_or_invalid_budget_never_widens_a_saved_rule(self):
        run(SHOP + """local UI = F.UI
        Sh.add('c:10', 100, 4, 'Linen Cloth')
        Sh.setPlan('c:10', {budget=1400, perDay=1})
        UI.show('shop')
        UI.shopItem:SetText(link(10))
        UI.shopMax:SetText('3s')
        for _,value in ipairs({'0','-1','1.5','many'}) do
            UI.shopQty:SetText(value)
            UI.shopAdd:Click()
            local saved = Sh.saved('c:10')
            assert(saved.qty==4 and saved.max==100)
        end
        UI.selectShopping('c:10')
        UI.shopPlanButton:Click()
        local f = UI.shopPlanner
        f.budget:SetText('12g typo')
        f.save:Click()
        assert(f:IsShown() and Sh.saved('c:10').plan.budget==1400)
        f.budget:SetText('1g')
        f.from:SetText('22')
        f.save:Click()
        assert(f:IsShown() and Sh.saved('c:10').plan.budget==1400)
        f.to:SetText('0')
        f.save:Click()
        assert(not f:IsShown() and Sh.saved('c:10').plan.to==0)
        """)

    def test_lookup_reply_keeps_the_next_item_draft(self):
        run(SHOP + """local UI = F.UI
        UI.show('shop')
        local done
        Sh.find = function(text, callback) done = callback end
        UI.shopItem:SetText('Linen Cloth')
        UI.shopAdd:Click()
        UI.shopItem:SetText('Linen Bag')
        done('c:10','Linen Cloth')
        assert(Sh.saved('c:10').qty==20 and UI.shopItem:GetText()=='Linen Bag')
        assert(not UI.shopSelected)
        """)

    def test_selected_list_rule_checks_and_buys_its_own_route(self):
        run(SHOP + """local UI=F.UI
        Sh.add('c:10',90,20,'Linen Cloth')
        UI.show('shop')
        UI.shopTable.rows[1]:Click()
        assert(D.search.key=='c:10' and not UI.shopBuy:IsEnabled())
        assert(UI.shopBar.glyph == 'scan-search' and UI.shopBar.summary:GetText()=='Checking live prices')
        assert(UI.shopCheck.ffIcon and UI.shopBuy.ffIcon and not UI.shopCheck:IsEnabled())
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
        assert(not D.pending('i:30') and UI.shopBuy:IsEnabled(), 'a second click keeps the fresh check')
        UI.shopCheck:Click()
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
        assert(item.ffField.art:IsShown())
        item:SetText('Silk Cloth')
        assert(UI.shopMax:IsShown() and UI.shopQty:IsShown())
        assert(not item.ffField.art:IsShown() and item.ffField.ring:IsShown())
        UI.shopMax:SetText('2s')
        item:SetText('')
        assert(not item.ffField.art:IsShown())
        UI.shopMax:SetText('')
        UI.layoutShopEntry()
        assert(item.ffField.art:IsShown() and not UI.shopQty:IsShown())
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
        local r, s=refresh.ffSlice, remove.ffSlice
        assert(r.art:IsShown() and UI.hiddenRemove.ffSlice.art:IsShown())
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


class ShoppingListTests(unittest.TestCase):
    def test_a_percentage_follows_the_normal_price(self):
        run(SETUP + """local F, S = ForeverFlip, ForeverFlip.Shopping
        local max, percent = S.parseMax(' 80% ')
        assert(max == nil and percent == 80 and S.parseMax('0%') == nil and S.parseMax('2s') == 200)
        local key = 'c:100'
        assert(S.add(key, nil, 5, 'Cloth', nil, 80))
        local history = F.Data.market(F.db, F.Engine.scope()).history
        history[key] = nil
        assert(S.entry(key).max == 0, 'no normal price: nothing is bought')
        assert(S.evaluate({ { unit = 1, qty = 5 } }, key, 1e6) == nil)
        local usual = F.Market.usual
        F.Market.usual = function() return 1000 end
        history[key] = { days = { { d = math.floor(F.Engine.clock() / 86400), min = 700 } } }
        assert(S.entry(key).max == 800 and S.maxPrice(key) == 800)
        assert(S.evaluate({ { unit = 700, qty = 9 } }, key, 1e6).qty == 5)
        assert(S.loginCheck():find('1', 1, true))
        history[key].days[1].min = 900
        assert(S.loginCheck() == nil)
        F.Market.usual = usual""")

    def test_export_and_import(self):
        run(SETUP + """local F, S = ForeverFlip, ForeverFlip.Shopping
        F.db.shopping = {}
        items[100] = items[100] or { name = 'Cloth', vendor = 1, commodity = true, cached = true }
        S.add('c:100', 250, 20, 'Cloth^;|x')
        S.add('g:527:#14307', nil, nil, 'blade of the tiger', nil, 75)
        local text = S.export()
        assert(text:find('max=250;qty=20', 1, true) and text:find('s=14307;max=75%', 1, true), text)
        assert(not text:find('|', 1, true))
        F.db.shopping = {}
        F.AH.kindOf = function(id) return id == 527 and 'gear' or 'commodity' end
        local taken, skipped = S.import(text .. '^No id;max=5')
        assert(taken == 2 and skipped == 1, taken .. ' ' .. skipped)
        assert(F.db.shopping['c:100'].max == 250 and F.db.shopping['c:100'].qty == 20)
        assert(F.db.shopping['g:527:#14307'].percent == 75)
        -- An item the game does not know yet waits, and is given up after a while.
        F.AH.kindOf = function() return nil end
        assert(S.import('x^A;id=100;max=1s') == 1 and S.importing)
        F.AH.kindOf = function() return 'commodity' end
        S.step()
        assert(not S.importing and F.db.shopping['c:100'].max == 100)""")


LOOKUP = SETUP + '''local F=ForeverFlip
local Sh,S=F.Shopping,F.Sniper
enableBrowse()
addItem(8170,'Rugged Leather',0,'commodity');addAuction(8170,500,20)
addItem(8171,'Rugged Hide',0,'commodity');addAuction(8171,900,5)
local got
local function find(text) got=nil;Sh.find(text,function(key,name,message) got={key=key,name=name,message=message} end) end
local function lookup(text) find(text);Sh.step();browseAnswer() end
'''


class LookupTests(unittest.TestCase):
    def test_a_name_the_game_does_not_know_is_searched_on_the_auction_house(self):
        run(LOOKUP + '''lookup('rugged leather')
        assert(got and got.key=='c:8170' and got.name=='Rugged Leather',got and got.message)''')

    def test_a_part_of_one_name_is_enough(self):
        run(LOOKUP + '''lookup('d leath');assert(got.key=='c:8170')''')

    def test_several_matches_are_named(self):
        run(LOOKUP + '''lookup('rugged');assert(not got.key and got.message:find('Rugged Hide',1,true),got.message)''')

    def test_nothing_listed_says_so(self):
        run(LOOKUP + '''lookup('Dreamfoil');assert(got.message=='not_listed')''')

    def test_an_item_id_works(self):
        run(LOOKUP + '''find('8170');if not got then Sh.step() end;assert(got.key=='c:8170')''')

    def test_the_add_button_saves_what_the_lookup_finds(self):
        run(LOOKUP + '''local UI=F.UI;UI.show('shop')
        UI.shopItem:SetText('Rugged Leather');UI.shopMax:SetText('3s');UI.shopAdd:Click()
        Sh.step();browseAnswer();assert(Sh.entry('c:8170') and Sh.entry('c:8170').max==300)''')

    def test_an_item_can_be_ignored_by_name(self):
        run(LOOKUP + '''local UI=F.UI;UI.show('shop')
        UI.shopItem:SetText('Rugged Leather');UI.shopIgnore:Click()
        Sh.step();browseAnswer();assert(Sh.blocked('c:8170') and not Sh.entry('c:8170'))''')

    def test_shift_click_fills_the_item_box(self):
        run(SETUP + '''enableHooks();ChatFrameUtil={InsertLink=function() return false end}
        local F=ForeverFlip;local UI=F.UI;UI.frame=nil;local p=CreateFrame('Frame');UI.createShop(p)
        UI.shopItem.HasFocus=function() return true end
        ChatFrameUtil.InsertLink(link(30));assert(UI.shopItem:GetText()==link(30))''')

    def test_names_compare_without_case_beyond_ascii(self):
        run(SETUP + r'''local U=ForeverFlip.Util
        assert(U.fold('\195\137toffe')==U.fold('\195\169toffe'))
        assert(U.fold('\208\160\208\163')=='\209\128\209\131')''')


class SniperGearTests(unittest.TestCase):
    def test_equipment_is_left_out_unless_on_the_shopping_list(self):
        run(LOOKUP + '''local key='g:900:test blade';F.db.settings.sniperNoGear=true
        S.threshold=function() return 1000 end
        assert(not S.judge(key,900,10,{}));assert(S.judge('c:8170',8170,10,{}))
        Sh.add(key,500);assert(S.judge(key,900,10,{}))''')

    def test_waiting_equipment_is_dropped_when_switched_on(self):
        run(LOOKUP + '''S.candidates={{key='g:900:test blade',score=1},{key='c:8170',score=1}}
        F.db.settings.sniperNoGear=true;S.dropSkipped()
        assert(#S.candidates==1 and S.candidates[1].key=='c:8170')''')



class ShoppingListRemoveAllTests(unittest.TestCase):
    def test_remove_all_asks_then_empties_the_list_and_keeps_orders(self):
        run(SETUP + '''local F, UI = ForeverFlip, ForeverFlip.UI
        StaticPopupDialogs = {}
        local shown
        StaticPopup_Show = function(which) shown = which end
        assert(F.Shopping.add('c:10', 500, 20, 'Linen Cloth'))
        assert(F.Shopping.add('c:20', 900, 5, 'Wool Cloth'))
        assert(F.Shopping.order('c:30', 100, 1, 'Silk'))
        UI.show('shop'); UI.refresh()
        assert(UI.shopRemoveAll:IsShown() and UI.shopRemoveAll:IsEnabled())
        UI.shopRemoveAll:Click()
        assert(shown == 'FOREVERFLIP_SHOP_CLEAR' and #F.Shopping.keys() == 2, 'asked first, nothing removed yet')
        StaticPopupDialogs.FOREVERFLIP_SHOP_CLEAR.OnAccept()
        assert(#F.Shopping.keys() == 0 and F.Shopping.orderEntry('c:30'), 'the list is empty, the order stays')
        UI.refresh()
        assert(not UI.shopRemoveAll:IsEnabled())''')

class PurchasePlannerTests(unittest.TestCase):
    def test_an_entry_outside_its_hours_or_budget_is_no_deal(self):
        run(SETUP + '''local F = ForeverFlip
        local Sh = F.Shopping
        assert(Sh.add('c:10', 500, 20, 'Linen Cloth'))
        local hour = date('*t', now).hour
        Sh.setPlan('c:10', { from = (hour + 2) % 24, to = (hour + 4) % 24 })
        local why, opens = Sh.waiting('c:10')
        assert(why == 'hours' and opens == (hour + 2) % 24 and Sh.entry('c:10') == nil, 'outside its hours')
        Sh.setPlan('c:10', { from = hour, to = (hour + 1) % 24 })
        assert(Sh.waiting('c:10') == nil and Sh.entry('c:10').qty == 20, 'inside its hours')
        Sh.setPlan('c:10', { budget = 2000 })
        assert(Sh.entry('c:10').qty == 4, 'the budget buys four at 500')
        local rule = Sh.saved('c:10')
        Sh.bought('c:10', 4, 'shop', { shoppingRule = rule, cost = 2000 })
        assert(Sh.waiting('c:10') == 'budget' and Sh.entry('c:10') == nil, 'the budget is spent')
        Sh.add('c:10', 600, 10, 'Linen Cloth')
        assert(Sh.saved('c:10').plan and Sh.saved('c:10').plan.spent == 2000, 'an edit keeps the plan')
        -- The budget's buy of today counts: two buys a day leave one.
        Sh.setPlan('c:10', { perDay = 2 })
        assert(Sh.waiting('c:10') == nil, tostring(Sh.waiting('c:10')))
        Sh.bought('c:10', 1, 'shop', { shoppingRule = Sh.saved('c:10'), cost = 600 })
        assert(Sh.waiting('c:10') == 'today', 'two buys a day')
        now = now + 86400
        assert(Sh.waiting('c:10') == nil, 'a new day')
        Sh.setPlan('c:10', nil)
        assert(Sh.saved('c:10').plan == nil)''')

    def test_the_planner_panel_saves_and_the_row_says_what_it_waits_for(self):
        run(SETUP + '''local F, UI = ForeverFlip, ForeverFlip.UI
        local Sh = F.Shopping
        assert(Sh.add('c:10', 500, 20, 'Linen Cloth'))
        UI.show('shop'); UI.refresh()
        UI.selectShopping('c:10'); UI.refresh()
        assert(UI.shopPlanButton:IsShown() and UI.shopPlanButton:IsEnabled())
        UI.shopPlanButton:Click()
        local f = UI.shopPlanner
        assert(f:IsShown(), 'the planner opens over the chart')
        local hour = date('*t', now).hour
        f.from:SetText(tostring((hour + 3) % 24)); f.to:SetText(tostring((hour + 5) % 24))
        f.budget:SetText('1g')
        f.save:Click(); UI.refresh()
        local p = Sh.saved('c:10').plan
        assert(p.from == (hour + 3) % 24 and p.budget == 10000 and not f:IsShown())
        local row
        for _, r in ipairs(UI.shopTable.rows) do if r:IsShown() and r.key == 'c:10' then row = r end end
        row = row or UI.shopTable.rows[1]
        assert(row.cols[4]:GetText():find('waits until', 1, true), row.cols[4]:GetText())''')


if __name__ == '__main__':
    unittest.main()
