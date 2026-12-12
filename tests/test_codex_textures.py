"""The theme's pictures: the path in UITheme.lua is the addon's folder, and every picture it names exists."""

import pathlib
import re
import struct
import unittest
from test_addon import run

ADDON = pathlib.Path(__file__).resolve().parent.parent / "AuctionCodex"
THEME = (ADDON / "UI" / "UITheme.lua").read_text(encoding="utf-8")
UI = "\n".join(path.read_text(encoding="utf-8") for path in (ADDON / "UI").glob("*.lua"))


class CodexTextureTests(unittest.TestCase):
    def test_the_path_points_into_the_addon_media_folder(self):
        bs = chr(92) * 2
        self.assertIn(f'local PATH = "Interface{bs}AddOns{bs}AuctionCodex{bs}Media{bs}Codex-"', THEME)

    def test_the_kit_is_its_pictures_and_the_logo(self):
        # The whole look is drawn from these: a cut-corner fill and its outline for cards, the same for
        # windows with the lit corners, a glow line, the icon sheet, and the web model's CSS layers
        # (the window's light, hatch and shadow, the buttons' gradients, a tile's glow).
        pictures = sorted(p.name for p in (ADDON / "Media").glob("*.tga"))
        self.assertEqual(
            pictures,
            [
                "Codex-btn-primary.tga",
                "Codex-btn.tga",
                "Codex-frame-lit.tga",
                "Codex-frame-ring.tga",
                "Codex-frame.tga",
                "Codex-glow.tga",
                "Codex-hatch.tga",
                "Codex-icons.tga",
                "Codex-orb.tga",
                "Codex-ring.tga",
                "Codex-round.tga",
                "Codex-shadow.tga",
                "Codex-tooltip-rule.tga",
                "Codex-window-light.tga",
                "Logo.tga",
            ],
        )
        for name in pictures:
            data = (ADDON / "Media" / name).read_bytes()
            width, height, depth, flags = struct.unpack_from("<HHBB", data, 12)
            self.assertEqual((data[2], depth), (2, 32), name)
            for size in (width, height):
                self.assertGreater(size, 0, name)
                self.assertEqual(size & (size - 1), 0, name)

    def test_every_named_style_or_icon_is_known(self):
        names = set(re.findall(r'(?:\.(?:asset|slice3|slice9|box|scrollPart)|picture)\([^)]*?"([a-z][a-z-]*)"', UI))
        names.update(re.findall(r'iconText\("([a-z-]+)"', UI))
        self.assertTrue(names)
        known = run("""
            local T, out = AuctionCodex.UI.theme, {}
            for k in pairs(T.STYLE) do out[#out + 1] = k end
            for k in pairs(AuctionCodex.UI.ICONS) do out[#out + 1] = k end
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
        local theme = AuctionCodex.UI.theme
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

    def test_shared_tooltip_and_popup_restore_the_game_art_after_use(self):
        run("""
        local theme = AuctionCodex.UI.theme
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

    def test_house_plates_leave_tab_labels_and_money_visible(self):
        run("""
        local theme = AuctionCodex.UI.theme
        local house = CreateFrame("Frame")
        AuctionHouseFrame = house
        house.MoneyFrameBorder = CreateFrame("Frame", nil, house)
        local concealed
        house.MoneyFrameBorder.SetAlpha = function(_, alpha) concealed = alpha == 0 end
        house.MoneyFrameBorder.NineSlice = house.MoneyFrameBorder:CreateTexture()
        house.Tabs = { CreateFrame("Button", nil, house) }
        theme.house()
        assert(not concealed, "a transparent MoneyFrameBorder also hides its child MoneyFrame")
        local tab = house.Tabs[1]
        assert(tab.codexTabPlate.m.parent == tab, "a child frame's background draws over the tab caption")
        """)

    def test_house_balance_is_our_own_string_over_the_game_display(self):
        run("""
        local theme = AuctionCodex.UI.theme
        local U = AuctionCodex.Util
        local house = CreateFrame("Frame")
        AuctionHouseFrame = house
        house.MoneyFrameBorder = CreateFrame("Frame", nil, house)
        local display = CreateFrame("Frame", nil, house.MoneyFrameBorder)
        house.MoneyFrameBorder.MoneyFrame = display
        local alphas = {}
        display.SetAlpha = function(_, alpha) alphas.display = alpha end
        house.MoneyFrameBorder.SetAlpha = function(_, alpha) alphas.border = alpha end
        local wallet = 108290
        GetMoney = function() return wallet end
        theme.house()
        local own = house.codexMoney
        assert(own and own.text, "no balance string of our own")
        assert(own.text:GetText() == U.wallet(108290), tostring(own.text:GetText()))
        assert(alphas.display == 0, "the game's digits still show under ours")
        assert(alphas.border == nil, "the money backing went with them")
        wallet = 5
        own.scripts.OnEvent(own, "PLAYER_MONEY")
        assert(own.text:GetText() == U.wallet(5), tostring(own.text:GetText()))
        local plain = U.coins
        U.coins = false
        assert(U.wallet(108290) == "|cffffd100" .. "10g|r |cffc7c7cf82s|r |cffeda55f90c|r", U.wallet(108290))
        U.coins = plain
        """)

    def test_game_pages_drop_under_the_same_header_as_expert_mode(self):
        run("""
        local theme = AuctionCodex.UI.theme
        local house = CreateFrame("Frame")
        AuctionHouseFrame = house
        house.Tabs = {}
        local function pinned(point, rel, relPoint, x, y)
            local f = CreateFrame("Frame", nil, house)
            f.pts = { { point, rel, relPoint, x, y } }
            f.GetNumPoints = function(self) return #self.pts end
            f.GetPoint = function(self, i) return unpack(self.pts[i]) end
            f.SetPoint = function(self, p, r, rp, px, py)
                for _, old in ipairs(self.pts) do
                    if old[1] == p then old[2], old[3], old[4], old[5] = r, rp, px, py return end
                end
                self.pts[#self.pts + 1] = { p, r, rp, px, py }
            end
            return f
        end
        house.SearchBar = pinned("TOPRIGHT", house, "TOPRIGHT", -12, -29)
        house.ItemSellFrame = pinned("TOP", house, "TOP", 0, -69)
        house.ItemSellFrame.pts[2] = { "BOTTOM", CreateFrame("Frame"), "TOP", 0, 2 }
        house.AuctionsFrame = pinned("TOP", house, "TOP", 0, -42)
        theme.house()
        theme.house()
        assert(select(5, house.SearchBar:GetPoint(1)) == -45, select(5, house.SearchBar:GetPoint(1)))
        assert(select(5, house.ItemSellFrame:GetPoint(1)) == -85)
        assert(select(5, house.ItemSellFrame:GetPoint(2)) == 2, "an anchor to another frame moved")
        assert(select(5, house.AuctionsFrame:GetPoint(1)) == -58)
        """)

    def test_a_house_tab_is_not_styled_as_a_button(self):
        run("""
        enableHooks()
        local theme = AuctionCodex.UI.theme
        local house = CreateFrame("Frame")
        AuctionHouseFrame = house
        local sub = CreateFrame("Frame", nil, house)
        house.AuctionsFrame = sub
        local tab = CreateFrame("Button", nil, sub)
        tab.Left, tab.Middle, tab.Right = tab:CreateTexture(), tab:CreateTexture(), tab:CreateTexture()
        tab.LeftActive, tab.isTopTab = tab:CreateTexture(), true
        local disabledFont
        tab.SetDisabledFontObject = function(self, font) disabledFont = font end
        sub.AuctionsTab = tab
        house.Tabs = {}
        theme.house()
        assert(not rawget(tab, "codexSlice"), "the tab got a button plate and the disabled button's gray caption")
        assert(tab.codexTabPlate, "the tab has no plate of its own")
        tab:SetDisabledFontObject(GameFontHighlightSmall)
        assert(disabledFont == _G.CodexTabOpen, "the game's font for the open tab stayed")
        """)


    def test_the_window_is_the_css_layers_in_order(self):
        # Shadow under the fill, then the hatch, the light, the header's sheen, the outline, the lit
        # corners; the buttons' fills are their gradient pictures, untinted.
        out = run("""
            local T = AuctionCodex.UI.theme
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
