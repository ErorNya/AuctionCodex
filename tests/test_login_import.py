"""The shared scans are merged a slice a frame at login: all at once they froze the game."""

import unittest

from test_addon import run

BASE = '''local F=ForeverFlip;local R,S=F.Raw,F.Share
local scope=F.Engine.scope()
local function scan(at)
    local items={}
    for id=1,50 do items[#items+1]='c:'..id..','..S.enc(100+id)..','..S.enc(90+id)..',5' end
    return 'FF1|'..scope..'|'..S.enc(at)..'|'..table.concat(items,';')
end
ForeverFlipShared={ generated=now, scans={ scan(now-600), scan(now-300) } }
F.db.settings.shareReceive=true
debugprofilestop=nil
R.RECORDS=10
local history=F.Data.market(F.db,scope).history
'''


class LoginImportTests(unittest.TestCase):
    def test_it_takes_many_frames_and_merges_everything(self):
        run(BASE + '''R.startImport()
        R.step()
        assert(R.job and not R.community,'one frame does not finish it')
        local frames=1
        while R.job do R.step();frames=frames+1;assert(frames<500) end
        assert(frames>10,frames)
        assert(R.community.merged==2 and history['c:50'] and history['c:50'].shared,R.community.merged)''')

    def test_a_logout_in_the_middle_leaves_the_scan_to_the_next_login(self):
        run(BASE + '''R.startImport()
        while not R.merging do R.step() end
        local ident=R.merging.snap.scope..'@'..R.merging.snap.at
        assert(F.db.sharedSeen[ident])
        R.stopImport()
        assert(not F.db.sharedSeen[ident] and not R.job)
        assert(R.importCommunity()==2,'taken whole next time')''')

    def test_a_failed_frame_does_not_mark_an_unfinished_import_as_complete(self):
        run(BASE + '''R.startImport()
        while not R.merging do R.step() end
        local ident = R.merging.snap.scope..'@'..R.merging.snap.at
        local resume = S.mergeSome
        S.mergeSome = function() error("interrupted import") end
        assert(not pcall(R.step))
        S.mergeSome = resume
        assert(not R.job and not R.merging and not F.db.sharedSeen[ident])
        assert(R.importCommunity()==2 and history['c:50'].shared)''')

    def test_gear_named_in_another_language_is_not_stored(self):
        run(BASE + '''ForeverFlipShared.scans={ 'FF1|'..scope..'|'..S.enc(now-300)..'|'
            ..'g:7:iron sword,'..S.enc(100)..','..S.enc(90)..',1;g:7:8888819],'
            ..S.enc(100)..','..S.enc(90)..',1' }
        R.importCommunity()
        assert(history['g:7:iron sword'],'this client reads it')
        assert(not history['g:7:8888819]'],'a Russian name on an English client')''')


if __name__ == '__main__':
    unittest.main()
