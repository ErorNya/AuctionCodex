"""T12/T23: Crafting holds two pages, Crafting and Disenchant.

The disenchant deals moved from Deals into Crafting -> Disenchant (the deals page with the
disenchant filter). It has no switch: a character who knows Disenchant always gets the deals. An
empty page always says why: the profession is not learned, no full scan was made, or no material has
a price yet, each with what to do."""

import unittest

from test_addon import SETUP, run
from test_crafting import DE

PAGE = DE + '''local UI=F.UI
local function empty() return UI.dealTable.empty:IsShown() and UI.dealTable.empty:GetText() or '' end
'''


class MenuTests(unittest.TestCase):
    def test_crafting_has_the_crafting_and_disenchant_pages(self):
        run(SETUP + '''local UI=ForeverFlip.UI
        local g=UI.groupOf('deals:disenchant')
        local n=#g.pages
        assert(g.label=='Deals' and g.pages[n-2][1]=='deals:disenchant', 'as the model: a tab of Deals')
        assert(g.pages[n-1][1]=='crafting' and g.pages[n][1]=='levelling')
        assert(UI.groupOf('crafting')==g and UI.groupOf('levelling')==g)
        UI.show('deals:disenchant')
        assert(UI.section=='deals' and UI.filter=='disenchant' and g.current=='deals:disenchant')''')

    def test_there_is_no_switch_any_more(self):
        run(SETUP + '''local F=ForeverFlip;local UI=F.UI
        UI.show('deals:disenchant')
        assert(UI.disenchantBox==nil, 'the Disenchant deals check box is gone')
        F.db.settings.disenchant=false
        function IsPlayerSpell(id) return id==13262 end
        assert(F.Disenchant.active(), 'an old saved "off" no longer hides the deals')''')


class ReasonTests(unittest.TestCase):
    def test_not_learned(self):
        text = run(PAGE + '''function IsPlayerSpell() return false end
        UI.show('deals:disenchant');return empty()''')
        self.assertIn('has not learned Disenchant', text)

    def test_no_scan(self):
        text = run(PAGE + '''UI.show('deals:disenchant');return empty()''')
        self.assertIn('No full scan', text)

    def test_no_material_prices(self):
        text = run(SETUP + '''local F=ForeverFlip;local UI=F.UI
        function IsPlayerSpell(id) return id==13262 end
        fullScan();UI.show('deals:disenchant')
        return UI.dealTable.empty:GetText()''')
        self.assertIn('No disenchanting material has a known price', text)

    def test_a_deal_is_listed_and_none_says_why(self):
        run(PAGE + '''fullScan();UI.show('deals:disenchant')
        local list=F.Deals.visible('disenchant')
        assert(#list==1 and list[1].mode=='disenchant')
        assert(not UI.dealTable.empty:IsShown())
        F.Deals.remove(list[1].key);UI.refresh()
        assert(empty():find('No gear on the auction house sells now'), empty())''')


