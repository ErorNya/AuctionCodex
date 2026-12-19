"""Release notes select the requested beta; the archive contains the current addon."""

import contextlib
import importlib.util
import io
import os
import pathlib
import tempfile
import unittest
import zipfile
from unittest.mock import patch

ROOT = pathlib.Path(__file__).resolve().parent.parent


def tool(name):
    spec = importlib.util.spec_from_file_location(name, ROOT / 'tools' / (name + '.py'))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class ReleaseNotesTests(unittest.TestCase):
    def test_exact_beta_section_precedes_base_version(self):
        notes = tool('release_notes')
        text = '# Changelog\n\n## [Unreleased]\nfuture\n\n## [1.2.0-beta.4] - 2026-11-12\n\n### Fixed\n\n- New scheduler.\n\n## [1.2.0]\nold notes\n'
        result = notes.render(text, '1.2.0-beta.4', 'ErorNya/ForeverFlip')
        self.assertIn('New scheduler.', result)
        self.assertNotIn('old notes', result)
        self.assertNotIn('future', result)
        self.assertIn('/blob/v1.2.0-beta.4/docs/testing.md', result)

    def test_guide_links_point_at_the_same_tag_from_the_release_page(self):
        body = tool('release_notes').render(
            '## [3.6.0-beta.1]\n[Calibration](docs/how-it-works.md#sales)\n', '3.6.0-beta.1', 'owner/repo')
        self.assertIn('[Calibration](https://github.com/owner/repo/blob/v3.6.0-beta.1/docs/how-it-works.md#sales)', body)

    def test_legacy_beta_can_fall_back_to_base_section(self):
        notes = tool('release_notes')
        result = notes.render('## [1.2.0]\n\n- Base notes.\n', '1.2.0-beta.2', 'owner/repo')
        self.assertIn('Base notes.', result)
        self.assertIn('Beta for testing', result)

    def test_unknown_or_empty_release_fails_instead_of_publishing_blank_notes(self):
        notes = tool('release_notes')
        for text in ('## [1.1.0]\nold\n', '## [1.2.0-beta.4]\n\n## [1.2.0]\nold\n'):
            with self.subTest(text=text), self.assertRaises(ValueError):
                notes.render(text, '1.2.0-beta.4', 'owner/repo')

    def test_stable_notes_omit_beta_warning_and_reference_definitions(self):
        result = tool('release_notes').render(
            '## [1.2.0]\n\n- Stable.\n\n[1.2.0]: https://example.test/release\n', '1.2.0', 'owner/repo')
        self.assertEqual(result, '- Stable.\n')


class ReleasePreviewTests(unittest.TestCase):
    VERSION = "3.6.0-beta.1"
    TEXT = "## [Unreleased]\n\n- Preview.\n\n## [3.5.0-beta.1] - 2026-12-09\n\n- Old.\n"

    def setUp(self):
        self.tool = tool("preview_release")
        self.card = (ROOT / ".github/announcements" / f"{self.VERSION}.md").read_text(encoding="utf-8")

    def test_preview_stamps_in_memory_and_supports_the_dated_version(self):
        before = (ROOT / "CHANGELOG.md").read_bytes()
        stamped = self.tool.devflow.stamp_changelog(self.TEXT, self.VERSION, "3.5.0-beta.1", "2026-12-16")
        with patch.object(self.tool.discord, "send", side_effect=AssertionError), \
                patch.object(self.tool.devflow.subprocess, "run", side_effect=AssertionError):
            for text in (self.TEXT, stamped):
                notes, card = self.tool.preview(text, self.VERSION, self.card)
                self.assertIn("- Preview.", notes)
                self.assertNotIn("- Old.", notes)
                self.assertEqual(len(card["components"][0]["components"]), 5)
                body = card["embeds"][0]["description"]
                self.assertIn("Update Sync 0xADb first", body)
                self.assertIn("Спочатку оновіть Sync до 0xADb", body)
                self.assertEqual(body.count("SavedVariables"), 2)
        self.assertEqual((ROOT / "CHANGELOG.md").read_bytes(), before)

    def test_preview_rejects_empty_notes_and_missing_or_oversized_highlights(self):
        with self.assertRaisesRegex(ValueError, "Unreleased"):
            self.tool.preview("", self.VERSION, self.card)
        for card in ("## EN\n- One", "## UA\n- Два", self.card + "\n- " + "x" * 4096):
            with self.assertRaises(ValueError):
                self.tool.preview(self.TEXT, self.VERSION, card)

    def test_preview_rejects_stale_links(self):
        _, card = self.tool.preview(self.TEXT, self.VERSION, self.card)
        card["components"][0]["components"][0]["url"] = "https://example.test/old.zip"
        with patch.object(self.tool.discord, "message", return_value=card), self.assertRaisesRegex(ValueError, "link"):
            self.tool.preview(self.TEXT, self.VERSION, self.card)


