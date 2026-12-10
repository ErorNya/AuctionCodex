"""Plans from the Auction Codex site (AuctionCodexPlans, written by Sync): shopping entries, the Selling
floor, the journal's plan ids and the Advisor's Plan page."""

import unittest

from test_addon import SETUP, run

PLANS = SETUP + '''local F=AuctionCodex
local Sh,D,T,P=F.Shopping,F.Deals,F.Trade,F.Plans
local scope=F.Engine.scope()
AuctionCodexPlans={generated=now,plans={
  {id=7,title='Bags',state='active',scope=scope,items={
    {item=30,action='buy_and_sell',quantity=2,max=35000,target=50000},
    {item=10,action='buy_and_vendor',quantity=40,max=90}}},
  {id=8,title='Elsewhere',state='active',scope='EU Other-Horde',items={{item=40,action='buy_and_sell',max=1}}}}}
local c=F.Data.char(F.db,F.Engine.owner())
'''


class SitePlanTests(unittest.TestCase):
    def test_a_plan_row_is_a_shopping_entry_until_its_quantity_is_bought(self):
        run(PLANS + '''local e=assert(Sh.entry('i:30'))
        assert(e.max==35000 and e.qty==2 and e.resell==50000 and e.plan==7,e.max)
        assert(not Sh.entry('c:40'),'a plan of another house is not this one')
        fullScan();local d=D.get('i:30');assert(d and d.mode=='shop' and d.cost==30000,d and d.mode)
        F.Data.log(c,{kind='buy',key='i:30',qty=1,amount=30000,at=now})
        assert(c.journal[#c.journal].plan==7 and c.journal[#c.journal].scope==scope)
        assert(Sh.entry('i:30').qty==1,'one left')
        F.Data.log(c,{kind='buy',key='i:30',qty=1,amount=30000,at=now+1})
        assert(not Sh.entry('i:30'),'the plan is done for this item')''')

    def test_the_players_own_rule_comes_first(self):
        run(PLANS + '''Sh.add('i:30',20000,1,'Linen Bag')
        local e=Sh.entry('i:30');assert(e.max==20000 and not e.plan)''')

    def test_a_resold_plan_item_never_posts_below_its_break_even(self):
        run(PLANS + '''local floor=T.floorFor({key='i:30',kind='item'})
        assert(floor and floor>=35000,'floor '..tostring(floor))
        assert(T.floorFor({key='c:10',kind='commodity'})==nil or T.floorFor({key='c:10',kind='commodity'})<90,
          'a row sold to a merchant sets no floor')
        local q=T.quote('i:30');assert(q.planTitle=='Bags' and q.planTarget==50000)''')

    def test_sales_by_mail_name_no_house_and_an_unplanned_item_no_plan(self):
        run(PLANS + '''F.Data.log(c,{kind='sell',key='i:30',qty=1,amount=48000,at=now})
        local e=c.journal[#c.journal];assert(e.plan==7 and e.scope==nil)
        F.Data.log(c,{kind='post',key='c:99',qty=1,amount=1,at=now})
        e=c.journal[#c.journal];assert(e.plan==nil and e.scope==scope)''')

    def test_the_advisor_shows_the_plan_with_what_is_left(self):
        run(PLANS + '''F.Data.log(c,{kind='buy',key='c:10',qty=15,amount=900,at=now})
        local UI=F.UI;UI.show('advisor:plan');UI.refresh()
        local head,cloth
        for _,r in ipairs(UI.advisorTables.plan.rows) do
          if r:IsShown() and r.action=='siteplan' then head=r end
          if r:IsShown() and r.action=='siteitem' and r.name:GetText():find('Linen Cloth') then cloth=r end
        end
        assert(head and head.name:GetText():find('Bags'),'the plan is named')
        assert(cloth and cloth.cols[2]:GetText()=='25 / 40',cloth and cloth.cols[2]:GetText())
        head:Click();assert(UI.section=='shop',UI.section)''')

    def test_without_the_file_nothing_changes(self):
        run(SETUP + '''AuctionCodexPlans=nil;local F=AuctionCodex
        assert(not F.Shopping.entry('i:30') and #F.Plans.list()==0)
        F.UI.show('advisor:plan');F.UI.refresh()''')


if __name__ == '__main__':
    unittest.main()
