import unittest

from test_addon import run


BASE = """
local F,UI=ForeverFlip,ForeverFlip.UI
local s,stats=F.db.settings,{items=100,vendorKnown=99,belowVendor=9,salesReady=20}
F.Scan.last={at=now,scope=F.Engine.scope(),total=100,stats=stats}
local boxes={}
for _,e in ipairs(UI.settingBoxes) do boxes[e.field[1]]=e end
for _,e in ipairs(UI.safetyBoxes) do boxes[e.field[1]]=e end
"""


class EmptyDealsTests(unittest.TestCase):
    def test_settings_links_follow_multiline_and_wrapped_explanations(self):
        run(BASE + """
        UI.show("deals:vendor")
        local view=UI.vendorTable
        local _,breaks=view.empty:GetText():gsub("\\n","")
        assert(view.settingsOffset < -(breaks+1)*16)
        view.empty.GetStringHeight=function() return 160 end
        UI.refreshDeals()
        assert(view.settingsOffset < -160)
        view.empty.GetStringHeight=function() return 96 end
        UI.refreshDeals()
        assert(view.settingsOffset < -96 and view.settingsOffset > -160)
        """)

    def test_vendor_shows_scan_exclusions_and_opens_all_limits_together(self):
        run(BASE + """
        s.vendorMinProfit,s.vendorMinDeal,s.vendorMinROI=17,10043,.0325
        stats.vendorDeals,stats.vendorReasons=0,{unit=4,total=2,roi=1,leave=2}
        UI.show("deals:vendor")
        local view=UI.vendorTable
        local text=view.empty:GetText()
        for _,value in ipairs({"9 below vendor price","0 vendor deals","4 below minimum profit per unit",
                "2 below minimum total profit","1 below minimum return","2 left for other buyers",
                "17c per unit","1g 0s 43c total","3.25% return"}) do
            assert(text:find(value,1,true),text)
        end
        assert(view.profitSettings:IsVisible() and not rawget(view,"vendorLimits"))
        view.profitSettings:Click()
        assert(UI.settingsTab=="presets" and boxes.vendorMinROI:IsVisible() and boxes.vendorMinDeal:IsVisible())
        assert(not boxes.leaveLots:IsVisible() and boxes.vendorMinProfit:IsVisible())
        UI.presetTrading:Click()
        assert(boxes.leaveLots:IsVisible() and not boxes.vendorMinProfit:IsVisible())
        assert(s.vendorMinProfit==17 and s.vendorMinDeal==10043 and s.vendorMinROI==.0325)
        """)

    def test_resale_uses_route_counters_and_links_to_profit_and_budget(self):
        run(BASE + """
        s.minProfit,s.minROI=123,.1245
        stats.resaleDeals,stats.resaleReasons=2,{budget=34,no_gap=64}
        stats.reasons={budget=12,small=40}
        UI.show("settings:safety")
        UI.show("deals:flip")
        local view=UI.dealTable
        local text=view.empty:GetText()
        for _,value in ipairs({"Last full scan","2 resale deals","34 over budget","64 without a price gap",
                "1s 23c profit","12.45% return","Budget"}) do
            assert(text:find(value,1,true),text)
        end
        assert(not text:find("12 over budget") and not text:find("40 would earn"))
        view.profitSettings:Click()
        assert(UI.section=="settings" and boxes.minROI:IsVisible() and boxes.minProfit:IsVisible())
        assert(UI.settingsTab=="presets")
        assert(boxes.spendShare:IsVisible() and boxes.itemShare:IsVisible())
        assert(s.minProfit==123 and s.minROI==.1245)
        """)

    def test_legacy_and_missing_data_do_not_claim_zero_or_invent_a_cause(self):
        run(BASE + """
        stats.reasons={small=47}
        local vendor,resale=UI.noVendorText(stats),UI.noResaleText(stats)
        assert(vendor:find("9 below vendor price") and vendor:find("Run Full scan"),vendor)
        assert(not vendor:find("0 vendor deals") and not vendor:find("47"),vendor)
        assert(resale:find("across all strategies") and not resale:find("0 resale deals"),resale)
        assert(not UI.noResaleText(nil):find("price gap"))
        stats.resaleReasons={}
        assert(not UI.noResaleText(stats):find("47 would earn"))
        """)

    def test_links_disappear_on_another_filter_while_busy_and_when_deals_arrive(self):
        run(BASE + """
        UI.show("deals:flip")
        local link=UI.dealTable.profitSettings
        assert(link:IsVisible())
        UI.show("deals:all")
        assert(not link:IsVisible() and not UI.dealTable.empty:GetText():find("vendor"))
        UI.show("deals:vendor")
        local view=UI.vendorTable
        assert(view.profitSettings:IsVisible())
        local busy=F.Scan.busy
        F.Scan.busy=function() return true end
        UI.refreshDeals()
        assert(not view.profitSettings:IsVisible())
        F.Scan.busy=busy
        F.Scan.last=nil
        UI.refreshDeals()
        assert(not view.profitSettings:IsVisible() and view.empty:GetText():find("Press Full scan"))
        addItem(10,"Sample",2000,"commodity")
        addAuction(10,100,1)
        fullScan()
        UI.refreshDeals()
        assert(not view.empty:IsVisible() and not view.profitSettings:IsVisible())
        UI.show("deals:flip")
        assert(link:IsVisible() and link==UI.dealTable.profitSettings)
        """)