class ReleaseCommandTests(unittest.TestCase):
    """`devflow.py release` turns the Unreleased notes into the version's section."""

    TEXT = ('# Changelog\n\n## [Unreleased]\n\n### Fixed\n\n- A fix.\n\n## [3.0.0] - 2026-11-17\n\nold\n\n'
            '[Unreleased]: ../../compare/v3.0.0...HEAD\n[3.0.0]: ../../compare/v2.3.0-beta.1...v3.0.0\n')

    def setUp(self):
        # A commit made with FF_NO_PUSH runs these tests from its hook: the release must not see it.
        variables = patch.dict(os.environ)
        variables.start()
        self.addCleanup(variables.stop)
        os.environ.pop('FF_NO_PUSH', None)

    def test_prepare_checks_the_notes_and_all_files_before_changing_only_local_versions(self):
        flow = tool('devflow')
        with tempfile.TemporaryDirectory() as folder:
            root = pathlib.Path(folder)
            flow.ADDON = root
            (root / 'Data').mkdir()
            notes = root / 'Data/Changes.lua'
            notes.write_text('    version = "3.0.0",\n')
            flow.TOC, flow.UTIL = root / 'a.toc', root / 'Util.lua'
            flow.SYNC, flow.CHANGELOG = root / 'sync.py', root / 'CHANGELOG.md'
            flow.TOC.write_text('## Version: 3.0.0\n')
            flow.UTIL.write_text('F.version = "3.0.0"\n')
            flow.SYNC.write_text('missing\n')
            flow.CHANGELOG.write_text(self.TEXT)
            with patch.object(flow.subprocess, 'run', side_effect=AssertionError('unexpected process')):
                self.assertEqual(flow.prepare('3.1.0'), 2)
                notes.write_text('    version = "3.1.0",\n')
                self.assertEqual(flow.prepare('3.1.0'), 2)
                self.assertEqual(flow.current_version(), '3.0.0')
                self.assertIn('3.0.0', flow.UTIL.read_text())
                flow.SYNC.write_text('VERSION = "3.0.0"\n')
                self.assertEqual(flow.prepare('3.1.0'), 0)
                self.assertEqual(flow.prepare('3.1.0'), 0)
                self.assertEqual(flow.prepare('3.0.0'), 2)
            for path in (flow.TOC, flow.UTIL, flow.SYNC):
                self.assertIn(b'3.1.0', path.read_bytes())
            self.assertEqual(flow.CHANGELOG.read_text(), self.TEXT)

    def test_the_unreleased_notes_become_the_version_and_the_links_follow(self):
        flow = tool('devflow')
        self.assertEqual(flow.unreleased(self.TEXT), '### Fixed\n\n- A fix.')
        text = flow.stamp_changelog(self.TEXT, '3.1.0', '3.0.0', '2026-12-01')
        self.assertEqual(flow.unreleased(text), '')
        self.assertIn('## [Unreleased]\n\n## [3.1.0] - 2026-12-01\n\n### Fixed\n\n- A fix.', text)
        self.assertIn('[Unreleased]: ../../compare/v3.1.0...HEAD\n'
                      '[3.1.0]: ../../compare/v3.0.0...v3.1.0\n[3.0.0]:', text)
        notes = tool('release_notes').render(text, '3.1.0', 'ErorNya/ForeverFlip')
        self.assertEqual(notes, '### Fixed\n\n- A fix.\n')

    def test_the_ci_runs_of_a_commit_say_one_word(self):
        verdict = tool('devflow').ci_verdict
        done = {'status': 'completed', 'conclusion': 'success'}
        self.assertEqual(verdict([]), 'missing')
        self.assertEqual(verdict([done, {'status': 'in_progress', 'conclusion': ''}]), 'running')
        self.assertEqual(verdict([done]), 'success')
        self.assertEqual(verdict([done, {'status': 'completed', 'conclusion': 'failure'}]), 'failure')

    def test_a_failed_ci_log_is_cut_to_what_failed(self):
        # The lines of `gh run view --log-failed` from the Linux run that held back 3.0.0 and 3.1.0.
        log = ('release\tRun tests and package\t2026-11-17T17:19:43.1399276Z FAIL: test_added_installs '
               '(test_sync_profiles.ProfileTests.test_added_installs)\n'
               'release\tRun tests and package\t2026-11-17T17:19:43.1400666Z Traceback (most recent call last):\n'
               'release\tRun tests and package\t2026-11-17T17:19:43.1406365Z   File "/home/runner/tests/'
               'test_sync_profiles.py", line 39, in test_added_installs\n'
               'release\tRun tests and package\t2026-11-17T17:19:43.1408404Z AssertionError: a != b\n'
               'release\tRun tests and package\t2026-11-17T17:19:43.1411972Z FAILED (failures=1, skipped=13)\n'
               'release\tRun tests and package\t2026-11-17T17:19:43.1417289Z #1 completion pending\n')
        lines = tool('devflow').ci_failures(log)
        self.assertEqual(lines[0], 'FAIL: test_added_installs (test_sync_profiles.ProfileTests.test_added_installs)')
        self.assertEqual(len(lines), 4, lines)
        self.assertIn('AssertionError: a != b', lines)

    def test_sync_can_tag_a_prepared_version_and_stops_on_a_failed_diff(self):
        flow = tool('devflow')
        for status, expected in [(0, ['add', 'diff', 'tag', 'push']),
                                 (1, ['add', 'diff', 'commit', 'tag', 'push']),
                                 (128, ['add', 'diff'])]:
            steps = []

            def git(args, **kwargs):
                steps.append(args[1])
                code = status if args[1] == 'diff' else 0
                return flow.subprocess.CompletedProcess(args, code, '', '')

            with self.subTest(status=status), patch.object(flow.subprocess, 'run', git), \
                    contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(flow.release_sync('3.6.0-beta.1'), status in (0, 1))
                self.assertEqual(steps, expected)

    def test_a_red_ci_stops_the_release_before_the_version_is_written(self):
        # 3.0.0 and 3.1.0 were tagged on commits whose Linux CI had failed, so GitHub published nothing.
        flow = tool('devflow')
        with tempfile.TemporaryDirectory() as folder:
            folder = pathlib.Path(folder)
            flow.TOC, flow.UTIL, flow.CHANGELOG = folder / 'a.toc', folder / 'Util.lua', folder / 'CHANGELOG.md'
            flow.TOC.write_text('## Version: 3.0.0\n', encoding='utf-8')
            flow.UTIL.write_text('F.version = "3.0.0"\n', encoding='utf-8')
            flow.SYNC = folder / 'foreverflip_sync.py'
            flow.SYNC.write_text('VERSION = "3.0.0"\n', encoding='utf-8')
            flow.CHANGELOG.write_text(self.TEXT, encoding='utf-8')
            answers = {('rev-parse', '--abbrev-ref', 'HEAD'): flow.BRANCH, ('rev-parse', 'HEAD'): 'abc1234'}
            flow.git = lambda *args, **_: answers.get(args, '')
            flow.sync_git = lambda *args: {('remote', 'get-url', 'origin'): 'https://github.com/x/sync',
                                           ('rev-parse', '--abbrev-ref', 'HEAD'): flow.BRANCH}.get(args, '')
            flow.ahead_of_us = lambda: 0
            flow.doc_problems = lambda *_: []
            flow.push = lambda: 0
            waited = []
            flow.wait_for_ci = lambda sha: waited.append(sha) or 'failure'
            self.assertEqual(flow.release('3.1.0', yes=True), 1)
            self.assertEqual(waited, ['abc1234'])
            self.assertEqual(flow.TOC.read_text(encoding='utf-8'), '## Version: 3.0.0\n')
            self.assertEqual(flow.CHANGELOG.read_text(encoding='utf-8'), self.TEXT)

    def test_a_sync_repository_that_is_not_ready_stops_the_release_before_anything_changes(self):
        # Sync is tagged and pushed with the addon: a release that cannot do that must not begin.
        flow = tool('devflow')
        ready = {('remote', 'get-url', 'origin'): 'https://github.com/x/sync',
                 ('rev-parse', '--abbrev-ref', 'HEAD'): flow.BRANCH}
        cases = {
            'missing': ({}, 'the Sync repository is not found'),
            'changes': ({('status', '--porcelain'): ' M aggregate.py'}, 'has uncommitted changes'),
            'tag': ({('tag', '--list', 'v3.1.0'): 'v3.1.0'}, 'the tag v3.1.0 already exists in the Sync'),
            'origin': ({('remote', 'get-url', 'origin'): ''}, 'has no GitHub remote'),
            'branch': ({('rev-parse', '--abbrev-ref', 'HEAD'): 'try-tray'}, 'is not on main'),
            'behind': ({('rev-list', '--left-right', '--count', 'origin/main...main'): '2\t0'},
                       'GitHub has Sync commits the Sync copy lacks'),
        }
        for name, (answers, message) in cases.items():
            with self.subTest(name), tempfile.TemporaryDirectory() as folder:
                folder = pathlib.Path(folder)
                flow.TOC, flow.UTIL, flow.CHANGELOG = folder / 'a.toc', folder / 'Util.lua', folder / 'CHANGELOG.md'
                flow.TOC.write_text('## Version: 3.0.0\n', encoding='utf-8')
                flow.UTIL.write_text('F.version = "3.0.0"\n', encoding='utf-8')
                flow.CHANGELOG.write_text(self.TEXT, encoding='utf-8')
                flow.SYNC = folder / 'foreverflip_sync.py'
                if name != 'missing':
                    flow.SYNC.write_text('VERSION = "3.0.0"\n', encoding='utf-8')
                flow.git = lambda *args, **_: {('rev-parse', '--abbrev-ref', 'HEAD'): flow.BRANCH}.get(args, '')
                flow.sync_git = lambda *args, a=answers: {**ready, **a}.get(args, '')
                flow.ahead_of_us = lambda: 0
                flow.doc_problems = lambda *_: []
                flow.wait_for_ci = lambda sha: self.fail('the release went on to the CI check')
                out = io.StringIO()
                with contextlib.redirect_stdout(out):
                    self.assertEqual(flow.release('3.1.0', yes=True), 2)
                self.assertIn(message, out.getvalue())
                self.assertEqual(flow.TOC.read_text(encoding='utf-8'), '## Version: 3.0.0\n')
                self.assertEqual(flow.CHANGELOG.read_text(encoding='utf-8'), self.TEXT)

    def test_an_install_keeps_a_copy_of_the_addon_and_the_saved_data_first(self):
        flow = tool('devflow')
        with tempfile.TemporaryDirectory() as folder:
            folder = pathlib.Path(folder)
            game, root = folder / 'game', folder / 'backups'
            target = game / 'Interface' / 'AddOns' / 'ForeverFlip'
            target.mkdir(parents=True)
            (target / 'ForeverFlip.toc').write_text('## Version: 3.0.0\n', encoding='utf-8')
            saved = game / 'WTF' / 'Account' / 'A#1' / 'SavedVariables'
            saved.mkdir(parents=True)
            (saved / 'ForeverFlip.lua').write_text('ForeverFlipData = {}\n', encoding='utf-8')
            (saved / 'Other.lua').write_text('x = 1\n', encoding='utf-8')
            (root / 'by-hand').mkdir(parents=True)
            for i in range(7):
                kept = flow.backup_before_install(game, target, root, stamp=f'2026111{i}-000000')
            self.assertTrue((kept / 'ForeverFlip' / 'ForeverFlip.toc').is_file())
            self.assertTrue((kept / 'SavedVariables' / 'A#1' / 'ForeverFlip.lua').is_file())
            self.assertFalse((kept / 'SavedVariables' / 'A#1' / 'Other.lua').exists(), 'only our files')
            names = sorted(p.name for p in root.iterdir())
            self.assertEqual(len(names), flow.AUTO_KEEP + 1, names)
            self.assertIn('by-hand', names, 'a backup made by hand is never pruned')
            self.assertNotIn(flow.AUTO_BACKUP + '20261110-000000', names, 'the oldest go')
            self.assertIsNone(flow.backup_before_install(folder / 'empty', folder / 'none', root),
                              'a first install has nothing to keep')
            # Retail is backed up apart and pruned apart: the same second keeps both copies.
            retail = flow.backup_before_install(game, target, root, stamp='20261116-000000', flavor='retail')
            self.assertEqual(retail.name, flow.AUTO_BACKUP + '20261116-000000-retail')
            self.assertTrue((root / (flow.AUTO_BACKUP + '20261116-000000') / 'ForeverFlip').is_dir())
            for i in range(7):
                flow.backup_before_install(game, target, root, stamp=f'2026112{i}-000000', flavor='retail')
            names = sorted(p.name for p in root.iterdir())
            self.assertEqual(sum(n.endswith('-retail') for n in names), flow.AUTO_KEEP, names)
            self.assertEqual(sum(n.startswith(flow.AUTO_BACKUP) and not n.endswith('-retail') for n in names),
                             flow.AUTO_KEEP, 'the Forever copies are not pruned by Retail ones')

    def test_the_guides_name_the_version_in_their_fields_not_only_somewhere(self):
        # The old check asked whether the version was anywhere in README and current-work.md: a
        # sentence about a fix passed while the release link still named an older version.
        flow = tool('devflow')
        with tempfile.TemporaryDirectory() as folder:
            root = pathlib.Path(folder)
            (root / 'docs').mkdir()
            for name in ('README.md', 'docs/testing.md', 'docs/current-work.md'):
                (root / name).write_bytes((ROOT / name).read_bytes())
            readme = root / 'README.md'
            readme.write_text(readme.read_text(encoding='utf-8') + '\nFixed in 9.9.0: the sorting.\n',
                              encoding='utf-8')
            fields = sum(len(p) for p in flow.DOC_FIELDS.values())
            self.assertEqual(len(flow.doc_problems('9.9.0', root)), fields, 'a mention is not a field')
            flow.set_doc_versions('9.9.0', root)
            self.assertEqual(flow.doc_problems('9.9.0', root), [])
            self.assertIn('[0x99](https://github.com/ErorNya/ForeverFlip/releases/tag/v9.9.0)',
                          readme.read_text(encoding='utf-8'))
            flow.set_doc_versions('10.0.0-beta.1', root)
            self.assertEqual(flow.doc_problems('9.9.0', root), [], 'a beta writes nothing')
            self.assertEqual(flow.doc_problems('10.0.0-beta.1', root), [], 'the guides name no beta')
            readme.write_text('Current release: 9.9.0\n', encoding='utf-8')
            self.assertEqual(flow.doc_problems('9.9.0', root),
                             ["README.md: 'Current stable release: [': the field is missing"])

    def test_versions_are_ordered_with_betas_before_their_release(self):
        key = tool('devflow').version_key
        order = ['3.0.0', '3.1.0-beta.1', '3.1.0-beta.2', '3.1.0-beta.10', '3.1.0', '3.1.1', '4.0.0']
        self.assertEqual(sorted(order, key=key), order)


