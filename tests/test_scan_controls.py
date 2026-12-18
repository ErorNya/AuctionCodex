import unittest

from test_addon import SETUP, run


BASE = SETUP + """
local F, UI, S, D = ForeverFlip, ForeverFlip.UI, ForeverFlip.Scan, ForeverFlip.Deals
UI.show("deals:all")
"""


class ScanControlTests(unittest.TestCase):
    def test_idle_click_sends_immediately_and_reports_elapsed_time(self):
        run(BASE + """
        local start = now
        UI.scanButton:Click()
        assert(lastCall("ReplicateItems") and S.job.at == start and not S.wanted)
        now = now + 4
        UI.refreshStatus()
        assert(UI.status:GetText():find("4 s elapsed", 1, true), UI.status:GetText())
        local line, share = UI.runningWork()
        assert(line == UI.status:GetText() and share == 0)
        S.step()
        assert(UI.runningWork():find("Receiving auctions", 1, true))
        fire("REPLICATE_ITEM_LIST_UPDATE")
        assert(S.job.state == "reading" and UI.runningWork():find("Reading auctions", 1, true))
        assert(S.cooldown() == S.COOLDOWN - 4)
        while S.job do S.step() end
        assert(S.last.stats.timing.queue == 0 and S.last.stats.timing.answer == 4)
        assert(F.db.traceStats["scan.answer.s"].total == 4)
        S.save()
        S.last = nil
        assert(S.restore(F.Engine.scope()))
        UI.show("settings:developer")
        assert(UI.scanMetrics.answer:GetText() == "4 s")
        assert(UI.scanMetrics.vendorDeals:GetText() == tostring(S.last.stats.vendorDeals))
        """)

    def test_queued_click_starts_at_first_opportunity_and_cannot_extend_deadline(self):
        run(BASE + """
        D.search = {source="auto", key="c:10"}
        UI.scanClick()
        local untilAt = S.wanted
        assert(untilAt and not lastCall("ReplicateItems"))
        assert(UI.scanReady() and UI.scanCaption()=="Cancel queued scan")
        assert(UI.runningWork():find("queued",1,true))
        now = now + 2
        F.Engine.keyScan()
        assert(S.wanted == untilAt)
        D.search = nil
        S.step()
        assert(S.job and not S.wanted and lastCall("ReplicateItems"))
        now = now + 7
        fire("REPLICATE_ITEM_LIST_UPDATE")
        while S.job do S.step() end
        local t = S.last.stats.timing
        assert(t.queue == 2 and t.answer == 7)
        """)

    def test_cancelling_a_queued_click_does_not_consume_a_scan(self):
        run(BASE + """
        D.search = {source="sniper", key="c:10"}
        UI.scanClick()
        assert(S.wanted)
        UI.scanClick()
        D.search = nil
        S.step()
        assert(not S.wanted and not S.busy() and not lastCall("ReplicateItems") and S.cooldown()==0)
        """)

    def test_synchronous_reply_survives_reopen_without_counting_read_time_as_wait(self):
        run(BASE + """
        replicateEventInside=true
        assert(S.request() and F.db.scanPending.answered)
        S.stop()
        now = now + 9
        assert(S.resume(F.Engine.scope()))
        S.step()
        now = now + S.SETTLE
        while S.job do S.step() end
        assert(S.last.stats.timing.answer == 0 and S.last.stats.timing.read >= 9)
        """)

    def test_dev_mode_recovers_from_trace_off_and_reports_do_not_change_settings(self):
        run(BASE + """
        UI.show("settings:developer")
        SlashCmdList.FOREVERFLIP("trace off")
        assert(not UI.traceBox:GetChecked())
        SlashCmdList.FOREVERFLIP("dev")
        assert(UI.devBox:GetChecked() and UI.traceBox:GetChecked() and F.Log.dev())
        F.Log.stat("scan.answer.s", 8)
        F.Log.slow(3300,"c:10","late")
        F.Log.trace("test_event")
        for b, word in pairs({[UI.timingButton]="scan.answer.s", [UI.slowButton]="late",
                              [UI.traceShowButton]="test_event"}) do
            b:Click()
            assert(UI.exportFrame.box:GetText():find(word,1,true))
            UI.exportFrame:Hide()
        end
        UI.traceBox:SetChecked(false)
        UI.traceBox:Click()
        assert(not F.Log.tracing() and not F.db.settings.dev and not UI.devBox:GetChecked())
        SlashCmdList.FOREVERFLIP("trace on")
        assert(F.Log.tracing() and not F.Log.dev())
        F.Scan.last={stats={}}
        UI.refreshDeveloper()
        assert(UI.scanMetrics.queue:GetText()=="—" and UI.scanMetrics.total:GetText()=="—")
        """)

    def test_vendor_limits_use_save_and_preserve_per_unit_setting(self):
        run(BASE + """
        local perUnit = F.db.settings.vendorMinProfit
        UI.show("settings")
        local boxes = {}
        for _, b in ipairs(UI.settingBoxes) do boxes[b.field[1]]=b end
        assert(not boxes.vendorMinROI:IsVisible())
        UI.menuKids["settings:presets"]:Click()
        assert(boxes.vendorMinROI:IsVisible() and boxes.vendorMinDeal:IsVisible())
        boxes.vendorMinROI:SetText("3.25")
        boxes.vendorMinDeal:SetText("2s 1c")
        assert(F.db.settings.vendorMinDeal==0)
        UI.saveButton:Click()
        assert(F.db.settings.vendorMinDeal==201 and F.db.settings.vendorMinROI==0.0325)
        assert(F.db.settings.vendorMinProfit==perUnit)
        """)


class SellerControlTests(unittest.TestCase):
    def test_empty_list_and_paging_after_last_seller_is_allowed(self):
        run(BASE + """
        UI.showSellers()
        local w=UI.shoppingDialog
        local width, height=w:GetSize()
        assert(width<500 and height<220 and w.empty:IsShown() and w.help:IsShown())
        assert(not w.page:IsShown() and not w.next:IsShown() and not w.prev:IsShown())
        for i=1,8 do assert(F.Sellers.set("Seller"..i,true)) end
        UI.showSellers()
        assert(not w.empty:IsShown() and w.next:IsShown() and w.next:IsEnabled())
        w.next:Click()
        assert(w.page:GetText()=="2 / 2" and not w.rows[2].button:IsShown())
        w.rows[1].button:Click()
        assert(#F.Sellers.names()==7 and not w.next:IsShown() and not w.page:IsShown())
        for i=1,7 do w.rows[1].button:Click() end
        assert(w.empty:IsShown() and not w.rows[1].button:IsShown() and #F.Sellers.names()==0)
        assert(select(2,w:GetSize())==height)
        UI.showSellers({"Seller1"})
        w.rows[1].button:Click()
        assert(w.rows[1].info:GetText()=="Ignored" and not w.empty:IsShown())
        w.close:Click()
        assert(not w:IsShown())
        """)
