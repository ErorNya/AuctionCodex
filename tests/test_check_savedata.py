"""tools/check_savedata.py: the rules the real saved data is held to."""

import pathlib
import sys
import tempfile
import unittest

from test_addon import run

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / 'tools'))
import check_savedata  # noqa: E402


def account(language_key):
    folder = tempfile.TemporaryDirectory()
    game = pathlib.Path(folder.name)
    saved = game / 'WTF' / 'Account' / 'ONE' / 'SavedVariables' / 'ForeverFlip.lua'
    saved.parent.mkdir(parents=True)
    (game / 'WTF' / 'Config.wtf').write_text('SET textLocale "enUS"', encoding='utf-8')
    saved.write_text('''ForeverFlipData = { markets = { ["EU-Alliance"] = {
        history = { ["%s"] = { scan = { at = 1000, market = 500 } } },
        last = { at = 1000, stats = {}, deals = { { key = "c:5", mode = "flip", profit = 1 } } },
    } } }''' % language_key, encoding='utf-8')
    return folder, game, saved


class SavedDataCheckTests(unittest.TestCase):
    def broken(self, key):
        folder, game, saved = account(key)
        with folder:
            return check_savedata.check(game, saved)[1]

    def test_check_reads_the_account_and_the_official_pack_without_writing(self):
        folder, game, saved = account('c:6')
        with folder:
            pack = game / 'Interface/AddOns/ForeverFlip_Official/Data.lua'
            pack.parent.mkdir(parents=True)
            pack.write_text('''ForeverFlipShared = {generated=46656, official={["EU-Alliance"]=46656},
                scans={"FF1|EU-Alliance|1000|c:5,2s,2s,5"}}''')
            original = saved.read_bytes()
            self.assertEqual(check_savedata.savedata.active_files(game), [saved])
            notes, errors = check_savedata.check(game, saved)
            self.assertEqual(errors, [], notes)
            self.assertIn('loaded ForeverFlip_Official', notes)
            self.assertTrue(any('EU-Alliance:' in n for n in notes), notes)
            self.assertEqual(original, saved.read_bytes())

    def test_both_price_packs_are_optional_dependencies(self):
        toc = (check_savedata.HERE.parent / 'ForeverFlip' / 'ForeverFlip.toc').read_text(encoding='utf-8')
        deps = next(line for line in toc.splitlines() if line.startswith('## OptionalDeps:'))
        names = [name.strip() for name in deps.split(':', 1)[1].split(',')]
        self.assertLess(names.index('ForeverFlip_Shared'), names.index('ForeverFlip_Official'))

    def test_official_prices_reach_the_saved_realm_even_with_an_older_shared_pack(self):
        for shared in (False, True):
            with self.subTest(shared=shared):
                folder, game, saved = account('c:6')
                with folder:
                    original = saved.read_bytes()
                    addons = game / 'Interface' / 'AddOns'
                    if shared:
                        community = addons / 'ForeverFlip_Shared' / 'Data.lua'
                        community.parent.mkdir(parents=True)
                        community.write_text('ForeverFlipShared = { generated = 1000, scans = {} }', encoding='utf-8')
                    official = addons / 'ForeverFlip_Official' / 'Data.lua'
                    official.parent.mkdir(parents=True)
                    official.write_text("""
                        local s = ForeverFlipShared or {}
                        ForeverFlipShared = s
                        s.generated = s.generated or 46656
                        s.official = { ["EU-Alliance"] = 46656 }
                        s.scans = { 'FF1|EU-Alliance|1000|c:5,2s,2s,5' }
                    """, encoding='utf-8')
                    notes, errors = check_savedata.check(game, saved)
                    self.assertEqual(errors, [], notes)
                    self.assertTrue(any('EU-Alliance: 2 price entries' in n for n in notes), notes)
                    self.assertEqual(original, saved.read_bytes())

    def test_trimmed_deal_recovers_only_the_scanned_market_reference(self):
        run('''
        local F = ForeverFlip
        local s = F.Engine.scope()
        local m = F.Data.market(F.db, s)
        local function saved(id)
            return {key='i:'..id,id=id,kind='item',mode='flip',strategy='median',profit=10,
                    found=now-120,verified=now-10,market=421,exit=999,qty=5}
        end
        local a, b, c = saved(1), saved(2), saved(3)
        b.found = now-10
        local shared = {m=700,at=now-2}
        m.history[b.key] = {shared=shared}
        m.history[c.key] = {scan={at=now-120,market=230,low=97}}
        m.last = {at=now-120,stats={},deals={a,b,c}}
        assert(F.Scan.restore(s))
        local h = assert(m.history[a.key])
        assert(h.scan.market==421 and h.scan.at==now-120 and h.scan.recovered)
        assert(not h.scan.low and not h.units and not h.lots and not h.days and not h.sales)
        assert(not F.Market.marketReference(h,now).current and not F.Market.saleability(h,421,now).known)
        assert(not F.Trade.canBuy(a) and not a.verified and not b.verified)
        assert(m.history[b.key].shared==shared and F.Market.usual(m.history[b.key])==700)
        assert(m.history[b.key].scan.at==now-120)
        assert(m.history[c.key].scan.market==230 and not m.history[c.key].scan.recovered)
        local snap=assert(F.Share.snapshot())
        for _,it in ipairs(snap.items) do assert(it.key ~= a.key and it.key ~= b.key) end
        F.Market.recordFlow(h,{[0]=5,[1]=450},450,now)
        assert(not h.flow and not h.scan.recovered and h.scan.market==450)
        ''')

    def test_trimmed_prices_reject_partial_unread_unrelated_and_quick_entries(self):
        run('''
        local F = ForeverFlip
        local s=F.Engine.scope()
        local m=F.Data.market(F.db,s)
        local function check(patch,partial,at)
            local deal={key='c:50',id=50,kind='commodity',mode='flip',profit=20,market=89,found=now-120}
            for k,v in pairs(patch) do deal[k]=v end
            m.last={at=at or now-120,stats={},deals={deal},unread={[51]=true},partial=partial}
            F.Scan.last=nil
            assert(F.Scan.restore(s))
            assert(not m.history[deal.key],deal.key)
        end
        check({quick=true})
        check({anyEnding=true})
        check({key='c:51',id=51})
        check({id=88})
        check({kind='item'})
        check({found=now-121})
        check({found=now+1})
        check({market=0})
        check({},true)
        check({},false,now-15*86400)
        ''')

    def test_a_deal_without_prices_is_told(self):
        found = self.broken('c:6')
        self.assertTrue(any('c:5' in line for line in found), found)
        self.assertFalse(any('language' in line for line in found), found)

    def test_names_of_another_language_in_the_newest_scan_are_told(self):
        found = self.broken('g:7:меч')
        self.assertTrue(any('language' in line for line in found), found)


if __name__ == '__main__':
    unittest.main()