class PackageTests(unittest.TestCase):
    def documents(self):
        for name in ('LICENSE', 'NOTICE.md', 'README.md', 'CHANGELOG.md'):
            yield name, ROOT / name
        yield 'LICENSE-lucide.txt', ROOT / 'tools' / 'icons' / 'svg' / 'LICENSE-lucide.txt'
        for name in ('Media/Inter-OFL.txt', 'Media/Cascadia-OFL.txt', 'Libs/LibAHTab/LICENSE',
                     'Libs/CallbackHandler-1.0/LICENSE.txt', 'Libs/LibDataBroker-1.1/NOTICE.txt',
                     'Libs/LibStub/LibStub.lua'):
            yield name, ROOT / 'ForeverFlip' / name

    def test_local_install_keeps_the_same_documents_as_the_archive(self):
        flow = tool('devflow')
        with tempfile.TemporaryDirectory() as folder, contextlib.redirect_stdout(io.StringIO()):
            game = pathlib.Path(folder) / 'game'
            target = game / 'Interface' / 'AddOns' / 'ForeverFlip'
            with patch.object(flow, 'backups_folder', return_value=pathlib.Path(folder) / 'backups'):
                flow.install_into(game, 'test')
            for name, source in self.documents():
                with self.subTest(name=name):
                    self.assertEqual((target / name).read_bytes(), source.read_bytes())

    def test_missing_icon_licence_stops_before_writing_the_archive_or_installation(self):
        build, flow = tool('build'), tool('devflow')
        version, files = build.read_toc()
        missing = dict(self.documents())['LICENSE-lucide.txt']
        is_file = pathlib.Path.is_file
        with tempfile.TemporaryDirectory() as folder, patch.object(
                pathlib.Path, 'is_file', lambda path: path != missing and is_file(path)):
            root = pathlib.Path(folder)
            archive = root / f'ForeverFlip-{version}.zip'
            archive.write_bytes(b'previous build')
            with self.assertRaisesRegex(FileNotFoundError, missing.name):
                build.package(version, files, root)
            self.assertEqual(archive.read_bytes(), b'previous build')
            with self.assertRaisesRegex(FileNotFoundError, missing.name):
                flow.install_into(root / 'game', 'test')
            self.assertFalse((root / 'game').exists())

    def test_archive_contains_current_version_and_every_runtime_file(self):
        build = tool('build')
        version, files = build.read_toc()
        build.check_sources(version, files)
        with tempfile.TemporaryDirectory() as folder:
            archive = build.package(version, files, pathlib.Path(folder))
            with zipfile.ZipFile(archive) as package:
                names = set(package.namelist())
                self.assertEqual({i.create_system for i in package.infolist()}, {3})
                libraries = [n for n in package.namelist() if n.startswith('ForeverFlip/Libs/') and
                             n != 'ForeverFlip/Libs/Libs.xml']
                self.assertEqual(libraries, sorted(libraries, key=lambda n: n.split('/')))
                self.assertIn('ForeverFlip/Bindings.xml', names)
                for name in ['ForeverFlip.toc'] + [f.replace('\\', '/') for f in files]:
                    self.assertEqual(package.read('ForeverFlip/' + name), (ROOT / 'ForeverFlip' / name).read_bytes())
                for name, source in self.documents():
                    with self.subTest(name=name):
                        path = 'ForeverFlip/' + name
                        self.assertEqual(package.namelist().count(path), 1)
                        self.assertEqual(package.read(path), source.read_bytes())
                self.assertFalse(any(name.startswith(('tests/', 'tools/')) for name in names))
                self.assertIn(('## Version: ' + version).encode(), package.read('ForeverFlip/ForeverFlip.toc'))
                self.assertIn('ForeverFlip/Media/Logo.tga', names, 'the AddOns list icon is packaged')

    def test_addons_list_shows_it_under_auctions_with_its_icon(self):
        toc = (ROOT / 'ForeverFlip' / 'ForeverFlip.toc').read_text(encoding='utf-8')
        self.assertIn('## Category-enUS: Auctions', toc)
        self.assertIn('## Category-ruRU: Лоты', toc)
        icon = [line for line in toc.splitlines() if line.startswith('## IconTexture:')]
        self.assertEqual(len(icon), 1)
        path = icon[0].split(':', 1)[1].strip().replace('Interface\\AddOns\\', '').replace('\\', '/')
        logo = ROOT / (path + '.tga')
        self.assertTrue(logo.is_file(), logo)
        header = logo.read_bytes()[:18]
        self.assertEqual((header[2], header[12], header[14], header[16]), (2, 128, 128, 32), 'a 128x128 32-bit TGA')


if __name__ == '__main__':
    unittest.main()