class DisenchantScanTests(unittest.TestCase):
    REVIEW = PAGE + '''
        local D,S=F.Deals,F.Scan
        local key='g:60:rough boots'
        auctions[#auctions-1].buyout=3400 -- after the cut: 3705, a 9% return
        fullScan()
        local r=assert(D.review(key,'disenchant'))
        '''

    def test_gear_before_its_materials_on_the_first_scan(self):
        run(PAGE + '''
        table.insert(auctions,1,table.remove(auctions,#auctions-1))
        fullScan()
        local d=assert(F.Deals.forPurchase('g:60:rough boots','disenchant'))
        assert(d.cost==400 and d.exit==3705 and d.profit==3305)''')

    def test_profitable_below_limit_is_visible_but_cannot_be_bought_until_rechecked(self):
        run(self.REVIEW + '''
        assert(r.review=='roi' and r.profit==305 and r.qty==1 and not r.lots)
        UI.show('deals:disenchant')
        assert(not UI.dealTable.empty:IsShown() and UI.dealCount('disenchant')==1)
        assert(not D.forPurchase(key,'disenchant') and not F.Trade.buy(key,'disenchant'))
        assert(not F.Trade.op)
        D.verifyCallback(key,{{unit=3680,qty=1,auctionID=11}},true)
        r=assert(D.review(key,'disenchant'))
        assert(r.review=='total' and r.profit==25 and r.checkedAt and not r.verified)
        D.verifyCallback(key,{{unit=2400,qty=1,auctionID=29}},true)
        local d=assert(D.forPurchase(key,'disenchant'))
        assert(d.verified and d.lots[1].auctionID==29 and not D.review(key,'disenchant'))
        ''')

    def test_review_detail_explains_the_disenchant_estimate_and_failed_limit(self):
        run(self.REVIEW + '''
        local detail=table.concat(F.UI.dealDetail(r,nil,nil,now),' | ')
        assert(detail:find('Minimum return',1,true) and detail:find('Disenchant value',1,true),detail)
        assert(detail:find('expected materials',1,true) and detail:find('before buying',1,true),detail)
        F.Deals.verifyCallback(key,{{unit=3680,qty=1}},true)
        r=assert(D.review(key,'disenchant'))
        detail=table.concat(F.UI.dealDetail(r,nil,nil,now),' | ')
        assert(detail:find('Minimum total profit',1,true),detail)
        money=200
        F.Deals.verifyCallback(key,{{unit=400,qty=1}},true)
        r=assert(D.review(key,'disenchant'))
        detail=table.concat(F.UI.dealDetail(r,nil,nil,now),' | ')
        assert(detail:find('spending budget',1,true) and detail:find('Disenchant value',1,true),detail)
        ''')

    def test_failure_empty_result_loss_and_budget(self):
        run(self.REVIEW + '''
        local enqueue=D.enqueue
        D.enqueue=function(k,done) done(k,nil,false) end
        D.verify(key)
        D.enqueue=enqueue
        assert(r.checkFailed and not r.checkedAt)
        D.verifyCallback(key,{},true)
        assert(not D.review(key,'disenchant'))
        D.verifyCallback(key,{{unit=3800,qty=1}},true)
        assert(not D.review(key,'disenchant') and not D.forPurchase(key,'disenchant'))
        money=200
        D.verifyCallback(key,{{unit=400,qty=1}},true)
        assert(D.review(key,'disenchant').review=='budget' and not D.forPurchase(key,'disenchant'))
        F.db.settings.reviewLeads=false
        assert(not D.review(key,'disenchant'))
        ''')

    def test_reviews_survive_reload_and_older_saved_scans(self):
        run('enableTimeLeft()\n' + self.REVIEW + '''
        local scope=F.Engine.scope()
        S.save()
        S.last,D.list=nil,{}
        assert(S.restore(scope) and D.review(key,'disenchant'))
        S.save()
        F.Data.market(F.db,scope).last.reviews.disenchant=nil
        S.last,D.list=nil,{}
        assert(S.restore(scope))
        while S.last.restoreReviews do S.step() end
        r=assert(D.review(key,'disenchant'))
        assert(r.recovered and not D.forPurchase(key,'disenchant'))
        function IsPlayerSpell() return false end
        assert(not D.review(key,'disenchant'))
        ''')

    def test_late_gear_data_with_cached_vendor_price_respects_fresher_results(self):
        for recheck in ("", "D.verifyCallback(key,{},true)", "D.verifyCallback(key,{{unit=4800,qty=1}},true)"):
            with self.subTest(recheck=recheck):
                result = run(PAGE + '''
                local D,S,key=F.Deals,F.Scan,'g:60:rough boots'
                local info=C_Item.GetItemInfo
                F.db.vendor[60]=50
                C_Item.GetItemInfo=function(id) if id~=60 then return info(id) end end
                fullScan()
                assert(not D.forPurchase(key,'disenchant') and S.last.waitGear[60][key])
                ''' + recheck + '''
                C_Item.GetItemInfo=info
                S.itemLoaded(60)
                local d=D.forPurchase(key,'disenchant')
                return d and d.profit
                ''')
                self.assertEqual(result, None if recheck else 3305)


if __name__ == '__main__':
    unittest.main()
