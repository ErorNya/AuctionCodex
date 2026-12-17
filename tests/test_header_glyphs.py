"""Auction header icons keep their own selection state, anchors and transparency."""
import struct
import unittest

from test_addon import ADDON, run, runtime


class HeaderGlyphTests(unittest.TestCase):
    def test_fractional_fonts_keep_their_source_sizes_and_independent_parents(self):
        run("""
            local UI = ForeverFlip.UI
            local T = UI.theme
            local ratio = 1296/1180
            GetPhysicalScreenSize = function() return 1920, 1080 end
            UIParent.GetHeight = function() return 1080 end
            UIParent.GetEffectiveScale = function() return 1 end
            UI.frame.GetEffectiveScale = function() return ratio end
            UI.win.frame.GetEffectiveScale = function() return 1 end
            UI.merchantWin.frame = CreateFrame("Frame", nil, UIParent)
            UI.merchantWin.frame.GetEffectiveScale = function() return .75 end
            GameFontHighlight = { GetFont = function() return "base", 12, "" end }
            function CreateFont(key)
                local f = {}
                function f:SetFont(file, size) self.size = size end
                function f:SetTextColor() end
                _G[key] = f
                return f
            end
            T.refreshFonts()
            local label = T.text("CodexSettingLabel", 12)
            local pref = T.text("CodexPreference", 10)
            local goods = T.text("CodexGoodsName", 13)
            local common = T.text("CodexBody", 12)
            local function close(a,b) return math.abs(a-b) < .00001 end
            assert(close(label.size * ratio,13) and close(pref.size * ratio,12))
            assert(close(goods.size * .75,10) and common.size == 12)
            for _, value in ipairs({1, 1.464, .75, 1, 1296/1180, 1}) do
                ratio = value
                T.refreshFonts()
                assert(close(label.size * ratio, math.floor(12 * ratio + .5)))
                assert(close(goods.size * .75,10) and common.size == 12)
            end
            assert(label.size == 12 and pref.size == 10)
        """)

    def test_fractional_buttons_and_rules_switch_back_to_the_original_material(self):
        run("""
            local UI = ForeverFlip.UI
            local T, b = UI.theme, UI.scanButton
            local ratio = 1
            GetPhysicalScreenSize = function() return 1920, 1080 end
            UIParent.GetHeight = function() return 1080 end
            UIParent.GetEffectiveScale = function() return .8 end
            b.GetEffectiveScale = function() return .8 * ratio end
            b.GetWidth = function() return 194 end
            b.GetHeight = function() return 36 end
            local slice, rule = b.codexSlice, b:CreateTexture()
            function rule:SetHeight(h) self.h = h end
            function rule:SetSnapToPixelGrid(s) self.snap = s end
            local divider = b:CreateTexture()
            function divider:SetHeight(h) self.h = h end
            T.tableRule(divider, b, 25, 30, 2, 0)
            for _, r in ipairs({1, .75, 1296/1180, 1.464, 1}) do
                ratio = r
                T.refreshEdges()
                assert(slice.art:IsShown() == (r == 1) and slice.ring:IsShown() == (r ~= 1))
                assert(math.abs(divider.h * r - (r == 1 and 5 or 1)) < .00001)
                T.panelRule(rule, b, 27.5)
                if r ~= 1 then assert(rule.snap and math.abs(rule.h * r - 1) < .00001) end
            end
        """)

    def test_sidebar_uses_one_accent_and_restores_the_live_bar_on_scrolled_rows(self):
        run("""
            local UI = ForeverFlip.UI
            UI.show("deals:all")
            local T, row = UI.theme, UI.categories[1]
            local wash, bar = row.selected, row.codexBar
            function wash:SetTexCoord(u, r, v, b) self.w, self.h = (r - u)*1024, (b - v)*512 end
            local width, height = row.width, row.height
            T.navPosition(row, 1, T.expert.menuTop)
            wash:Show()
            assert(wash.w == 221 and wash.h == 38 and not bar:IsShown())
            assert(row.width==width and row.height==height)
            T.navPosition(row, nil, T.expert.menuTop)
            assert(bar:IsShown())
            wash:Hide()
            assert(not bar:IsShown())
            wash:Show()
            assert(bar:IsShown())
            T.navPosition(row, 1, T.expert.menuTop)
            assert(not bar:IsShown())
            local line = UI.navSep
            function line:SetHeight(height) self.height = height end
            T.navRule(line, UI.leftPanel, true, 178, 3, -8)
            assert(line.height == 8)
            T.navRule(line, UI.leftPanel, false, 178, 3, -8)
            assert(line.height <= 5)
        """)

    def test_tab_ink_changes_with_selection_and_keeps_the_native_fallback(self):
        run("""
            local F = ForeverFlip
            local W, T = F.UI.win, F.UI.theme
            local pressed = false
            local b = W.headerTab(W.head, "buy", "Buy", function() pressed = true end, false, true, 245.86)
            local icon = b.icon
            function icon:SetTexture(path) self.path = path end
            function icon:SetTexCoord(u, r, v, bottom) self.u, self.v = u, v end
            function icon:SetVertexColor(r, g, b) self.tint = r end
            b:select(false)
            assert(icon.path == T.PATH .. "header" and icon.u == 4/256 and icon.v == 54/128)
            b:select(true)
            assert(icon.v == 86/128 and icon.tint == 1 and icon.width == 19)
            F.db.settings.accent = "emerald"
            T.applyPreferences()
            b:select(true)
            assert(icon.path == T.PATH .. "icons" and icon.tint == T.rgb.white[1])
            assert(icon.width == T.metrics.header.icon)
            F.db.settings.accent, F.db.settings.textSize = "violet", "large"
            T.applyPreferences()
            b:select(false)
            assert(icon.path == T.PATH .. "icons" and icon.tint == T.rgb.muted[1])
            F.db.settings.textSize = "normal"
            T.applyPreferences()
            b:select(true)
            assert(icon.path == T.PATH .. "header" and icon.v == 86/128)
            b:GetScript("OnClick")(b)
            assert(pressed)
        """)

    def test_wordmark_switches_both_halves_to_live_text_for_custom_preferences(self):
        runtime(open_ah=False).execute("""
            -- The mock stores SetSize but doesn't expose GetWidth/GetHeight.
            -- Let the window pick its production-size header material.
            local create = CreateFrame
            CreateFrame = function(kind, name, ...)
                local frame = create(kind, name, ...)
                if name == "ForeverFlipWindow" then
                    function frame:GetWidth() return self.width end
                    function frame:GetHeight() return self.height end
                end
                return frame
            end
            fire("AUCTION_HOUSE_SHOW")
            CreateFrame = create
            local F = ForeverFlip
            local W, T = F.UI.win, F.UI.theme
            local parts = {}
            for _, w in ipairs(widgets) do
                if w.parent == W.head and w.kind == "Texture" and w.height == 21 then
                    parts[w.width] = w
                end
            end
            local function check(art)
                assert(parts[117]:IsShown() == art and parts[57]:IsShown() == art)
                assert(W.mark:IsShown() == not art)
                if not art then assert(W.mark:GetText() == T.wordmark()) end
            end
            check(true)
            F.db.settings.accent = "emerald"
            T.applyPreferences()
            check(false)
            local emerald = W.mark:GetText()
            F.db.settings.accent = "violet"
            for _, size in ipairs({"small", "large", "normal"}) do
                F.db.settings.textSize = size
                T.applyPreferences()
                check(size == "normal")
                if size ~= "normal" then assert(W.mark:GetText() ~= emerald) end
            end
            local height = 1080
            GetPhysicalScreenSize = function() return 1920, height end
            UIParent.GetHeight = function() return 960 end
            UIParent.GetEffectiveScale = function() return .8 end
            W.frame.GetEffectiveScale = function() return .8 end
            W.frame:GetScript("OnEvent")(W.frame, "DISPLAY_SIZE_CHANGED")
            check(false)
            height = 960
            W.frame:GetScript("OnEvent")(W.frame, "UI_SCALE_CHANGED")
            check(true)
            W.frame.GetEffectiveScale = function() return .72 end
            W.refreshMark()
            check(false)
            height = 0
            W.refreshMark()
            check(true)
        """)

    def test_one_pixel_rules_follow_physical_height_and_page_scale(self):
        run("""
            local T = ForeverFlip.UI.theme
            local f, scale = CreateFrame("Frame", nil, UIParent), .8
            local height = 1200
            function GetPhysicalScreenSize() return 1920, height end
            function UIParent:GetHeight() return 960 end
            function UIParent:GetEffectiveScale() return .8 end
            function f:GetEffectiveScale() return scale end
            T.edges(f, f, T.rgb.line)
            local edges = f.codexEdge
            assert(math.abs(edges[3].width - .8) < .001)
            scale = .64
            T.refreshEdges()
            assert(math.abs(edges[4].width - 1) < .001)
            height = 600
            T.refreshEdges()
            assert(math.abs(edges[3].width - 2) < .001)
            height = 0
            T.refreshEdges()
            assert(edges[3].width == 1)
        """)

    def test_card_edges_use_child_coordinates_even_after_dragging(self):
        run("""
            local UI = ForeverFlip.UI
            local win, t = UI.win.frame, UI.theme
            local card = CreateFrame("Frame", nil, UI.frame)
            local scale, x, y = .9, 120, 900
            function win:GetEffectiveScale() return .8 end
            function win:GetTop() return y end
            function win:GetLeft() return x end
            function card:GetEffectiveScale() return .8 * scale end
            function card:GetTop() return y / scale - 50 end
            function card:GetLeft() return x / scale + 65 end
            function card:GetBottom() return self:GetTop() - 150 end
            function card:GetRight() return self:GetLeft() + 220 end
            for _, factor in ipairs({.9, 1, 1.1}) do
                scale = factor
                for _, offset in ipairs({0, 115}) do
                    x, y = 120 + offset, 900 - offset
                    t.cardRules(card, card)
                    local pair = rawget(card, "codexRules")
                    assert(pair and math.abs(pair.origin - 50) < .001)
                    assert(math.abs(pair.left - 65) < .001 and pair[1]:IsShown())
                end
            end
        """)

    def test_shifted_tabs_use_the_scalable_art_and_more_keeps_its_arrow(self):
        run("""
            local W, T = ForeverFlip.UI.win, ForeverFlip.UI.theme
            local b = W.headerTab(W.head, "sell", "Sell", function() end, false, true, 336)
            local merchant = W.headerTab(W.head, "codex", "Forever Flip", function() end, true)
            local more = W.more
            for _, on in ipairs({true, false}) do
                b:select(on)
                assert(b.icon.width == T.metrics.header.icon)
                merchant:select(on)
                assert(merchant.icon.width == T.metrics.header.mark)
                more:select(on)
                assert(more.icon.width == 10)
            end
        """)

    def test_sidebar_switches_ink_and_preserves_chip_icons_and_hover(self):
        run("""
            local F, UI = ForeverFlip, ForeverFlip.UI
            local T = UI.theme
            UI.show("deals:all")
            for i, row in ipairs(UI.categories) do
                local icon, hover = row.codexNavIcon, row.highlight
                function icon:SetTexCoord(u, r, v, bottom) self.u, self.v = u, v end
                row.selected:Show()
                assert(icon.width == 22 and icon.u == (4 + 32*((i-1)%3))/1024)
                assert(icon.v == (68 + 32*math.floor((i-1)/3))/512)
                row.selected:Hide()
                assert(icon.v == (4 + 32*math.floor((i-1)/3))/512)
                assert(hover == row.highlight)
            end
            local row = UI.categories[1]
            local icon = row.codexNavIcon
            function icon:SetTexture(path) self.path = path end
            function icon:SetVertexColor(r, g, b) self.tint = r end
            F.db.settings.accent = "emerald"
            T.applyPreferences()
            UI.show("deals:all")
            assert(icon.path == T.PATH .. "icons" and icon.tint == T.rgb.word[1])
            assert(icon.width == T.metrics.nav.icon)
            F.db.settings.accent = "violet"
            T.applyPreferences()
            local ratio = T.pixelRatio
            T.pixelRatio = function() return 1.1 end
            UI.applyUIScale()
            assert(icon.width == T.metrics.nav.icon)
            T.pixelRatio = ratio
            UI.applyUIScale()
            assert(icon.path == T.PATH .. "sidebar" and icon.width == 22)
            UI.menuMaxOffset = 1
            row.selected:Hide()
            assert(icon.path == T.PATH .. "icons" and icon.tint == T.rgb.muted[1])
            assert(UI.menuKids["deals:all"].codexNavIcon.width == T.metrics.chip.icon)
        """)

    def test_tab_icons_follow_the_real_border_and_revert_on_scale_or_palette_changes(self):
        run("""
            local F, UI = ForeverFlip, ForeverFlip.UI
            local T = UI.theme
            UI.show("deals:all")
            local row = UI.chips[1].row
            local icon, rules = row.codexNavIcon, {left=248.29, origin=112, first=137, bottom=171, width=65}
            row.codexRules = rules
            function icon:SetTexture(path) self.path = path end
            function icon:SetTexCoord(u, r, v, b) self.u, self.v = u * 1024, v * 512 end
            function icon:SetPoint(anchor, target, rel, x, y)
                self.anchor, self.target, self.x, self.y = anchor, target, x, y
            end
            T.refreshChipInk()
            assert(icon.width == 18 and icon.path == T.PATH .. "sidebar" and icon.u == 149)
            assert(rules.startCap:IsShown() and rules.endCap:IsShown())
            assert(icon.target == row and icon.anchor == "TOPLEFT" and icon.y == -5)
            local previous = icon.x
            row.codexPaint(false)
            assert(icon.u == 129 and icon.x == previous - 1)
            local old = icon.v
            rules.left = rules.left + 1
            row.codexPaint(false)
            assert(icon.v ~= old and icon.v % 20 == 1 and icon.v <= 481)
            local function fallback()
                T.refreshChipInk()
                assert(icon.path == T.PATH .. "icons" and icon.width == T.metrics.chip.icon)
                assert(icon.anchor == "LEFT" and icon.x == T.metrics.chip.inset + .5)
            end
            F.db.settings.accent = "emerald"
            T.applyPreferences()
            fallback()
            F.db.settings.accent = "violet"
            T.applyPreferences()
            assert(icon.width == 18)
            local ratio = T.pixelRatio
            T.pixelRatio = function() return 1.1 end
            fallback()
            T.pixelRatio = ratio
            T.refreshChipInk()
            assert(icon.width == 18)
            rules.first = 175
            fallback()
            rules.first = 137
            T.refreshChipInk()
            assert(icon.width == 18)
            GetPhysicalScreenSize = function() return 1920, 1080 end
            UIParent.GetHeight = function() return 960 end
            UIParent.GetEffectiveScale = function() return .8 end
            row.GetEffectiveScale = function() return .8 end
            fallback()
            assert(not rules.startCap:IsShown() and not rules.endCap:IsShown())
        """)

    def test_expert_toolbar_icons_follow_real_captions_and_restore_native_states(self):
        lua = runtime(open_ah=False)
        lua.execute("""
            GameFontNormalSmall, GameFontNormal = {}, {}
            enableHooks()
            fire("AUCTION_HOUSE_SHOW")
            local F, UI = ForeverFlip, ForeverFlip.UI
            local T = UI.theme
            UI.show("deals:all")
            local scan, sniper, bulk = UI.scanButton, UI.sniperButton, UI.bulkButton
            local function observe(b, u, gap)
                local icon = b.codexIcon
                b.smallLabel = false
                function b:GetWidth() return self.width end
                function b:GetHeight() return self.labelHeight end
                function icon:SetTexture(path) self.path = path end
                function icon:SetTexCoord(x, r, y, bottom) self.u, self.v = x * 256, y * 128 end
                function icon:SetVertexColor(r, g, b, a) self.r, self.alpha = r, a end
                function icon:SetPoint(side, target, rel, x, y)
                    self.side, self.target, self.rel, self.x = side, target, rel, x
                end
                b:Disable()
                assert(icon.width == 16 and icon.alpha == .42)
                b:Enable()
                assert(icon.path == T.PATH .. "header" and icon.width == 22 and icon.r == 1)
                assert(icon.u == u and icon.v == 68 and icon.target == b:GetFontString())
                assert(icon.side == "RIGHT" and icon.rel == "LEFT" and icon.x == -gap)
                return icon
            end
            scan:SetText("Full scan")
            sniper:SetText("Sniper: OFF")
            bulk:SetText("Check all")
            local search = observe(scan, 132, 6)
            local cross = observe(sniper, 164, 5)
            local check = observe(bulk, 196, 4.5)
            cross.codexSpin = {
                Play = function(self) self.playing = true end,
                Stop = function(self) self.playing = false end,
            }
            sniper:SetText("Sniper: ON")
            assert(cross.path == T.PATH .. "icons" and cross.r == T.rgb.green[1] and cross.codexSpin.playing)
            sniper:SetText("Sniper: OFF")
            assert(cross.path == T.PATH .. "header" and not cross.codexSpin.playing)
            bulk:SetText("Stop")
            assert(check.path == T.PATH .. "icons" and check.width == 16)
            bulk:SetText("Check all")
            assert(check.path == T.PATH .. "header")
            scan:SetText("Stop quick scan")
            assert(search.path == T.PATH .. "icons" and search.x == -8)
            F.Locale.apply("uk")
            scan:SetText(F.Locale.text("Full scan"))
            assert(search.path == T.PATH .. "header" and search.target == scan:GetFontString())
            scan:SetText(F.Locale.text("Stop scan"))
            assert(search.width == 16)
            scan:SetText(F.Locale.text("Full scan"))
            F.db.settings.accent = "emerald"
            T.applyPreferences()
            assert(search.width == 16 and cross.width == 16 and check.width == 16)
            F.db.settings.accent = "violet"
            T.applyPreferences()
            assert(search.width == 22)
            local ratio = T.pixelRatio
            T.pixelRatio = function() return 1.1 end
            T.refreshEdges()
            assert(search.width == 16 and cross.width == 16 and check.width == 16)
            T.pixelRatio = ratio
            T.refreshEdges()
            assert(search.width == 22 and cross.width == 22 and check.width == 22)
            F.db.settings.textSize = "large"
            T.applyPreferences()
            assert(search.width == 16 and cross.width == 16 and check.width == 16)
            F.db.settings.textSize = "normal"
            T.applyPreferences()
            assert(search.width == 22)
            GetPhysicalScreenSize = function() return 1920, 1080 end
            UIParent.GetHeight = function() return 960 end
            UIParent.GetEffectiveScale = function() return .8 end
            scan.GetEffectiveScale = function() return .8 end
            T.refreshEdges()
            assert(search.width == 16)
            local other = CreateFrame("Button", nil, UI.frame)
            T.button(other, "Full scan")
            assert(T.buttonIcon(other, "search").width == 16)
        """)

    def check_cells(self, name, width, height, cells):
        data = (ADDON / "Media" / name).read_bytes()
        self.assertEqual(struct.unpack_from("<HHBB", data, 12), (width, height, 32, 40))
        alpha = bytearray(data[21::4])
        self.assertEqual(len(alpha), width * height)
        for u, v, w, h in cells:
            ink = []
            for y in range(v, v + h):
                start = y * width + u
                ink.extend(alpha[start:start + w])
                alpha[start:start + w] = bytes(w)
            self.assertIn(0, ink)
            self.assertGreater(max(ink), 100)
        self.assertFalse(any(alpha))

    def test_atlas_cells_contain_only_transparent_glyphs_with_clear_gutters(self):
        cells = [(4, 4, 39, 39), (68, 4, 19, 19), (100, 4, 21, 21)]
        for v in (54, 86):
            cells.extend((u, v, 19, 19) for u in (4, 36, 68))
            cells.append((100, v, 24, 24))
        cells.extend([(132, 4, 117, 21), (132, 36, 57, 21)])
        cells.extend((u, 68, 22, 22) for u in (132, 164, 196))
        self.check_cells("Codex-header.tga", 256, 128, cells)
        sidebar = [(u, v, 22, 22) for v in (4, 36, 68, 100) for u in (4, 36, 68)]
        sidebar.extend((129 + col * 20, 1 + row * 20, 18, 18) for col in range(44) for row in range(25))
        self.check_cells("Codex-sidebar.tga", 1024, 512, sidebar)


if __name__ == "__main__":
    unittest.main()
