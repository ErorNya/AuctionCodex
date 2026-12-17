"""Forever Flip is the only name the addon has had in a release. Auction Codex was a local working name
that never shipped: nothing loads, migrates or answers to it."""

import re
import unittest

from test_addon import HERE, run

ROOT = HERE.parent
# The GitHub repositories and the site keep their deployed slugs; those URLs are not names.
OLD = re.compile(r'(?i)auction[\s_-]*codex|\bacx\b')


def without_urls(text):
    return re.sub(r'https?://[^\s)"\']+|ErorNya/AuctionCodex[\w-]*', '', text)


class NameTests(unittest.TestCase):
    def test_no_old_name_in_the_addon_its_docs_or_tools(self):
        paths = [*sorted((ROOT / 'ForeverFlip').rglob('*.lua')), ROOT / 'ForeverFlip' / 'ForeverFlip.toc',
                 ROOT / 'README.md', ROOT / 'CHANGELOG.md', ROOT / 'NOTICE.md', ROOT / '.luarc.json',
                 *sorted((ROOT / 'docs').glob('*.md')), *sorted((ROOT / 'tools').glob('*.py')),
                 *sorted((ROOT / '.github' / 'workflows').glob('*.yml'))]
        # .luarc.json is git-ignored, so a fresh checkout such as CI has none to read.
        paths = [path for path in paths if path.name != '.luarc.json' or path.exists()]
        for path in paths:
            with self.subTest(path=path.relative_to(ROOT).as_posix()):
                self.assertIsNone(OLD.search(without_urls(path.read_text(encoding='utf-8'))))
        self.assertFalse((ROOT / 'AuctionCodex').exists())

    def test_only_the_current_commands_and_api(self):
        run('''assert(SLASH_FOREVERFLIP1=='/ff' and SLASH_FOREVERFLIP2=='/foreverflip')
        assert(SLASH_FOREVERFLIP3==nil and AuctionCodexAPI==nil and ForeverFlipAPI)
        assert(ForeverFlip.Engine.adoptOldName==nil)''')

    def test_the_menu_entry_shows_the_brand_and_icon(self):
        toc = (ROOT / 'ForeverFlip' / 'ForeverFlip.toc').read_text(encoding='utf-8')
        fields = dict(line[3:].split(': ', 1) for line in toc.splitlines() if line.startswith('## '))
        self.assertEqual(fields['Title'], 'Forever Flip')
        self.assertEqual(fields['IconTexture'], r'Interface\AddOns\ForeverFlip\Media\Logo')
        self.assertIn('Forever Flip', fields['Author'])
        self.assertEqual(fields['SavedVariables'], 'ForeverFlipData, ForeverFlipRaw')


if __name__ == '__main__':
    unittest.main()
