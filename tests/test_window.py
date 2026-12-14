"""Auction Codex's own window: a frame of ours on UIParent, dragged by its header and kept where the
player left it. The game's auction house frame stays shown (hiding it ends the session): out of sight
under our window while our pages are open, including Buy, Sell and Auctions in both modes."""

import unittest
from test_addon import run

HOUSE = """
    local F = AuctionCodex
    AuctionHouseFrame = AuctionHouseFrame or CreateFrame("Frame", "AuctionHouseFrame", UIParent)
    local house = AuctionHouseFrame
    house.alpha, house.scale, house.strata = 1, 1, "MEDIUM"
    function house:SetAlpha(a) self.alpha = a end
    function house:SetScale(s) self.scale = s end
    function house:GetScale() return self.scale end
    function house:SetFrameStrata(s) self.strata = s end
    function house:GetFrameStrata() return self.strata end
    house:Show()
"""


class WindowTests(unittest.TestCase):
    def test_pixel_perfect_uses_the_screen_not_the_previous_scale(self):
        run(HOUSE + """
            local UI = F.UI
            local pw, ph, height = 2560, 1440, 1728
            function UIParent:GetWidth() return pw end
            function UIParent:GetHeight() return ph end
            function UIParent:GetEffectiveScale() return .8 end
            function GetPhysicalScreenSize() return 3072, height end
            UI.attach()
            UI.auctionHouseShown()
            UI.show("settings:display")
            local w, auto = UI.win.frame, UI.scaleAuto
            function w:SetScale(s) self.zoom = s end
            function w:GetEffectiveScale() return .8 * (rawget(self, "zoom") or 1) end
            local function changed() w:GetScript("OnEvent")(w, "DISPLAY_SIZE_CHANGED") end
            local function close(a,b) return math.abs(a-b) < .00001 end
            UI.setUIScale(75)
            assert(close(UI.theme.pixelRatio(w), 1296/1180))
            auto:Click()
            assert(F.db.settings.pixelPerfect and UI.uiScalePercent() == 75)
            assert(UI.theme.nativePixels(w) and UI.scaleReset:GetText() == '68.3%')
            assert(not UI.scaleDown:IsEnabled() and UI.scaleUp:IsEnabled())
            for i = 1, 3 do changed() end
            UI.auctionHouseClosed()
            UI.auctionHouseShown()
            assert(close(w.zoom, ph/height) and house.scale == .001)
            auto:Click()
            assert(not F.db.settings.pixelPerfect and close(w.zoom * w.width * height / ph, 1296))
            auto:Click()
            UI.scaleUp:Click()
            assert(not F.db.settings.pixelPerfect and UI.uiScalePercent() == 70)
            auto:Click()
            height = 0
            changed()
            assert(close(w.zoom, 1440 / w.width * .7))
            height = 720
            changed()
            assert(w.zoom * w.height <= ph - 16 and not UI.theme.nativePixels(w))
            assert(select(2, UI.displayScalePercent()) == "Fitted to screen")
            height = 1440
            changed()
            assert(UI.theme.nativePixels(w) and UI.uiScalePercent() == 70)
            UI.scaleDown:Click()
            assert(not F.db.settings.pixelPerfect and UI.uiScalePercent() == 80)
            auto:Click()
            UI.scaleReset:Click()
            assert(not F.db.settings.pixelPerfect and UI.uiScalePercent() == 100)
            auto:Click()
            UI.resetSettings()
            assert(not F.db.settings.pixelPerfect and UI.uiScalePercent() == 100)
        """)

    def test_auto_scale_fits_the_dock_and_resizes_direct_children_independently(self):
        run(HOUSE + """
            local UI = F.UI
            local width = 1366
            function UIParent:GetWidth() return width end
            function UIParent:GetHeight() return 900 end
            function UIParent:GetEffectiveScale() return .75 end
            function GetPhysicalScreenSize() return width, 900 end
            UI.attach()
            UI.auctionHouseShown()
            local w = UI.win.frame
            function w:SetScale(s) self.zoom = s end
            UI.setUIScale(75)
            local dialog = CreateFrame("Frame", nil, UIParent)
            function dialog:SetScale(s) self.zoom = s end
            UI.scaleWindow(dialog, 600, 560)
            assert(dialog.zoom == .75)
            UI.setPixelPerfect(true)
            assert(w.zoom == 1 and dialog.zoom == 1)
            UI.win.mode:Click()
            function UI.simple:SetScale(s) self.zoom = s end
            UI.applyUIScale()
            assert(w.zoom == UI.simple.zoom and w.zoom < 1 and dialog.zoom == 1)
            assert((w.width + UI.simple.dockWidth) * w.zoom <= width - 15.999)
            width = 1920
            w:GetScript("OnEvent")(w, "UI_SCALE_CHANGED")
            assert(w.zoom == 1 and UI.simple.zoom == 1)
            UI.setPixelPerfect(false)
            assert(dialog.zoom == .75 and UI.uiScalePercent() == 75)
        """)

    def test_ui_zoom_keeps_the_auto_fit_as_100_and_survives_reopen(self):
        run(HOUSE + """
            local UI = F.UI
            local pw, ph = 2560, 1440
            function UIParent:GetWidth() return pw end
            function UIParent:GetHeight() return ph end
            F.db.settings.windowScale = .9
            UI.attach()
            UI.auctionHouseShown()
            local w = UI.win.frame
            function w:SetScale(s) self.zoom = s end
            local function changed() w:GetScript('OnEvent')(w, 'UI_SCALE_CHANGED') end
            changed()
            local base = 1440 / w.width
            assert(w.zoom == base and UI.uiScalePercent() == 100)
            for _, p in ipairs({70, 90, 100, 105, 130, 130, 95}) do
                UI.setUIScale(p)
                assert(math.abs(w.zoom - base * p / 100) < .00001)
                assert(UI.windowScale() == .9 and house.scale == .001 and house.alpha == 0)
                assert(UI.uiScalePercent() == p)
            end
            UI.auctionHouseClosed()
            UI.auctionHouseShown()
            assert(math.abs(w.zoom - base * .95) < .00001)
            UI.setUIScale(999)
            assert(UI.uiScalePercent() == 130)
            pw, ph = 1280, 720
            changed()
            assert(UI.uiScaleLimit() >= 100 and UI.uiScaleLimit() < 130)
            assert(w.zoom * w.height <= ph and w.zoom * w.width <= pw)
            assert(F.db.settings.uiScalePercent == 130, 'display changes must not rewrite the preference')
            pw, ph = 2560, 1440
            changed()
            assert(w.zoom == base * 1.3)
            UI.setUIScale(-1)
            assert(UI.uiScalePercent() == 70)
            UI.resetSettings()
            assert(w.zoom == base and UI.uiScalePercent() == 100 and UI.windowScale() == 1)
            F.db.settings.uiScalePercent = "invalid"
            assert(UI.uiScalePercent() == 100)
        """)

    def test_ui_zoom_scales_our_merchant_and_dialogs_but_leaves_the_native_window_alone(self):
        run(HOUSE + """
            local UI = F.UI
            local pw, ph = 2000, 1300
            function UIParent:GetWidth() return pw end
            function UIParent:GetHeight() return ph end
            local make = CreateFrame
            function CreateFrame(...)
                local frame = make(...)
                function frame:SetScale(s) self.zoom = s end
                return frame
            end
            MerchantFrame = make('Frame', 'MerchantFrame', UIParent)
            local native = .87
            function MerchantFrame:SetScale(s) native = s end
            function MerchantFrame:GetScale() return native end
            MerchantFrame:Show()
            UI.setUIScale(85)
            UI.merchant(true)
            local m = UI.merchantWin
            assert(m.frame.zoom == .85 and m.frame:IsShown() and native == .001)
            m.game:Click()
            assert(native == .87 and m.back:IsShown())
            UI.showText('Export', 'hello')
            assert(UI.exportFrame.zoom == .85)
            UI.setUIScale(120)
            assert(m.frame.zoom == 1.2 and UI.exportFrame.zoom == 1.2 and native == .87)
            m.back:Click()
            assert(m.frame.zoom == 1.2 and m.frame:IsShown() and native == .001)
            ph = 600
            assert(m.frame.events.DISPLAY_SIZE_CHANGED and m.frame.events.UI_SCALE_CHANGED)
            m.frame:GetScript('OnEvent')(m.frame, 'DISPLAY_SIZE_CHANGED')
            assert(m.frame.zoom * m.frame.height <= ph)
            UI.merchant(false)
            assert(native == .87)
        """)

    def test_simple_follows_the_visible_window_not_the_hidden_native_scale(self):
        run(HOUSE + """
            local UI = F.UI
            UI.attach()
            UI.auctionHouseShown()
            local rootWidth, rootHeight = 1366, 900
            function UIParent:GetWidth() return rootWidth end
            function UIParent:GetHeight() return rootHeight end
            function UIParent:GetEffectiveScale() return .75 end
            function house:GetEffectiveScale() return self.scale * UIParent:GetEffectiveScale() end
            local win = UI.win.frame
            function win:SetScale(v) self.scale = v end
            function win:GetScale() return self.scale end
            local make = CreateFrame
            function CreateFrame(kind, name, ...)
                local frame = make(kind, name, ...)
                if name == 'AuctionCodexSimple' then
                    function frame:SetScale(v) self.scale = v end
                end
                return frame
            end
            local function bothVisible()
                assert(house.alpha == 0 and house.scale == .001)
                assert(UI.simple:IsVisible() and UI.win.view == 'buy' and not UI.frame:IsShown())
                assert(UI.simple.scale == win.scale and win.scale > .5, tostring(UI.simple.scale))
                assert((win.width + 8 + UI.simple.width) * win.scale <= rootWidth)
                assert(UI.simple.height * UI.simple.scale <= rootHeight)
            end
            UI.win.mode:Click()
            bothVisible()
            local before = win.scale
            UI.setUIScale(75)
            bothVisible()
            assert(win.scale == before * .75)
            UI.setUIScale(130)
            bothVisible()
            UI.setUIScale(100)
            assert(win.scale == before)
            rootWidth, rootHeight = 1920, 1080
            win:GetScript('OnEvent')(win, 'DISPLAY_SIZE_CHANGED')
            bothVisible()
            assert(win.scale > before)
            UI.simple.expert:Click()
            assert(not UI.simple:IsShown() and UI.win.view == 'codex')
            F.db.settings.openSimple = true
            UI.auctionHouseClosed()
            rootWidth, rootHeight = 1280, 720
            UI.auctionHouseShown()
            bothVisible()
        """)

    def test_purse_makes_room_for_high_balances_and_restores_its_width(self):
        run(HOUSE + """
            F.db.settings.mode = "expert"
            F.UI.attach()
            F.UI.auctionHouseShown()
            local w = F.UI.win
            local copper = 123456
            GetMoney = function() return copper end
            F.Util.coins = true
            for _, style in ipairs({"coins", "letters"}) do
                F.db.settings.moneyStyle = style
                copper = 123456
                w.refreshHouse()
                local width = w.purse.width
                assert(width == 95 and w.money:GetText() == F.Util.wallet(copper))
                copper = 1234567890
                w.purse:GetScript("OnEvent")(w.purse, "PLAYER_MONEY")
                assert(w.purse.width >= width + 32)
                assert(w.money:GetText() == F.Util.wallet(copper))
                copper = 5
                w.refreshHouse()
                assert(w.purse.width == width and w.money:GetText() == F.Util.wallet(copper))
            end
        """)

    def test_expert_mode_opens_our_window_and_hides_the_game_frame_under_it(self):
        out = run(HOUSE + """
            F.db.settings.mode = "expert"
            F.UI.attach()
            F.UI.auctionHouseShown()
            local win = F.UI.win.frame
            local first = table.concat({ tostring(win:IsShown()), tostring(F.UI.frame:IsShown()),
                house.alpha, house.scale, house.strata }, " ")
            F.UI.win.show("buy")
            local buy = table.concat({ tostring(F.UI.frame:IsShown()), house.alpha, house.scale,
                house.strata }, " ")
            F.UI.setMode("simple")
            local simple = table.concat({ tostring(win:IsShown()), house.alpha, house.scale,
                house.strata }, " ")
            return first .. " | " .. buy .. " | " .. simple
        """)
        self.assertEqual(out, "true true 0 0.001 MEDIUM | false 0 0.001 MEDIUM | true 0 0.001 MEDIUM")

    def test_expert_opening_tab_is_separate_from_the_codex_page(self):
        run(HOUSE + """
            local UI, s = F.UI, F.db.settings
            UI.attach()
            s.openPage, s.startTab = "shop", "buy"
            UI.auctionHouseShown()
            assert(UI.win.view == "buy" and not UI.frame:IsShown())
            assert(house.alpha == 0 and house.scale == .001)
            UI.auctionHouseClosed()
            s.startTab = "codex"
            UI.auctionHouseShown()
            assert(UI.win.view == "codex" and UI.frame:IsShown())
            assert(UI.section == "shop")
            UI.auctionHouseClosed()
            s.openSimple, s.startTab = true, "buy"
            UI.auctionHouseShown()
            assert(UI.simple:IsShown() and s.openPage == "shop")
        """)

    def test_dragging_the_header_saves_the_place(self):
        out = run(HOUSE + """
            F.db.settings.mode = "expert"
            F.UI.attach()
            F.UI.auctionHouseShown()
            local win = F.UI.win.frame
            function win:GetPoint() return "TOPLEFT", UIParent, "TOPLEFT", 120.4, -200.6 end
            local head = F.UI.win.head
            head.scripts.OnDragStart(head)
            head.scripts.OnDragStop(head)
            local p = F.db.settings.windowPos
            return table.concat(p, " ")
        """)
        self.assertEqual(out, "TOPLEFT TOPLEFT 120 -201")

    def test_closing_the_auction_house_hides_our_window(self):
        out = run(HOUSE + """
            F.db.settings.mode = "expert"
            F.UI.attach()
            F.UI.auctionHouseShown()
            F.UI.auctionHouseClosed()
            return tostring(F.UI.win.frame:IsShown())
        """)
        self.assertEqual(out, "false")


if __name__ == "__main__":
    unittest.main()
