"""The theme's pictures: the path in UITheme.lua is the addon's folder, and every picture it names exists."""

import pathlib
import re
import struct
import unittest
from test_addon import run

ADDON = pathlib.Path(__file__).resolve().parent.parent / "ForeverFlip"
THEME = (ADDON / "UI" / "UITheme.lua").read_text(encoding="utf-8")
UI = "\n".join(path.read_text(encoding="utf-8") for path in (ADDON / "UI").glob("*.lua"))


class CodexTextureTests(unittest.TestCase):
    def test_the_path_points_into_the_addon_media_folder(self):
        bs = chr(92) * 2
        self.assertIn(f'local PATH = "Interface{bs}AddOns{bs}ForeverFlip{bs}Media{bs}Codex-"', THEME)

    def test_the_kit_is_its_pictures_and_the_logo(self):
        # The whole look is drawn from these: a cut-corner fill and its outline for cards, the same for
        # windows with the lit corners, a glow line, the icon sheet, and the web model's CSS layers
        # (the window's light, hatch and shadow, the buttons' gradients, a tile's glow), and the house's round dot.
        pictures = sorted(p.name for p in (ADDON / "Media").glob("*.tga"))
        self.assertEqual(
            pictures,
            [
                "Codex-allocation.tga",
                "Codex-btn-primary.tga",
                "Codex-btn.tga",
                "Codex-chip.tga",
                "Codex-clip-ring.tga",
                "Codex-dot.tga",
                "Codex-edge.tga",
                "Codex-emblem.tga",
                "Codex-fade.tga",
                "Codex-frame-lit.tga",
                "Codex-frame-ring.tga",
                "Codex-frame.tga",
                "Codex-glow.tga",
                *["Codex-goods-" + name + ".tga" for name in (
                    "bar", "belt", "cloth", "dust", "glove", "hearth", "herb", "hide",
                    "oil", "ore", "potion", "stone", "sword", "tooth",
                )],
                "Codex-hatch.tga",
                "Codex-header.tga",
                "Codex-icons.tga",
                "Codex-item-ring.tga",
                "Codex-keycap-ring.tga",
                "Codex-keycap.tga",
                "Codex-merchant-light.tga",
                "Codex-orb.tga",
                "Codex-ring.tga",
                "Codex-round.tga",
                "Codex-rules.tga",
                "Codex-scan.tga",
                "Codex-search.tga",
                "Codex-shadow.tga",
                "Codex-sidebar.tga",
                "Codex-sides.tga",
                "Codex-simple-controls.tga",
                "Codex-simple-light.tga",
                "Codex-square-ring.tga",
                "Codex-square.tga",
                "Codex-stroke.tga",
                "Codex-switch.tga",
                "Codex-tab-ring.tga",
                "Codex-tab.tga",
                "Codex-toolbar.tga",
                "Codex-tooltip-rule.tga",
                "Codex-weave-small.tga",
                "Codex-weave.tga",
                "Codex-window-light.tga",
                "Logo.tga",
                "LogoMini.tga",
            ],
        )
        for name in pictures:
            data = (ADDON / "Media" / name).read_bytes()
            width, height, depth, flags = struct.unpack_from("<HHBB", data, 12)
            self.assertEqual((data[2], depth), (2, 32), name)
            for size in (width, height):
                self.assertGreater(size, 0, name)
                self.assertEqual(size & (size - 1), 0, name)

    def test_merchant_background_extends_to_both_edges_and_matches_auction_cards(self):
        data = (ADDON / "Media" / "Codex-merchant-light.tga").read_bytes()
        width, height = struct.unpack_from("<HH", data, 12)
        self.assertEqual((width, height), (1024, 1024))

        def pixel(x, y):
            return struct.unpack_from("4B", data, 18 + 4 * (y * width + x))

        for y in range(4, 564):
            for x in (4, 10, 596, 603):
                b, g, r, a = pixel(x, y)
                self.assertEqual(a, 255)
                self.assertGreaterEqual(min(r, g, b), 16)
        for top, shade in ((576, 24), (656, 28)):
            for x in (4, 291, 292, 579):
                self.assertEqual(pixel(x, top + 32), (shade, shade, shade, 255))

    def test_table_rules_leave_item_centres_clear_at_each_quarter_pixel(self):
        data = (ADDON / "Media" / "Codex-rules.tga").read_bytes()
        width, height = struct.unpack_from("<HH", data, 12)
        self.assertEqual((width, height), (1024, 256))
        def alpha(x, y):
            return data[18 + 4 * (y * width + x) + 3]
        profiles = set()
        for top in range(128, 256, 32):
            profile = tuple(alpha(1007, top + y) for y in range(32))
            profiles.add(profile)
            self.assertLessEqual(max(profile[0], profile[-1]), 8)
            self.assertGreater(min(max(profile[:6]), max(profile[-6:])), 150)
            self.assertEqual(max(alpha(x, top + y) for x in range(1003, 1012) for y in range(12, 21)), 0)
            self.assertEqual(max(alpha(1023, top + y) for y in range(32)), 0)
        self.assertEqual(len(profiles), 4)

    def test_cut_card_has_only_straight_border_strokes(self):
        data = (ADDON / "Media" / "Codex-clip-ring.tga").read_bytes()
        width, height = struct.unpack_from("<HH", data, 12)
        def alpha(x, y):
            return data[18 + 4 * (y * width + x) + 3]
        self.assertEqual(alpha(0, 0), 0)
        self.assertEqual(alpha(width - 1, height - 1), 0)
        self.assertEqual(alpha(4, 4), 0)
        for x, y in ((12, 0), (12, height - 1), (0, 12), (width - 1, 12)):
            self.assertEqual(alpha(x, y), 255)

    def test_every_named_style_or_icon_is_known(self):
        names = set(re.findall(r'(?:\.(?:asset|slice3|slice9|box|scrollPart)|picture)\([^)]*?"([a-z][a-z-]*)"', UI))
        names.update(re.findall(r'iconText\("([a-z-]+)"', UI))
        self.assertTrue(names)
        known = run("""
            local T, out = ForeverFlip.UI.theme, {}
            for k in pairs(T.STYLE) do out[#out + 1] = k end
            for k in pairs(ForeverFlip.UI.ICONS) do out[#out + 1] = k end
            return table.concat(out, " ")
        """).split()
        aliases = set(re.findall(r'\["([a-z-]+)"\] = "[a-z-]+"', THEME))
        for name in (n for n in names if not n.endswith("-")):
            plain = name[5:] if name.startswith("icon-") else name
            self.assertTrue(
                plain in known or plain in aliases or plain.startswith("fracture") or plain in ("progress", "round", "ring", "glow"),
                name,
            )

    def test_the_copy_of_the_game_font_is_kept_although_set_font_returns_nothing(self):
        # The client's SetFont has no result; a check of it once made every text Arial Narrow.
        run("""
        local fonts = {}
        CreateFont = function(name)
            local f = { name = name }
            function f:SetFont(file, size, flags) self.file, self.size = file, size end
            function f:GetFont() return self.file, self.size, "" end
            function f:SetTextColor(r, g, b) self.color = { r, g, b } end
            function f:CopyFontObject(base) self.file, self.size = base:GetFont() end
            _G[name] = f
            fonts[name] = f
            return f
        end
        local function gameFont(size)
            return { GetFont = function() return "Fonts\\\\FRIZQT__.TTF", size, "" end }
        end
        GameFontDisableLarge, GameFontHighlight, GameFontNormalSmall = gameFont(16), gameFont(12), gameFont(10)
        CodexOffLarge, CodexTestFace, CodexGoldSmall = nil, nil, nil
        local theme = ForeverFlip.UI.theme
        local name = theme.fontName("GameFontDisableLarge")
        assert(name == "CodexOffLarge", tostring(name))
        local f = fonts[name]
        -- An English client gets the addon's Inter in the game font's size.
        assert(f.file == theme.INTER and f.size == 16, "Inter in the game's size: " .. tostring(f.file))
        assert(f.color, "in the theme's colour")
        local sized = theme.face("CodexTestFace", 13, { 1, 1, 1 })
        assert(sized == fonts.CodexTestFace and sized.size == 13 and sized.file == theme.INTER)
        -- A client whose letters Inter lacks keeps the game's face.
        local locale = GetLocale
        GetLocale = function() return "zhCN" end
        CodexTestFace = nil
        local native = theme.face("CodexTestFace", 13, { 1, 1, 1 })
        GetLocale = locale
        assert(native.file == "Fonts\\\\FRIZQT__.TTF", tostring(native.file))
        -- Asked again, the copy is left as it is: setting it again made the game redraw every string
        -- in that font and give hidden text its alpha back.
        local calls = 0
        local setFont = f.SetFont
        f.SetFont = function(self, ...) calls = calls + 1 return setFont(self, ...) end
        theme.fontName("GameFontDisableLarge")
        assert(calls == 0, "the font was set again " .. calls .. " times")
        CreateFont = function() error("no fonts in this client") end
        assert(theme.fontName("GameFontNormalSmall") == "GameFontNormalSmall", "without a copy the game's font")
        """)

    def test_text_tooltips_never_inherit_an_item_or_an_empty_rim(self):
        run("""
        local UI = ForeverFlip.UI
        local tip = CreateFrame("GameTooltip")
        tip.HookScript = tip.SetScript
        local reads = 0
        function tip:GetItem() reads=reads+1; return "Item", "item:71" end
        UI.tipShow(tip)
        assert(reads==0 and not rawget(tip,"codexIcon"))
        UI.tipShow(tip, true)
        assert(tip.codexIcon:IsShown() and tip.codexIconRim:IsShown())
        -- No OnHide or OnTooltipCleared when a new owner takes over.
        UI.tipShow(tip)
        assert(reads==1 and not tip.codexIcon:IsShown() and not tip.codexIconRim:IsShown())
        UI.tipShow(tip, true)
        assert(tip.codexIcon:IsShown())
        function tip:GetItem() error("restricted") end
        UI.tipShow(tip, true)
        assert(not tip.codexIcon:IsShown() and not tip.codexIconRim:IsShown())
        """)

    def test_shared_tooltip_and_popup_restore_the_game_art_after_use(self):
        run("""
        local theme = ForeverFlip.UI.theme
        local function native(frame, key, initial)
            local region = frame:CreateTexture()
            region.GetAlpha = function(self) return self.alpha end
            region.SetAlpha = function(self, alpha) self.alpha = alpha end
            region:SetAlpha(initial)
            frame[key] = region
            return region
        end
        local tip = CreateFrame("GameTooltip")
        tip.HookScript = tip.SetScript
        local border = native(tip, "NineSlice", 0.7)
        theme.tooltip(tip)
        assert(border:GetAlpha() == 0 and tip.codexSurface.art.mid:IsShown())
        theme.tooltip(tip)  -- a refresh may redraw the same item
        tip.scripts.OnTooltipCleared(tip)
        assert(border:GetAlpha() == 0.7 and not tip.codexSurface.art.mid:IsShown())
        theme.tooltip(tip)
        tip.scripts.OnHide(tip)
        assert(border:GetAlpha() == 0.7 and not tip.codexSurface.art.mid:IsShown())
        local dialog, button = CreateFrame("Frame"), CreateFrame("Button")
        dialog.HookScript, button.HookScript = dialog.SetScript, button.SetScript
        dialog.Buttons = { button }
        local background = native(dialog, "BG", 0.9)
        local plate = native(button, "normal", 0.8)
        button.GetNormalTexture = function() return plate end
        theme.popup(dialog, true)
        local style = dialog.codexSurface.buttons[button]
        assert(background:GetAlpha() == 0 and plate:GetAlpha() == 0)
        assert(style.plate.name == "btn-red" and style.plate.m:IsShown())
        dialog.scripts.OnHide(dialog)
        assert(background:GetAlpha() == 0.9 and plate:GetAlpha() == 0.8 and not style.plate.m:IsShown())
        theme.popup(dialog, false)
        assert(style.plate.name == "btn-blue" and style.plate.m:IsShown())
        """)

    def test_native_auction_house_keeps_its_art_money_and_layout_after_reset(self):
        run("""
        local F, UI, house = ForeverFlip, ForeverFlip.UI, AuctionHouseFrame
        UI.auctionHouseClosed()
        F.db.introSeen = nil
        local money = CreateFrame("Frame", nil, house)
        local chrome = house:CreateTexture()
        house.MoneyFrameBorder = {MoneyFrame = money}
        house.NineSlice = chrome
        local alpha, scale, strata = .92, .85, "MEDIUM"
        local points = {{"TOPLEFT", UIParent, "TOPLEFT", 44, -80}}
        local width, height = 910, 550
        function house:SetAlpha(v) alpha=v end
        function house:SetScale(v) scale=v end
        function house:GetAlpha() return alpha end
        function house:GetScale() return scale end
        function house:SetFrameStrata(v) strata=v end
        function house:GetFrameStrata() return strata end
        function house:GetNumPoints() return #points end
        function house:GetPoint(i) return unpack(points[i]) end
        function house:ClearAllPoints() points={} end
        function house:SetPoint(...) points[#points+1]={...} end
        function house:GetWidth() return width end
        function house:GetHeight() return height end
        function house:SetSize(w,h) width,height=w,h end
        local styled
        local function changed() styled=true end
        money.SetAlpha,chrome.Hide,chrome.SetAlpha = changed,changed,changed
        house.SearchBar = {ClearAllPoints = changed, SetPoint = changed}
        local tab = house.Tabs[1]
        tab.SetDisabledFontObject, tab.SetPoint = changed, changed
        fire("AUCTION_HOUSE_SHOW")
        assert(not UI.win.frame:IsShown() and UI.win.veiled and UI.welcomeFrame:IsShown())
        assert(UI.win.view=="codex" and alpha==0 and scale==.85, 'the game frame stays hidden behind the setup')
        assert(#points==1 and points[1][1]=="TOPLEFT" and points[1][2]==UIParent
            and points[1][3]=="TOPRIGHT" and points[1][4] > 0)
        assert(not rawget(house,"codexBg") and not rawget(house,"codexMoney") and not styled)
        assert(not rawget(tab,"codexTabPlate") and not rawget(tab,"codexUp"))
        UI.welcomeFrame.close:Click()
        assert(UI.frame:IsShown() and UI.win.frame:IsShown() and not UI.welcomeFrame:IsShown())
        assert(UI.summary:GetText():find("Not scanned") and UI.summary:GetText():find("Auctions: 0"))
        assert(UI.sniperDot:IsShown() and UI.summaryRows[1]:IsShown() and UI.summaryValues[2]:IsShown())
        fire("AUCTION_HOUSE_CLOSED")
        assert(not styled and alpha == .92 and scale == .85 and strata == "MEDIUM")
        assert(#points==1 and points[1][4]==44 and points[1][5]==-80 and width==910 and height==550)
        """)

    def test_the_wallet_keeps_all_three_denominations_in_letter_mode(self):
        run("""
        local U=ForeverFlip.Util
        U.coins=false
        assert(U.wallet(108290)=="|cffffd10010g|r |cffc7c7cf82s|r |cffeda55f90c|r")
        """)

    def test_reapplying_a_card_preserves_both_slices(self):
        run("""
            local T = ForeverFlip.UI.theme
            local f = CreateFrame("Frame")
            T.panel(f, T.rgb.panel, T.rgb.line)
            local bg, edge = f.codexBg, f.codexEdge[1]
            for _, region in ipairs({bg, edge}) do
                function region:SetAlpha(a) self.alpha = a end
                function region:GetAlpha() return self.alpha end
            end
            T.bare(f)
            assert(bg:GetAlpha() == 0 and edge:GetAlpha() == 0)
            T.panel(f)
            assert(f.codexBg == bg and f.codexEdge[1] == edge and #f.codexEdge == 1)
            assert(bg:GetAlpha() == 1 and edge:GetAlpha() == 1)
            T.panel(f, T.rgb.panel2, false)
            assert(not edge:IsShown())
            T.panel(f)
            assert(edge:IsShown())
        """)

    def test_card_edges_follow_reflow_and_restore_after_missing_anchors(self):
        run("""
            local UI = ForeverFlip.UI
            local win = UI.win.frame
            local x, y, width = 248, 150, 913
            win.GetLeft = function() return 20 end
            win.GetTop = function() return 900 end
            local card = CreateFrame("Frame")
            card.GetTop = function() return 900 - y end
            card.GetBottom = function() return 306 end
            card.GetLeft = function() return 20 + x end
            card.GetRight = function() return 20 + x + width end
            local function draw(full)
                UI.theme.cardRules(card, card, true, nil, nil, full)
                local visible = 0
                for _, t in pairs(card.codexRules) do
                    if type(t) == "table" and t:IsShown() then visible = visible + 1 end
                end
                return visible
            end
            assert(draw(false) == 4)
            local first = card.codexRules[1]
            assert(draw(true) == 3)
            width = 700
            assert(draw(false) == 3)
            y = -5
            assert(draw(false) == 0)
            x, y, width = 248, 150, 913
            assert(draw(false) == 4 and card.codexRules[1] == first)
            UI.theme.houseRules(card, card, 299, 133, 1417, 841, true)
            assert(not first:IsShown())
        """)

    def test_tab_edges_and_counts_follow_selection_geometry_and_palette(self):
        run("""
            local F = ForeverFlip
            local UI, T = F.UI, F.UI.theme
            UI.show("advisor")
            assert(UI.advisorView == "plan" and F.db.ui.section == "advisor:plan")
            local chip = UI.chips[1]
            assert(chip.on)
            local row, win = chip.row, UI.win.frame
            local height = 28
            win.GetLeft = function() return 20 end
            win.GetTop = function() return 900 end
            row.GetTop = function() return 788 end
            row.GetBottom = function() return 788 - height end
            row.GetLeft = function() return 268 end
            row.GetRight = function() return 368 end
            T.cardRules(row, row, false, 34)
            T.chipCount(row, 12)
            local count, edges = row.codexBadge.text, row.codexRules
            function count:SetTextColor(r, g, b) self.color = {r, g, b} end
            row.codexPaint(false)
            assert(edges.startCap:IsShown() and edges.endCap:IsShown())
            function edges.startCap:SetTexCoord(u, r, v, b) self.region = {u, r, v, b} end
            function edges.endCap:SetTexCoord(u, r, v, b) self.region = {u, r, v, b} end
            row.codexPaint(false)
            local function checkSlot(region, boundary, kind)
                local slot = (boundary - 303) * 3 + kind
                assert(region[1] * 1024 == 1 + (slot % 113) * 9)
                assert(region[3] * 1024 == 1 + math.floor(slot / 113) * 34)
                assert((region[2] - region[1]) * 1024 == 7 and (region[4] - region[3]) * 1024 == 32)
            end
            checkSlot(edges.startCap.region, 303, 0)
            checkSlot(edges.endCap.region, 425, 1)
            assert(count.color and count.color[1] == T.rgb.dim[1])
            row.codexPaint(true)
            checkSlot(edges.startCap.region, 303, 2)
            row.GetRight = function() return 20 + 1417 * 1180 / 1440 end
            T.cardRules(row, row, false, 34)
            row.codexPaint(true)
            checkSlot(edges.endCap.region, 1417, 1)
            row.GetRight = function() return 1200 end
            T.cardRules(row, row, false, 34)
            row.codexPaint(true)
            assert(not edges.startCap:IsShown() and not edges.endCap:IsShown() and row.codexBar:IsShown())
            row.GetRight = function() return 368 end
            T.cardRules(row, row, false, 34)
            F.db.settings.accent = "emerald"
            T.applyPreferences()
            assert(not edges.startCap:IsShown() and not edges.endCap:IsShown())
            assert(row.codexBar:IsShown() and count.color[1] == T.rgb.word[1])
            F.db.settings.accent = "violet"
            T.applyPreferences()
            assert(edges.startCap:IsShown() and not row.codexBar:IsShown())
            assert(count.color[1] == T.rgb.word[1])
            height = 36
            T.cardRules(row, row, false, 34)
            row.codexPaint(true)
            assert(not edges.startCap:IsShown() and row.codexBar:IsShown())
        """)

    def test_toolbar_slices_follow_state_size_and_accent(self):
        run("""
            local UI = ForeverFlip.UI
            local T, b = UI.theme, UI.scanButton
            local w, h = 194, 36
            b.GetWidth = function() return w end
            b.GetHeight = function() return h end
            local s = b.codexSlice
            s:show(true)
            assert(s.art:IsShown() and not s.m:IsShown() and not s.ring:IsShown())
            s:set("btn-blue-off")
            assert(not s.art:IsShown() and s.m:IsShown())
            s:set("btn-blue")
            w = 190
            s:show(true)
            assert(not s.art:IsShown() and s.m:IsShown() and s.ring:IsShown())
            w = 194
            ForeverFlip.db.settings.accent = "emerald"
            T.applyPreferences()
            assert(not s.art:IsShown() and s.m:IsShown() and s.ring:IsShown())
            ForeverFlip.db.settings.accent = "violet"
            T.applyPreferences()
            assert(s.art:IsShown() and not s.ring:IsShown())
            s:show(false)
            assert(not s.art:IsShown() and not s.m:IsShown() and not s.ring:IsShown())
        """)

    def test_empty_check_all_keeps_its_bevel_but_is_disabled(self):
        run("""
            local b = ForeverFlip.UI.bulkButton
            b.GetWidth = function() return 131 end
            b.GetHeight = function() return 36 end
            b:SetEnabled(false)
            local s = b.codexSlice
            s:set("btn-off")
            s:show(true)
            assert(not b:IsEnabled() and s.art:IsShown() and not s.m:IsShown())
            s:set("btn-warn")
            assert(not s.art:IsShown() and s.ring:IsShown())
            s:set("btn-gray")
            assert(s.art:IsShown())
        """)

    def test_chart_tab_material_tracks_the_card_and_keeps_translated_widths(self):
        run("""
            local UI = ForeverFlip.UI
            local T, card = UI.theme, UI.dealInsight.frame
            local b, width = UI.dealInsight.tabs[1], 93.712
            b.GetWidth = function() return width end
            b.GetHeight = function() return 18.45 end
            local s = T.box(b, "BACKGROUND", 0, "chart-on")
            local function draw(span)
                card.codexRules = { origin = 604, width = span }
                T.chartButton(b, s, 1, card)
                s:show(true)
            end
            draw(633)
            assert(s.art:IsShown() and not s.ring:IsShown() and not s.gutter)
            local art = s.art
            draw(629.72)
            assert(s.art == art and s.gutter and art:IsShown())
            draw(600)
            assert(not art:IsShown() and s.ring:IsShown())
            width = 128
            draw(633)
            assert(not art:IsShown() and s.ring:IsShown())
            width = 93.712
            ForeverFlip.db.settings.accent = "emerald"
            T.applyPreferences()
            assert(not art:IsShown() and s.m:IsShown() and s.ring:IsShown())
            ForeverFlip.db.settings.accent = "violet"
            T.applyPreferences()
            assert(art:IsShown() and not s.ring:IsShown())
            s:show(false)
            assert(not art:IsShown() and not s.m:IsShown() and not s.ring:IsShown())
        """)

    def test_settings_switches_follow_the_live_check_and_accent(self):
        sheet = (ADDON / "Media" / "Codex-switch.tga").read_bytes()
        self.assertEqual(struct.unpack_from("<HH", sheet, 12), (512, 512))
        run("""
            local F, UI = ForeverFlip, ForeverFlip.UI
            UI.show("settings")
            local check = UI.strategySwitches.allFlip
            local art = check.codexSwitch.texture
            local x, y
            art.SetTexCoord = function(_, left, right, top, bottom)
                assert((right - left) * 512 == 44 and (bottom - top) * 512 == 26)
                x, y = left * 512, top * 512
            end
            check:SetChecked(false)
            local off, row = x, y
            assert(off == 10 and row == 35)
            assert(art:IsShown() and not check:GetChecked())
            check:SetChecked(true)
            assert(art:IsShown() and x == off + 64 and y == row and check:GetChecked())
            F.db.settings.accent = "emerald"
            UI.theme.applyPreferences()
            check:SetChecked(false)
            assert(not art:IsShown() and not check:GetChecked())
            F.db.settings.accent = "violet"
            UI.theme.applyPreferences()
            assert(art:IsShown() and x == off and y == row and not check:GetChecked())
            local limits = UI.menuKids["settings:safety"]
            assert(limits:IsVisible() and limits:IsEnabled())
            limits:Click()
            assert(UI.settingFrames.safety:IsVisible() and UI.settingsBar:IsVisible())
            assert(UI.saveButton.codexSlice.on)
            UI.show("settings:data")
            assert(UI.resetDataButton.codexSlice.on and UI.resetSettingsButton.codexSlice.on)
        """)

    def test_settings_shortcuts_use_the_keycap_fallback_when_resized(self):
        run("""
            local UI = ForeverFlip.UI
            local T, keys = UI.theme, {}
            local original = T.box
            T.box = function(owner, layer, sub, style, ...)
                local surface = original(owner, layer, sub, style, ...)
                if style == "keycap" then keys[#keys + 1] = {owner, surface} end
                return surface
            end
            UI.createKeySettings(CreateFrame("Frame", nil, UI.frame))
            T.box = original
            local count = 0
            for _, pair in ipairs(keys) do
                local frame, surface = pair[1], pair[2]
                if surface.art then
                    count = count + 1
                    local width = 74
                    frame.GetWidth = function() return width end
                    frame.GetHeight = function() return 21 end
                    surface:show(true)
                    assert(surface.art:IsShown() and not surface.m:IsShown())
                    width = 100
                    surface:show(true)
                    assert(not surface.art:IsShown() and surface.m:IsShown() and surface.ring:IsShown())
                end
            end
            assert(count == 5)
        """)

    def test_the_window_is_the_css_layers_in_order(self):
        # Shadow under the fill, then the hatch, the light, the header's sheen, the outline, the lit
        # corners; the buttons' fills are their gradient pictures, untinted.
        out = run("""
            local T = ForeverFlip.UI.theme
            local f = CreateFrame("Frame")
            local create = f.CreateTexture
            f.CreateTexture = function(self, name, layer, inherits, sub)
                local t = create(self)
                t.sub = sub
                t.SetTexture = function(tex, file) tex.file = file end
                return t
            end
            local w = T.box(f, "BACKGROUND", -8, "window")
            local b = T.box(f, "BACKGROUND", 0, "btn-gray")
            local order = {}
            for _, k in ipairs({ "shadow", "m", "hatch", "light", "sheen", "ring", "lit" }) do
                order[#order + 1] = tostring(w[k].sub)
            end
            return table.concat(order, " ") .. "|" .. tostring(w.light.file) .. "|" .. tostring(b.m.file)
        """)
        subs, light, button = out.split("|")
        numbers = [int(n) for n in subs.split()]
        self.assertEqual(numbers, sorted(numbers), subs)
        self.assertEqual(len(set(numbers)), len(numbers), subs)
        self.assertTrue(light.endswith("Codex-window-light"), light)
        self.assertTrue(button.endswith("Codex-btn"), button)


if __name__ == "__main__":
    unittest.main()
