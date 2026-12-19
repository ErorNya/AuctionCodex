"""Forever Flip's own window: a frame of ours on UIParent, dragged by its header and kept where the
player left it. The game's auction house frame stays shown (hiding it ends the session): out of sight
under our window while our pages are open, including Buy, Sell and Auctions in both modes.

More, in the window's header: other addons' auction-house tabs only, never the game's own."""

import unittest

from test_addon import HERE, SETUP, load_lua, lupa, run, runtime, toc_files


HOUSE = """
    local F = ForeverFlip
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
    def test_open_draws_the_configured_page_once_even_after_delayed_callbacks(self):
        for page in ("shop", "deals:vendor"):
            with self.subTest(page=page):
                runtime(False).execute(HOUSE + """
                    local page = ...
                    local UI, E, W = F.UI, F.Engine, F.UI.win
                    F.db.settings.openPage = page
                    -- Finish the separate login work before measuring the opening event.
                    E.update(.96)
                    local timers, count = {}, {}
                    C_Timer = {After = function(delay, fn)
                        if delay == 0 then timers[#timers+1] = fn end
                    end}
                    local function measure(owner, key)
                        local original = owner[key]
                        owner[key] = function(...)
                            count[key] = (count[key] or 0) + 1
                            return original(...)
                        end
                    end
                    for _,key in ipairs({'attach','layoutMenu','layoutChips','refresh','refreshDeals','refreshShop'}) do
                        measure(UI, key)
                    end
                    for _,key in ipairs({'refreshMore','placeHouse','refreshHouse'}) do measure(W, key) end
                    for visit=1,2 do
                        count = {}
                        F.db.ui = {section = 'sell:sale'}
                        E.input()
                        fire('AUCTION_HOUSE_SHOW')
                        assert(UI.frame:IsVisible() and F.db.ui.section == page and not E.dirty)
                        for i=1,7 do
                            local pending = timers
                            timers = {}
                            for _,fn in ipairs(pending) do fn() end
                            E.update(.05)
                        end
                        for _,key in ipairs({'attach','layoutMenu','layoutChips','refresh','refreshMore',
                                'placeHouse','refreshHouse'}) do
                            assert(count[key] == 1, key .. ' on visit ' .. visit .. ': ' .. tostring(count[key]))
                        end
                        assert(count.refreshDeals == (page ~= 'shop' and 1 or nil))
                        assert(count.refreshShop == (page == 'shop' and 1 or nil))
                        E.changed()
                        E.update(.3)
                        assert(count.refresh == 2, 'new changes must still redraw')
                        fire('AUCTION_HOUSE_CLOSED')
                    end
                """, page)

    def test_buy_and_simple_open_without_drawing_the_previous_expert_page(self):
        for simple in (False, True):
            with self.subTest(simple=simple):
                runtime(False).execute(HOUSE + """
                    local simple = ...
                    local UI, s = F.UI, F.db.settings
                    F.Engine.update(.96)
                    s.openSimple, s.startTab = simple, 'buy'
                    F.db.ui = {section='shop'}
                    local refreshes, layouts, refresh, layout = 0, 0, UI.refresh, UI.layoutMenu
                    UI.refresh = function(...) refreshes = refreshes + 1; return refresh(...) end
                    UI.layoutMenu = function(...) layouts = layouts + 1; return layout(...) end
                    fire('AUCTION_HOUSE_SHOW')
                    run(.35)
                    assert(UI.win.view == 'buy' and not UI.frame:IsVisible())
                    assert(refreshes == 0 and layouts == 0, 'Buy draws the results directly')
                    if simple then assert(UI.simple:IsVisible()) end
                    UI.setMode('expert')
                    assert(UI.section == 'shop' and UI.frame:IsVisible() and layouts == 1)
                """, simple)

    def test_selection_reaches_both_table_edges_in_each_layout(self):
        for classic in (False, True):
            with self.subTest(classic=classic):
                lua = lupa.LuaRuntime(unpack_returned_tuples=True)
                load_lua(lua, HERE / 'mock.lua')
                load_lua(lua, HERE.parent / 'tools' / 'render' / 'render_patch.lua')
                for path in toc_files():
                    load_lua(lua, path)
                lua.execute("""
                    ForeverFlipData = {settings={classicUI=..., mode='expert', sniper=false}, introSeen=true}
                    fire('ADDON_LOADED','ForeverFlip')
                    local F, UI = ForeverFlip, ForeverFlip.UI
                    F.db.seenVersion = F.version
                    fire('AUCTION_HOUSE_SHOW')
                    UI.frame:Show()
                    assert((UI.classic == true) == (...))
                    local count = 0
                    for _,row in ipairs(widgets) do
                        if rawget(row,'cols') and rawget(row,'selected') and rawget(row,'hl') then
                            local header = row.points[1].rel
                            local left,right = header.points[1].x,header.points[2].x
                            assert(right < -4, 'the button must not cover the scrollbar')
                            for _,wash in ipairs({row.selected, row.hl}) do
                                local a,b = wash.points[1], wash.points[2]
                                assert(a.rel == row and a.point == 'TOPLEFT' and a.relPoint == 'TOPLEFT')
                                assert(b.rel == row and b.point == 'BOTTOMRIGHT' and b.relPoint == 'BOTTOMRIGHT')
                                assert(left + a.x == 1 and right + b.x == -1)
                            end
                            local color = row.selected.color
                            assert(color[3] > color[1] and color[4] > 0)
                            count = count + 1
                        end
                    end
                    assert(count > 200, 'check all the page tables')
                    if UI.classic then
                        UI.showSimple()
                        local row = UI.simple.rows[1]
                        local mark = row.mark.points
                        assert(row.points[1].x + mark[1].x == 1)
                        assert(row.points[1].x + row.width + mark[2].x == UI.simple.width - 12 - 1)
                    else
                        addItem(30,'Linen Bag',10,'item')
                        owned = {{auctionID=710,itemKey={itemID=30},quantity=1,buyoutAmount=220,timeLeftSeconds=3600}}
                        UI.win.show('mine')
                        fire('OWNED_AUCTIONS_UPDATED')
                        UI.refreshHousePage()
                        local picked
                        for _, w in ipairs(widgets) do
                            if rawget(w,'entry') and w.entry.auction and w:IsVisible() then
                                picked = w
                                break
                            end
                        end
                        picked:Click()
                        assert(picked.selectedMark:IsVisible() and picked.bg:IsVisible())
                        assert(picked.bg.color[3] > picked.bg.color[1])
                        local a,b = picked.bg.points[1], picked.bg.points[2]
                        assert(a.x == -1 and a.rel == picked and b.x == -3 and b.rel.points[1].x == 4)
                    end
                """, classic)

    def test_native_frame_can_arrive_after_auction_show(self):
        for event in ("fire('ADDON_LOADED','Blizzard_AuctionHouseUI')", "F.Engine.update(.1)"):
            with self.subTest(event=event):
                lua = runtime(False)
                lua.execute(HOUSE + """
                    AuctionHouseFrame = nil
                    local ui = F.UI
                    F.db.introSeen = false
                    fire('AUCTION_HOUSE_SHOW')
                    local frame = ui.frame
                    assert(ui.awaitingHouse and ui.win.view == 'codex' and ui.win.veiled)
                    assert(ui.welcomeFrame:IsShown() and not ui.tab and not ui.win.frame:IsShown(),
                        'the first setup shows alone')
                    AuctionHouseFrame = house
                """ + event + """
                    assert(ui.tab and frame == ui.frame and not ui.awaitingHouse)
                    assert(ui.welcomeFrame:IsShown() and house.alpha == 0 and house.scale == 1)
                    fire('AUCTION_HOUSE_CLOSED')
                    assert(house.alpha == 1 and house.scale == 1 and not ui.win.frame:IsShown())
                    assert(not F.db.errors or #F.db.errors == 0)
                """)

    def test_late_auction_frame_never_opens_a_closed_session(self):
        runtime(False).execute(HOUSE + """
            AuctionHouseFrame = nil
            fire('AUCTION_HOUSE_SHOW')
            fire('AUCTION_HOUSE_CLOSED')
            AuctionHouseFrame = house
            fire('ADDON_LOADED','Blizzard_AuctionHouseUI')
            assert(not F.UI.win.frame:IsShown() and not F.UI.awaitingHouse)
            assert(house.alpha == 1 and house.scale == 1)
        """)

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
            assert(UI.theme.nativePixels(w) and UI.scaleReset:GetText() == '1:1')
            assert(not UI.scaleDown:IsEnabled() and not UI.scaleUp:IsEnabled() and not UI.scaleReset:IsEnabled())
            assert(UI.scaleResolution:GetText() == '1180 × 787 px')
            for i = 1, 3 do changed() end
            UI.auctionHouseClosed()
            UI.auctionHouseShown()
            assert(close(w.zoom, ph/height) and house.scale == 1)
            auto:Click()
            UI.scaleUp:Click()
            assert(F.db.settings.pixelPerfect and UI.uiScalePercent() == 75)
            UI.scaleManual:Click()
            assert(not F.db.settings.pixelPerfect and close(w.zoom * w.width * height / ph, 1296))
            UI.scaleDown:Click()
            assert(UI.uiScalePercent() == 70)
            auto:Click()
            height = 0
            changed()
            assert(close(w.zoom, 1440 / w.width * .7))
            assert(UI.scaleReset:GetText() == 'Auto' and UI.scaleResolution:GetText() == '—')
            height = 720
            changed()
            assert(w.zoom * w.height <= ph - 16 and not UI.theme.nativePixels(w))
            assert(select(2, UI.displayScalePercent()) == "Fitted to screen")
            height = 1440
            changed()
            assert(UI.theme.nativePixels(w) and UI.uiScalePercent() == 70)
            UI.scaleDown:Click()
            assert(F.db.settings.pixelPerfect and UI.uiScalePercent() == 70)
            UI.scaleManual:Click()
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
                assert(F.db.settings.windowScale == nil and house.scale == 1 and house.alpha == 0)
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
            assert(w.zoom == base and UI.uiScalePercent() == 100 and F.db.settings.windowScale == nil)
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
                if name == 'ForeverFlipSimple' then
                    function frame:SetScale(v) self.scale = v end
                end
                return frame
            end
            local function bothVisible()
                assert(house.alpha == 0 and house.scale == 1)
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

    def test_offscreen_house_keeps_a_usable_scale_for_auctionator(self):
        runtime(False).execute(HOUSE + """
            local UI, clamped, anchor = F.UI, true
            function house:IsClampedToScreen() return clamped end
            function house:SetClampedToScreen(value) clamped = value end
            function house:SetPoint(...) anchor = {...} end
            local function offscreen()
                assert(UI.win.frame:IsShown() and house:IsShown() and house.alpha == 0)
                -- Auctionator defers creating all its tabs while the scale is below 0.5.
                assert(house:GetScale() >= .5 and house.strata == "MEDIUM")
                assert(not clamped and anchor[1] == "TOPLEFT" and anchor[2] == UIParent
                    and anchor[3] == "TOPRIGHT" and anchor[4] > 0)
            end
            fire("AUCTION_HOUSE_SHOW")
            assert(UI.frame:IsShown())
            offscreen()
            UI.win.show("buy")
            assert(not UI.frame:IsShown())
            offscreen()
            UI.setMode("simple")
            offscreen()
            fire("AUCTION_HOUSE_CLOSED")
            assert(clamped and house.alpha == 1 and house.scale == 1)
        """)

    def test_expert_opening_tab_is_separate_from_the_codex_page(self):
        run(HOUSE + """
            local UI, s = F.UI, F.db.settings
            UI.attach()
            s.openPage, s.startTab = "shop", "buy"
            UI.auctionHouseShown()
            assert(UI.win.view == "buy" and not UI.frame:IsShown())
            assert(house.alpha == 0 and house.scale == 1)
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

    def test_dragging_the_material_plan_saves_the_place(self):
        out = run("""
            local F = ForeverFlip
            addItem(10, 'Simple Wood', 0, 'commodity')
            local plan = F.UI.showMaterialPopup('craft', {
                { key = 'c:10', id = 10, qty = 5, max = 100, total = 500, name = 'Simple Wood' },
            }, { quantity = 1, title = 'Buy materials' }, function() end)
            assert(plan and plan.header and plan:IsShown())
            function plan:GetPoint() return 'TOPLEFT', UIParent, 'TOPLEFT', 135.6, -244.4 end
            plan.header.scripts.OnDragStart(plan.header)
            plan.header.scripts.OnDragStop(plan.header)
            local p = F.db.settings.materialPopupPos
            assert(p and p[3] == 136 and p[4] == -244)
            return table.concat(p, ' ')
        """)
        self.assertEqual(out, "TOPLEFT TOPLEFT 136 -244")

    def test_edge_dock_setting_controls_clamping_after_recovery(self):
        run(HOUSE + """
            local W = F.UI.win
            local clamped
            function W.frame:SetClampedToScreen(value) clamped = value end
            function W.frame:GetPoint() return "TOPLEFT", UIParent, "TOPLEFT", 120.4, -200.6 end
            F.db.settings.windowEdgeDock = true
            W.recoverPosition()
            assert(clamped == false)
            W.setEdgeDock(false)
            assert(clamped == true and F.db.settings.windowEdgeDock == false)
            W.setEdgeDock(true)
            assert(clamped == false and F.db.settings.windowEdgeDock == true)
        """)

    def test_closing_the_auction_house_hides_our_window(self):
        out = run(HOUSE + """
            F.db.settings.mode = "expert"
            F.UI.attach()
            F.UI.auctionHouseShown()
            F.UI.auctionHouseClosed()
            return tostring(F.UI.win.frame:IsShown())
        """)
        self.assertEqual(out, "false")


class WindowCornerTests(unittest.TestCase):
    def test_fractional_frame_measurements_keep_the_cutout_material(self):
        run("""
            local T = ForeverFlip.UI.theme
            for _, layout in ipairs({"expertLayout", "simpleLayout"}) do
                local frame = CreateFrame("Frame")
                frame[layout] = true
                local expert = layout == "expertLayout"
                for _, offset in ipairs({-.37, -.00012, 0, .00012, .37}) do
                    function frame:GetWidth() return (expert and 1180 or 400) + offset end
                    function frame:GetHeight() return (expert and 787 or 599) - offset end
                    local box = T.box(frame, "BACKGROUND", -8, "window")
                    assert(box.frameRules == expert)
                    assert(not box.sheen and not box.hatch and not box.light)
                    assert(box.lit:IsShown() and box.litEnd:IsShown())
                end
            end
        """)

    def test_resizable_overlays_leave_both_diagonals_clear(self):
        run("""
            local T = ForeverFlip.UI.theme
            local frame = CreateFrame("Frame")
            local create = frame.CreateTexture
            local tiles = {}
            function frame:CreateTexture(...)
                local t = create(self, ...)
                function t:SetTexture(name)
                    if name == T.PATH .. "hatch" then tiles[#tiles + 1] = self end
                end
                function t:SetPoint(point, _, _, x, y)
                    if point == "TOPLEFT" then self.x, self.y = x, -y end
                end
                return t
            end
            function frame:GetWidth() return self.width end
            function frame:GetHeight() return self.height end
            frame:SetSize(566, 416)
            local box = T.box(frame, "BACKGROUND", -8, "window")
            assert(box.sheen.x + box.sheen.y >= 18)
            for _, size in ipairs({{566,416}, {522.25, 518.7}, {288,154}}) do
                local w, h = unpack(size)
                frame:SetSize(w, h)
                box.arrange()
                local area = 0
                for _, t in ipairs(tiles) do
                    if t:IsShown() then
                        assert(t.x + t.y >= 18)
                        assert(w + h - t.x - t.y - t.width - t.height >= 17.999)
                        area = area + t.width * t.height
                    end
                end
                assert(area > (w - 2) * (h - 2) - 700)
            end
            box:show(false)
            for _, t in ipairs(tiles) do assert(not t:IsShown()) end
        """)


class MoreTests(unittest.TestCase):
    def test_more_stays_above_the_embedded_house_and_switches_directly_between_pages(self):
        runtime(False).execute(HOUSE + """
            local W = F.UI.win
            local make = CreateFrame
            function CreateFrame(...)
                local frame = make(...)
                function frame:SetFrameStrata(name)
                    -- Moving a live child between strata can reset its level.
                    if rawget(self,'strata') and self.strata ~= name then self.level = 0 end
                    self.strata = name
                end
                function frame:GetFrameLevel()
                    return rawget(self, 'level') or 10
                end
                function frame:SetFrameLevel(level) self.level = level end
                function frame:Raise() self.raised = true end
                function frame:SetScale(scale) self.scale = scale end
                function frame:GetScale() return rawget(self, "scale") or 1 end
                function frame:GetFrameStrata()
                    return rawget(self, 'strata') or self.parent:GetFrameStrata()
                end
                function frame:EnableMouse(on) self.mouse = on end
                return frame
            end
            F.db.introSeen = true
            fire('AUCTION_HOUSE_SHOW')
            local pages, selected = {'Shopping', 'Selling', 'Cancelling', 'Auctionator'}
            local tabs = {}
            for i, name in ipairs(pages) do
                local tab = CreateFrame('Button', nil, house)
                tab:SetText(name)
                tab:SetScript('OnClick', function()
                    selected = name
                    house:SetFrameStrata("DIALOG")
                    house:SetFrameLevel(500)
                end)
                tabs[i] = tab
            end
            F.UI.tabLib = { internalState = { Tabs = tabs } }
            W.refreshMore()
            local order = { MEDIUM = 1, HIGH = 2, DIALOG = 3, FULLSCREEN = 4, FULLSCREEN_DIALOG = 5 }
            local function aboveHouse(button)
                return button:IsVisible() and order[button:GetFrameStrata()] > order[house:GetFrameStrata()]
            end
            local function header()
                assert(W.head:IsVisible() and W.close:IsVisible() and W.purse:IsVisible())
                for _, b in pairs(W.tabs) do assert(b:IsVisible() and b:IsEnabled()) end
                assert(W.head:GetFrameLevel() > 0 and order[W.head:GetFrameStrata()] > order[W.frame:GetFrameStrata()])
                assert(W.more:IsVisible() and W.more:IsEnabled())
            end
            for i, name in ipairs(pages) do
                header()
                W.more:Click()
                assert(W.menu:IsVisible() and W.menu.rows[i].label:GetText() == name)
                W.menu.rows[i]:Click()
                assert(selected == name and W.view == 'other' and not W.menu:IsShown())
                assert(house.alpha == 1 and aboveHouse(W.more), 'the embedded page covers More')
                W.frame:SetScale(.85)
                W.more:Click()
                header()
                assert(W.menu:IsVisible() and W.menu.mouse and aboveHouse(W.menu.rows[1]))
                assert(W.menu.parent == UIParent and W.menu:GetScale() == .85 and W.menu.raised)
                assert(W.menu.rows[1].mouse and W.menu:GetFrameStrata() == 'FULLSCREEN_DIALOG')
                assert(selected == name and W.view == 'other', 'opening the list must keep the active page')
                W.more:Click()
                assert(not W.menu:IsShown() and selected == name)
            end
            for _, key in ipairs({'codex', 'buy', 'sell', 'mine', 'codex'}) do
                W.more:Click()
                W.tabs[key]:Click()
                assert(W.view == key and not W.menu:IsShown())
                assert(house.alpha == 0 and house.strata == 'MEDIUM')
                if key == 'codex' then F.UI.show('settings:display') end
                header()
                W.more:Click()
                assert(W.menu:IsVisible())
                W.menu.rows[2]:Click()
                assert(W.view == 'other' and selected == 'Selling' and not W.menu:IsShown())
                header()
                W.more:Click()
                local down = W.menu:GetScript('OnEvent')
                down(W.menu,'GLOBAL_MOUSE_DOWN')
                assert(W.menu:IsVisible(), 'mouse down over the dropdown must reach its rows')
                pointerAway = true
                down(W.menu,'GLOBAL_MOUSE_DOWN')
                pointerAway = false
                assert(not W.menu:IsShown() and W.view == 'other')
            end
            W.more:Click()
            W.hide()
            assert(not W.menu:IsShown() and house.alpha == 1 and house.strata == 'MEDIUM')
        """)

    def test_more_lists_only_other_addons_tabs(self):
        run(SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
        F.db.introSeen = true
        local function tab(name, text)
            local b = CreateFrame('Button', name)
            b.GetName = function() return name end
            b.GetText = function() return text end
            return b
        end
        AuctionHouseFrame.Tabs = { tab('AuctionHouseFrameBuyTab', 'Buy'), tab('AuctionHouseFrameSellTab', 'Sell'),
            tab('AuctionHouseFrameAuctionsTab', 'Auctions'), tab('AuctionHouseFrameTokenTab', 'Token') }
        local ours = tab('LibAHFrame-1.0-ForeverFlip', 'Forever Flip')
        UI.tabLib = { internalState = { Tabs = { ours } }, GetButton = function() return ours end }
        UI.auctionHouseShown()
        assert(#UI.win.otherTabs() == 0, 'the game tabs and ours are not other addons')
        assert(not UI.win.more:IsShown(), 'More hides without another addon')
        local clicked
        local other = tab('LibAHFrame-1.0-AuctionatorTabs_Shopping', 'Shopping')
        other:SetScript('OnClick', function() clicked = true end)
        table.insert(UI.tabLib.internalState.Tabs, other)
        -- The other addon registered after our AUCTION_HOUSE_SHOW handler.
        local root = UI.tabRoot
        root:GetScript('OnUpdate')(root, .5)
        local list = UI.win.otherTabs()
        assert(#list == 1, 'count ' .. #list)
        assert(list[1].name == 'Shopping', tostring(list[1].name))
        assert(UI.win.more:IsShown(), 'more shown')
        UI.win.more:Click()
        assert(UI.win.menu.rows[1].label:GetText() == 'Shopping')
        table.insert(UI.tabLib.internalState.Tabs, tab('LibAHFrame-1.0-AuctionatorTabs_Selling', 'Selling'))
        root:GetScript('OnUpdate')(root, 1.5)
        assert(UI.win.menu.rows[2]:IsVisible() and UI.win.menu.rows[2].label:GetText() == 'Selling')
        UI.win.menu.rows[1]:Click()
        assert(UI.win.view == 'other', 'view')
        assert(clicked, 'clicked')
        assert(not UI.frame:IsShown(), 'its own page, in our window')""")

    def test_tab_added_to_the_game_list_after_the_first_recheck(self):
        runtime(False).execute(HOUSE + """
            local UI = F.UI
            local W = UI.win
            house.Tabs = {CreateFrame('Button'), CreateFrame('Button'), CreateFrame('Button')}
            fire('AUCTION_HOUSE_SHOW')
            local root = UI.tabRoot
            local tab = CreateFrame('Button', 'OtherTab', house)
            tab:SetText('Wishlist')
            tab:Hide()
            table.insert(house.Tabs, tab)
            root:GetScript('OnUpdate')(root, .5)
            assert(not W.more:IsShown())
            tab:Show()
            local alphaOnClick
            tab:SetScript('OnClick', function() alphaOnClick = house.alpha end)
            root:GetScript('OnUpdate')(root, 1.5)
            assert(W.more:IsVisible() and W.view == 'codex' and not root:GetScript('OnUpdate'))
            W.more:Click()
            assert(W.menu.rows[1].label:GetText() == 'Wishlist')
            W.menu.rows[1]:Click()
            assert(not W.menu:IsShown() and W.view == 'other' and alphaOnClick == 1)
            W.tabs.codex:Click()
            tab:Hide()
            W.more:Click()
            assert(not W.menu:IsShown() and not W.more:IsShown())
        """)

    def test_late_tab_refresh_does_not_open_more_or_rebuild_a_closed_menu(self):
        runtime(False).execute(HOUSE + """
            local UI, W = F.UI, F.UI.win
            F.db.introSeen = true
            fire('AUCTION_HOUSE_SHOW')
            local tab = CreateFrame('Button', 'LateTab', house)
            tab:SetText('Late')
            F.UI.tabLib = { internalState = { Tabs = { tab } } }
            W.refreshMore()
            assert(W.more:IsShown() and (not W.menu or not W.menu:IsShown()))
            W.more:Click()
            assert(W.menu:IsShown() and W.menu.rows[1].label:GetText() == 'Late')
            W.menu:Hide()
            local row = W.menu.rows[1]
            local writes = 0
            local setText = row.label.SetText
            row.label.SetText = function(self, value)
                writes = writes + 1
                return setText(self, value)
            end
            W.refreshMore()
            assert(writes == 0, 'unchanged tab rows are reused')
            local second = CreateFrame('Button', 'LateTabTwo', house)
            second:SetText('Second')
            table.insert(F.UI.tabLib.internalState.Tabs, second)
            W.refreshMore()
            assert(not W.menu:IsShown(), 'a late registration does not pop the menu open')
            W.more:Click()
            assert(W.menu.rows[2]:IsVisible() and W.menu.rows[2].label:GetText() == 'Second')
        """)

    def test_active_hidden_third_party_tab_keeps_more_available_and_hides_native_header(self):
        runtime(False).execute(HOUSE + """
            local W = F.UI.win
            F.db.introSeen = true
            local timers = {}
            C_Timer = { After = function(delay, fn)
                if delay == 0 then timers[#timers+1] = fn end
            end }
            local close = CreateFrame('Button', 'NativeClose', house)
            house.CloseButton = close
            local alpha, mouse = 0.73, true
            function close:SetAlpha(v) alpha = v end
            function close:GetAlpha() return alpha end
            function close:IsMouseEnabled() return mouse end
            function close:EnableMouse(v) mouse = v end
            house.Tabs = { CreateFrame('Button'), CreateFrame('Button'), CreateFrame('Button') }
            local tab = CreateFrame('Button', 'ThirdPartyTab', house)
            tab:SetText('Third party')
            local shown = true
            function tab:IsShown() return shown end
            tab:SetScript('OnClick', function()
                shown = false
                -- A page handler may restore native controls after our first placement.
                alpha, mouse = 0.8, true
            end)
            F.UI.tabLib = { internalState = { Tabs = { tab } } }
            fire('AUCTION_HOUSE_SHOW')
            W.refreshMore()
            W.more:Click(); W.menu.rows[1]:Click()
            assert(W.view == 'other' and close:GetAlpha() == 0 and not close:IsMouseEnabled())
            W.refreshMore()
            assert(W.more:IsShown() and (W.menu == nil or not W.menu:IsShown()), 'More remains usable')
            W.more:Click()
            assert(W.menu:IsShown() and W.menu.rows[1].label:GetText() == 'Third party')
            close:SetAlpha(0.9); close:EnableMouse(true)
            assert(#timers == 1)
            timers[1]()
            assert(close:GetAlpha() == 0 and not close:IsMouseEnabled(), 'late native header reset is hidden')
            W.tabs.codex:Click()
            assert(W.head:IsVisible() and W.more:IsVisible() and house.alpha == 0)
            W.more:Click()
            assert(W.menu.rows[1]:IsVisible(), 'can go back to the hidden tab')
            W.hide()
            assert(close:GetAlpha() == 0.73 and close:IsMouseEnabled(), 'native header state is restored')
        """)


if __name__ == '__main__':
    unittest.main()
