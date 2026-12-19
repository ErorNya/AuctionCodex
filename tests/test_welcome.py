"""The welcome window: the setup of the first opening, the notes after an update, the clickable deal banner."""
import re
import unittest

from test_addon import ADDON, SETUP, run


class WelcomeTests(unittest.TestCase):
    def test_the_newest_notes_belong_to_this_version(self):
        changes = (ADDON / "Data" / "Changes.lua").read_text(encoding="utf-8")
        util = (ADDON / "Core" / "Util.lua").read_text(encoding="utf-8")
        newest = re.search(r'version = "([^"]+)"', changes).group(1)
        self.assertEqual(newest, re.search(r'F\.version = "([^"]+)"', util).group(1))

    def test_an_update_opens_once_on_whats_new(self):
        run(SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
        fire('AUCTION_HOUSE_CLOSED')
        F.db.seenVersion = '3.4.0'
        fire('AUCTION_HOUSE_SHOW')
        local w = UI.welcomeFrame
        assert(w and w:IsShown() and w.step == 1, 'the notes open after an update')
        local name = F.Util.brand(F.version)
        assert(w.noteLines[1]:GetText():find(name, 1, true), w.noteLines[1]:GetText())
        assert(w.hello.heading:GetText():find(name, 1, true), w.hello.heading:GetText())
        w.skip:Click()
        assert(not w:IsShown() and F.db.seenVersion == F.version)
        fire('AUCTION_HOUSE_CLOSED')
        fire('AUCTION_HOUSE_SHOW')
        assert(not w:IsShown(), 'once')""")

    def test_stable_notes_cover_the_betas_and_stop_at_the_last_seen_version(self):
        run(SETUP + """local F = ForeverFlip
        F.version = '3.6.0'
        F.CHANGES = {{version=F.version}, {version='3.6.0-beta.4'}, {version='3.4.0'}}
        assert(#F.changesSince('3.4.0') == 1)
        assert(#F.changesSince('3.6.0-beta.4') == 1)
        assert(#F.changesSince(F.version) == 0)
        assert(F.changesSince('3.3.0')[2].version == '3.4.0')
        assert(#F.changesSince(nil) == 1)
        F.version = '3.6.0-beta.5'
        F.CHANGES[1].version = F.version
        assert(F.changesSince('3.4.0')[2].version == '3.6.0-beta.4')""")

    def test_setup_steps_apply_presets_limits_and_helpers(self):
        run(SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
        UI.showWelcome()
        local w = UI.welcomeFrame
        w.nextButton:Click()
        w.nextButton:Click()
        assert(w.step == 3)
        for _, card in ipairs(w.presetCards) do
            if card.preset == 'careful' then card:Click() end
        end
        assert(UI.currentPreset() == 'careful')
        w.nextButton:Click()
        w.visit:SetText('250')
        w.visit:GetScript('OnEditFocusLost')(w.visit)
        w.shareChips[1]:Click()
        assert(F.db.settings.spendShare == 0.25)
        w.nextButton:Click()
        local sniper = F.db.settings.sniper
        w.helperCards[1]:Click()
        assert(F.db.settings.sniper == not sniper)
        w.nextButton:Click()
        assert(not w:IsShown() and F.db.settings.spendLimit == 250)""")

    def test_every_preset_explains_its_numbers_and_roi(self):
        run(SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
        UI.showWelcome()
        local shown = {}
        GameTooltip = {SetOwner=function() end, Show=function() end, Hide=function() end,
            SetText=function(_, t) shown[#shown+1]=t end, AddLine=function(_, t) shown[#shown+1]=t end,
            NumLines=function() return 0 end}
        UI.tipShow = function() end
        for _, card in ipairs(UI.welcomeFrame.presetCards) do
            shown = {}
            card:GetScript('OnEnter')(card)
            local body = table.concat(shown, ' ')
            assert(body:find('ROI', 1, true) and body:find('Resale', 1, true) and body:find('To vendor', 1, true), body)
        end""")

    def test_the_deal_banner_opens_its_deal(self):
        run(SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
        UI.showDealNotice('Test', 500, 'i:30')
        assert(UI.dealNotice.key == 'i:30')
        local opened
        UI.openNoticeDeal = function(key) opened = key return true end
        UI.dealNotice:GetScript('OnMouseUp')(UI.dealNotice, 'LeftButton')
        assert(opened == 'i:30' and not UI.dealNotice:IsShown())""")


if __name__ == "__main__":
    unittest.main()
