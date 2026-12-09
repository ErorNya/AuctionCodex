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

    def test_every_named_picture_is_a_file(self):
        names = set(re.findall(
            r'"((?:btn-|nav-|field|status|tile|money|window|panel|wordmark|fracture-|control-|'
            r'scroll-|check-|progress|tab-|tooltip|modal|editor|item-rim|chart-|guide-|merchant-)[a-z-]*)"',
            THEME,
        ))
        names.update(re.findall(r'"((?:scroll|control|chart|guide)-[a-z]+)"', UI))
        names.update({"tooltip-rule", "nav-top-sel", "nav-sub-sel"})
        self.assertTrue(names)
        for name in names:
            path = ADDON / "Media" / f"Codex-{name}.tga"
            self.assertTrue(path.is_file(), name)
            data = path.read_bytes()
            width, height, depth, flags = struct.unpack_from("<HHBB", data, 12)
            self.assertEqual((data[2], depth, flags), (2, 32, 0x28), name)
            self.assertEqual(len(data), 18 + width * height * 4, name)
            for size in (width, height):
                self.assertGreater(size, 0, name)
                self.assertEqual(size & (size - 1), 0, name)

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

    def test_house_plates_leave_tab_labels_and_money_visible(self):
        run("""
        local theme = ForeverFlip.UI.theme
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


if __name__ == "__main__":
    unittest.main()
