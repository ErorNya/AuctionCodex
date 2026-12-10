"""The rename from ForeverFlip to Auction Codex: the saved data and the old API name come over.
The Sync helper's side of the rename is tested in the Sync repository (test_sync_rename.py)."""

import unittest

import lupa.lua51 as lupa

from test_addon import HERE, toc_files

STUB = (HERE.parent / 'ForeverFlip' / 'ForeverFlip.toc').read_text(encoding='utf-8')


def loaded(before):
    """The addon after ADDON_LOADED, with `before` run first (the saved variables the game read)."""
    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    lua.execute((HERE / 'mock.lua').read_text(encoding='utf-8'))
    for path in toc_files():
        lua.execute(path.read_text(encoding='utf-8'))
    lua.execute(before)
    lua.execute("fire('ADDON_LOADED','AuctionCodex')")
    return lua


class SavedDataTests(unittest.TestCase):
    def test_the_old_saved_data_is_taken_over_once(self):
        lua = loaded("ForeverFlipData={kept='old'};ForeverFlipRaw={format=1,scans={}}")
        lua.execute('''assert(AuctionCodex.db.kept=='old' and AuctionCodexData==AuctionCodex.db)
        assert(AuctionCodexRaw and AuctionCodexRaw.format==1)
        assert(ForeverFlipData==nil and ForeverFlipRaw==nil, 'the old file keeps no second copy')''')

    def test_data_under_the_new_name_wins(self):
        lua = loaded("AuctionCodexData={kept='new'};ForeverFlipData={kept='old'}")
        lua.execute('''assert(AuctionCodex.db.kept=='new')
        assert(ForeverFlipData.kept=='old', 'left alone')''')

    def test_the_old_folder_only_names_the_old_saved_variables(self):
        self.assertIn('## SavedVariables: ForeverFlipData, ForeverFlipRaw', STUB)
        self.assertFalse([line for line in STUB.splitlines() if line.strip() and not line.startswith('#')])
        toc = (HERE.parent / 'AuctionCodex' / 'AuctionCodex.toc').read_text(encoding='utf-8')
        self.assertRegex(toc, r'## OptionalDeps: ForeverFlip,')  # loaded first, so its data is there

    def test_other_addons_keep_the_old_api_name(self):
        loaded('').execute('assert(ForeverFlipAPI==AuctionCodexAPI)')


if __name__ == '__main__':
    unittest.main()
