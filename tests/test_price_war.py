import unittest

from test_addon import run
from test_status_ui import SETUP


WAR = SETUP + """
local M = F.Market
local h, t, key = {}, F.Engine.clock(), 'c:10'
F.Data.market(F.db, F.Engine.scope()).history[key]=h
local function observe(at,cuts)
    M.recordSales(h,{[100]=12},900,at,{},cuts)
end
"""


class PriceWar(unittest.TestCase):
    def test_only_recent_repeated_undercuts_or_own_responses_predict_a_war(self):
        run(WAR + """
        observe(t-36000,15)
        assert(not M.priceWar(h,t-36000))
        observe(t-900,5)
        assert(not M.priceWar(h,t-900))
        observe(t-900,5)
        assert(not M.priceWar(h,t-900))
        observe(t,4)
        assert(M.priceWar(h,t)>0)
        assert(not M.priceWar(h,t+M.WAR_WINDOW+1))
        assert(not M.priceWar(h,t-10))
        observe(t+M.WAR_WINDOW+1,0)
        assert(not M.priceWar(h,t+M.WAR_WINDOW+1))
        assert(not M.priceWar({},t,2) and M.priceWar({},t,3)>0)
        """)

    def test_penalty_is_bounded_and_does_not_change_direct_vendor_income(self):
        run(WAR + """
        observe(t-900,7)
        observe(t,6)
        local d=deal(10,"flip")
        local sure,parts=D.sure(d,t)
        assert(parts.war and parts.beforeWar>sure and parts.warRisk>0 and parts.warRisk<=0.5)
        assert(UI.sureSentence(d,t):find("Price war") and UI.warNote(sure,parts):find("Sure"))
        local _,lo,hi=D.sureRange(key,d.exit,1,t)
        assert(lo<=sure and hi>=sure and lo>=0 and hi<=1)
        local v=deal(10,"vendor")
        assert(D.sure(v,t)==1 and not UI.warNote(D.sure(v,t)))
        assert(D.sureAt(key,d.exit,100,t)==sure)
        local _,_,_,war=UI.purchaseSummary(d)
        assert(war:find("Price war"))
        local before=parts.beforeWar
        h.sales.priorCutAt=0
        local calm,still=D.sure(d,t)
        assert(not still.war and math.abs(calm-before)<0.000001)
        """)

    def test_fight_history_immediately_invalidates_cached_sure_and_expires(self):
        run(WAR + """
        observe(t-900,0)
        observe(t,0)
        local before=D.sureAt(key,100,1,t)
        F.db.fights={[key]={t-86401,t-86400,t-1800,t-900,t+600}}
        assert(F.Trade.rounds(key,t)==3)
        local lower,parts=D.sureAt(key,100,1,t)
        assert(lower<before and parts.war)
        local calm,clear=D.sureAt(key,100,1,t+1)
        assert(not clear.war and calm>lower)
        """)

    def test_no_alert_leaks_from_chat_only_and_no_alert_repeats(self):
        run(SETUP + """
        local s=F.db.settings
        local say,sound,flash=0,0,0
        F.Log.setEcho("deal",true)
        function print() say=say+1 end
        function F.Log.sound() sound=sound+1 end
        function FlashClientIcon() flash=flash+1 end
        local d=deal(10)
        s.alertMinProfit=100
        assert(not D.alert(d))
        s.alertMinProfit,s.alerts=0,false
        local n=#F.Log.history
        assert(D.alert(d))
        assert(#F.Log.history==n+1 and F.Log.history[n+1].category=="deal")
        assert(say==0 and sound==0 and flash==0 and not UI.dealNotice)
        s.alerts,s.alertSound=true,false
        assert(not D.alert(d))
        d.profit=120
        s.alertDuration,s.alertPosition=8,"LEFT"
        assert(D.alert(d) and say==1 and sound==0 and flash==0)
        local frame=UI.dealNotice
        assert(frame:IsShown() and frame.remaining==8 and frame.caption:GetText()==d.link)
        frame:GetScript("OnUpdate")(frame,8.1)
        assert(not frame:IsShown())
        s.alertSound=true
        assert(D.alert(deal(20)) and flash==1 and sound==1)
        s.alerts=false
        frame:GetScript("OnUpdate")(frame,0.01)
        assert(not frame:IsShown())
        """)
