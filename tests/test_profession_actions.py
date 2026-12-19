"""A check or purchase uses the table and plan the player can see."""

import unittest

import test_levelling
from test_addon import SETUP, runtime
from test_classic_ui import classic
from test_crafting import CRAFT

LEVEL = test_levelling.LevellingPageTests.PLAN


class ProfessionActions(unittest.TestCase):
    def both(self, code):
        for layout in ("modern", "classic"):
            with self.subTest(layout=layout):
                client = classic() if layout == "classic" else runtime()
                client.execute(code.removeprefix(SETUP) if layout == "classic" else code)
                client.execute("""
                    local errors=ForeverFlip.db.errors
                    assert(not (errors and errors[1]), errors and errors[1] and errors[1].message)
                """)

    def test_check_all_uses_the_sorted_learned_recipes_and_their_slots(self):
        self.both(SETUP + """
        local F, UI = ForeverFlip, ForeverFlip.UI
        local recipes = {}
        F.Engine.char().recipes = recipes
        for i = 1, 515 do
            addItem(1000+i, 'Product '..i, 500, 'commodity')
            addItem(2000+i, 'Ingredient '..i, 5, 'commodity')
            recipes[i] = {name='Recipe '..i, out=1000+i, n=1, learned=i<=2, r={{2000+i,1},{10,1}}}
        end
        F.db.settings.hideUnlearned=true
        UI.show('crafting')
        UI.craftTable.sortIndex, UI.craftTable.descending = 1, true
        UI.refresh()
        assert(#UI.craftTable.sorted==2 and UI.bulkButton:IsEnabled())
        local scope, keys = UI.statusTargets()
        local expected='c:1002,c:2002,c:10,c:1001,c:2001'
        assert(scope=='crafting' and table.concat(keys,',')==expected,table.concat(keys,','))
        throttleReady=false
        UI.bulkButton:Click()
        local batch = F.Deals.batch
        assert(batch.active and batch.total==5 and table.concat(batch.keys,',')==expected)
        UI.craftHideButton:Click()
        assert(#UI.craftTable.sorted==515 and batch.total==5)
        F.Deals.clear()
        UI.refresh()
        assert(#select(2,UI.statusTargets())==1031)
        recipes[1].learned,recipes[2].learned = false,false
        UI.craftHideButton:Click()
        assert(#UI.craftTable.sorted==0 and not UI.bulkButton:IsEnabled())
        """)

    def test_level_route_and_material_list_each_check_their_own_rows(self):
        self.both(LEVEL + """
        local step = assert(state.plan.steps[1])
        addItem(step.recipe.item, 'Bandage', 100, 'commodity')
        local scope, keys = UI.statusTargets()
        assert(scope=='levelling' and #keys==2 and keys[1]==F.AH.keyFor(step.recipe.item)
            and keys[2]=='c:2589',table.concat(keys,','))
        UI.levelView:Click()
        assert(UI.bulkButton:IsEnabled())
        local _, materials = UI.statusTargets()
        assert(#materials==1 and materials[1]=='c:2589')
        UI.bulkButton:Click()
        assert(F.Deals.batch.total==1 and F.Deals.batch.keys[1]=='c:2589')
        """)

    def test_materials_do_not_widen_a_saved_rule_or_consume_its_quantity(self):
        self.both(CRAFT + """
        local UI,Sh,T=F.UI,F.Shopping,F.Trade
        Sh.add('c:10',1000,90,'Linen Cloth')
        local saved=Sh.saved('c:10')
        fire('TRADE_SKILL_SHOW')
        UI.show('crafting')
        UI.craftTable.rows[1]:Click()
        UI.craftCount:SetText('3')
        UI.refresh()
        assert(UI.craftShop:GetText()==F.Locale.text('Buy materials') and UI.craftShop:IsEnabled())
        UI.craftShop:Click()
        local popup=assert(UI.materialPopup)
        assert(popup:IsShown() and not UI.materialRun)
        popup.confirm:Click()
        assert(UI.section=='crafting' and UI.materialRun.items[1].qty==6)
        for i=1,5 do if F.Deals.search then answer() end run(0.5) end
        assert(not T.op and not lastCall('ConfirmCommoditiesPurchase'))
        popup.confirm:Click()
        assert(T.op and T.op.qty==6 and T.op.cost==360 and T.op.browseOrder)
        fire('COMMODITY_PRICE_UPDATED',60,360)
        UI.refresh()
        assert(popup.confirm:GetText()==F.Locale.text('Confirm purchase'))
        popup.confirm:Click()
        assert(not lastCall('ConfirmCommoditiesPurchase'))
        now=now+1
        popup.confirm:Click()
        assert(lastCall('ConfirmCommoditiesPurchase'))
        fire('COMMODITY_PURCHASE_SUCCEEDED')
        UI.refresh()
        assert(not UI.materialRun and UI.section=='crafting')
        assert(saved==Sh.saved('c:10') and saved.qty==90 and saved.max==1000)
        """)

    def test_level_buy_confirm_and_stop_stay_on_the_plan(self):
        self.both(LEVEL + """
        assert(UI.levelShop:GetText()==F.Locale.text('Buy materials'))
        UI.levelShop:Click()
        local popup=assert(UI.materialPopup)
        assert(popup:IsShown() and not UI.materialRun)
        popup.confirm:Click()
        local count=UI.materialRun.items[1].qty
        assert(UI.section=='levelling' and not F.Shopping.saved('c:2589'))
        for i=1,4 do if F.Deals.search then answer() end run(0.5) end
        popup.confirm:Click()
        local op=F.Trade.op
        assert(op and op.qty==count and op.cost==count*120)
        fire('COMMODITY_PRICE_UPDATED',120,op.cost)
        UI.refresh()
        UI.levelStop:Click()
        assert(not F.Trade.op and not UI.materialRun and not lastCall('ConfirmCommoditiesPurchase'))
        UI.levelShop:Click()
        popup.confirm:Click()
        for i=1,4 do if F.Deals.search then answer() end run(0.5) end
        popup.confirm:Click()
        fire('COMMODITY_PRICE_UPDATED',120,count*120)
        now=now+1
        UI.refresh()
        popup.confirm:Click()
        assert(lastCall('ConfirmCommoditiesPurchase') and UI.section=='levelling')
        fire('COMMODITY_PURCHASE_SUCCEEDED')
        UI.refresh()
        assert(not UI.materialRun and UI.levelPlan:IsShown())
        """)

    def test_a_price_increase_warns_and_still_buys_but_a_stale_response_cannot(self):
        self.both(LEVEL + """
        local said={}
        local notify=F.Engine.notify
        F.Engine.notify=function(m,...) said[#said+1]=tostring(m) return notify(m,...) end
        UI.levelShop:Click()
        local popup=assert(UI.materialPopup)
        popup.confirm:Click()
        local count=UI.materialRun.items[1].qty
        for _,a in ipairs(auctions) do
            if a.item==2589 then a.buyout=121*a.count end
        end
        for i=1,4 do if F.Deals.search then answer() end run(0.5) end
        assert(said[#said]:find('planned price for Linen Cloth is gone',1,true), said[#said])
        assert(UI.levelShop:GetText():find('Linen Cloth',1,true), UI.levelShop:GetText())
        popup.confirm:Click()
        local op=F.Trade.op
        assert(op and op.qty==count and op.cost==count*121, 'bought at the current price')
        UI.levelStop:Click()
        assert(not F.Trade.op and not UI.materialRun)
        UI.levelShop:Click()
        popup.confirm:Click()
        UI.show('shop')
        for i=1,4 do if F.Deals.search then answer() end run(0.5) end
        assert(not UI.materialRun and not F.Trade.op and not F.Deals.browseOffer)
        assert(not F.Shopping.saved('c:2589') and not lastCall('ConfirmCommoditiesPurchase'))
        """)

    def test_next_material_waits_for_a_new_click_and_respects_new_stock(self):
        self.both(LEVEL + """
        state.plan.materials[10]=3
        UI.refresh()
        UI.levelShop:Click()
        local popup=assert(UI.materialPopup)
        popup.confirm:Click()
        local order=UI.materialRun
        local first,second=order.items[1],order.items[2]
        assert(first.id==10 and first.qty==3 and second.id==2589)
        for i=1,4 do if F.Deals.search then answer() end run(0.5) end
        popup.confirm:Click()
        fire('COMMODITY_PRICE_UPDATED',60,F.Trade.op.cost)
        now=now+1
        UI.refresh()
        popup.confirm:Click()
        putBag(0,1,2589,2)
        fire('COMMODITY_PURCHASE_SUCCEEDED')
        UI.refresh()
        for i=1,4 do if F.Deals.search then answer() end run(0.5) end
        assert(order.i==2 and not F.Trade.op and second.deal.qty==second.qty-2)
        popup.confirm:Click()
        local op = F.Trade.op
        assert(op and op.qty==second.qty-2 and op.key=='c:2589')
        fire('COMMODITY_PRICE_UPDATED',120,op.cost)
        putBag(0,1,2589,second.qty)
        UI.refresh()
        assert(not F.Trade.op and not UI.materialRun, 'the new stock covers the outstanding quote')
        """)

    def test_missing_purchase_reply_ends_the_run_until_the_player_checks_the_journal(self):
        self.both(LEVEL + """
        UI.levelShop:Click()
        local popup=assert(UI.materialPopup)
        popup.confirm:Click()
        for i=1,4 do if F.Deals.search then answer() end run(0.5) end
        popup.confirm:Click()
        fire('COMMODITY_PRICE_UPDATED',120,F.Trade.op.cost)
        now=now+1
        UI.refresh()
        popup.confirm:Click()
        assert(F.Trade.op.state=='awaiting')
        now=now+31
        F.Trade.step()
        UI.refresh()
        assert(not UI.materialRun and not F.Trade.op and not F.Deals.pending('c:2589'))
        assert(F.Engine.message=='buy_unknown' and F.Engine.char().unknown[1].key=='c:2589')
        """)
