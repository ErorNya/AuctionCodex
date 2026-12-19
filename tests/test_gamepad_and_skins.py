"""Controller support (our windows in the game's window list, lists and number boxes) and the
ElvUI / EllesmereUI styling of our own widgets."""
import unittest

from test_addon import QUIET_SETUP, SETUP, run, runtime

PAD = """local UI = ForeverFlip.UI
local P = UI.pad
listed, bound = {}, {}
GamepadMode = { FrameControlsManager = {
    FrameShown = function(_, f) listed[f] = true end,
    FrameHidden = function(_, f) listed[f] = nil end } }
InputUtil = { IsGamepadUIEnabled = function() return true end }
SetOverrideBindingClick = function(_, _, key, name) bound[key] = name end
ClearOverrideBindings = function() bound = {} end
P.on = true
"""


class GamepadAndSkinTests(unittest.TestCase):
    def test_a_window_joins_the_game_list_and_leaves_for_combat(self):
        run(SETUP + PAD + """local w = CreateFrame('Frame')
        UI.padWindow(w)
        P.update()
        assert(listed[w])
        P.event('PLAYER_REGEN_DISABLED')
        assert(not listed[w])
        P.update()
        assert(not listed[w])
        P.event('PLAYER_REGEN_ENABLED')
        P.update()
        assert(listed[w])
        w:SmartNavigationCloseHandler()
        P.update()
        assert(not listed[w] and not w:IsShown())""")

    def test_a_number_box_steps_with_the_dpad_and_undoes(self):
        run(SETUP + PAD + """assert(P.stepped('5', 1, 1) == '6' and P.stepped('0', -1, 1) == '0')
        assert(P.stepped('80%', -1, 1) == '79%' and P.stepped('abc', 1, 1) == nil)
        assert(ForeverFlip.Util.parseMoney(P.stepped('2g', 1, 1)) == 20100, P.stepped('2g', 1, 1))
        local box = CreateFrame('EditBox')
        box.SetText = function(self, v) self.text = v end
        box.GetText = function(self) return self.text end
        box.GetScript = function() return nil end
        box:SetText('3')
        UI.padBox(box)
        box:OnSmartNavClick()
        assert(bound.PADDRIGHT == 'ForeverFlipPadMore')
        ForeverFlipPadMore.scripts.OnClick(ForeverFlipPadMore, 'LeftButton', true)
        assert(box:GetText() == '4', box:GetText())
        P.endEdit(true)
        assert(box:GetText() == '3' and next(bound) == nil)""")

    def test_the_dpad_scrolls_a_list_at_its_edge(self):
        run(SETUP + PAD + """UI.refresh = function() end
        local rows = { CreateFrame('Button'), CreateFrame('Button') }
        local list = { rows = rows, offset = 0 }
        assert(P.edge(list, rows[1], 1) == nil)
        assert(P.edge(list, rows[2], 1) == true and list.offset == 1)
        assert(P.edge(list, rows[2], -1) == nil)
        assert(P.edge(list, rows[1], -1) == true and list.offset == 0)
        assert(P.edge(list, rows[1], -1) == nil)""")

    def test_elvui_styles_our_widgets_and_nothing_does_without_it(self):
        run(SETUP + """local UI = ForeverFlip.UI
        local plain = CreateFrame('Button')
        local bg = CreateFrame('Texture')
        UI.skin('window', plain, bg)
        assert(bg:IsShown())
        local done = {}
        local skins = { HandleFrame = function(_, f) done.window = f end,
            HandleButton = function() error('changed in a new version') end }
        ElvUI = { { private = { skins = { blizzard = { enable = true } } },
            GetModule = function() return skins end } }
        UI.skin('window', plain, bg)
        assert(done.window == plain and not bg:IsShown())
        assert(UI.skin('button', plain) == plain)""")


    def test_the_window_builds_whole_when_elvui_styles_its_fields(self):
        # Before: ElvUI's field had no ffField, the hint's paint failed while the auction house window
        # was built, and the Sniper switch, the pages and Settings were never made.
        runtime(open_ah=False).execute(QUIET_SETUP + """
        local skins = { HandleFrame = function() end, HandleButton = function() end,
            HandleEditBox = function() end, HandleCheckBox = function() end, HandleScrollBar = function() end }
        ElvUI = { { private = { skins = { blizzard = { enable = true } } },
            GetModule = function() return skins end } }
        local errors = {}
        local add = F.Log.add
        F.Log.add = function(kind, text, ...) if kind == 'error' then errors[#errors + 1] = text end return add(kind, text, ...) end
        fire('AUCTION_HOUSE_SHOW')
        UI.show('settings'); UI.show('analytics'); UI.show('shop')
        UI.refresh()
        assert(#errors == 0, tostring(errors[1]))
        assert(UI.sniperBox, 'the Sniper switch was made')""")


if __name__ == "__main__":
    unittest.main()
