# Forever Flip 0x36 + Sync 0xAD

This is the verification record for the stable `v3.6.0` release published on 19 December
2026. The release title is **Forever Flip 0x36 + Sync 0xAD**.

## Published files

- [ForeverFlip-3.6.0.zip](https://github.com/ErorNya/ForeverFlip/releases/download/v3.6.0/ForeverFlip-3.6.0.zip)
  has SHA-256 `168d3c005cb89c143cc9a751336db3211e3b26a43bc8f9e91e33c57a7132b634`.
- [ForeverFlipSync.exe](https://github.com/ErorNya/ForeverFlip/releases/download/v3.6.0/ForeverFlipSync.exe)
  has SHA-256 `18069ee39cf1c94455bd510cca21ac53b452fa9ef64c909f2e1d23580378ab07`.
- The public Sync executable is unsigned. Windows cannot verify its publisher. Compare the
  SHA-256 with the value shown on the GitHub release page before running it.
- The packaged runtime reports `edition=public`, `site_history_days=7` and `site_account=false`.
  It requests only `/api/sync/free` for public site prices and rejects 8-day and 30-day packs
  without replacing the previous file.

## Source and automation

- Addon source revision [`4c1a276`](https://github.com/ErorNya/ForeverFlip/tree/4c1a27617a4738402295c50f1a3533787130a6e6).
- Sync source revision [`24362dc`](https://github.com/ErorNya/ForeverFlipSync/tree/24362dc249eb0499eb7d0b6390b5210a78db9db7).
- [Addon CI](https://github.com/ErorNya/ForeverFlip/actions/runs/50532528700) passed on Windows
  and Linux, including the catalog dry run.
- [Sync CI](https://github.com/ErorNya/ForeverFlipSync/actions/runs/50532350049) passed on
  Windows and Linux.
- The [release workflow](https://github.com/ErorNya/ForeverFlip/actions/runs/50532536185)
  built the public EXE, verified its runtime and licenses, published the GitHub release, sent
  the Discord announcement with HTTP 204 and uploaded the addon package to CurseForge, Wago
  and WoWInterface. WoWInterface has no Forever game type, so it accepted the Retail 12.1.5
  package only.

## Validation

- Addon tests passed with 2,476 tests in 211 modules. StyLua and pyflakes passed.
- Sync passed 399 tests with one Windows symbolic-link test skipped because the account cannot
  create symbolic links. The NTFS junction refusal path was tested separately.
- Site tests passed with 321 Python and 82 Node tests. Studio passed 20 tests.
- The ZIP contains 165 files and all 77 TOC paths. Its content matches the release archive.
- A 58.4 MB SavedVariables copy passed the login, shared-import and logout budget checks.
  The pre-install backup was made at
  `D:\Projects\ForeverFlip Back\auto-install-20261219-214447-before-0x36`.
- The addon was installed into WoW Forever after the backup. The installed files matched the
  published ZIP. Game settings and SavedVariables were not changed by the installation.

## Remaining verification

The live WoW Forever checklist in [testing.md](testing.md#in-game-checklist) was not run before
publication. The remaining checks cover the real auction-house UI, scans, protected purchase,
bid, posting, cancellation, merchant and mailbox actions. The release is published, but those
client behaviours still need a separate recorded pass on the real client.

## Documentation audit rerun

After the release documentation was synchronized on 19 December 2026, the current working copies
passed a local rerun. Addon `devflow.py test` passed with 2,477 tests in 211 modules. Sync passed
400 tests with one expected Windows symbolic-link skip. Site discovery passed 323 Python tests and
82 Node tests. Studio passed 20 tests. These counts are a later documentation-audit rerun and do
not replace the release-run counts above.
