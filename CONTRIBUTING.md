# Contributing to Forever Flip

Thank you for helping. Bug reports with an error log, in-game observations of how the WoW Forever
server behaves, and pull requests are all welcome. Everyone taking part follows the
[code of conduct](CODE_OF_CONDUCT.md); security problems are reported privately as the
[security policy](SECURITY.md) explains. Questions are welcome in
[Discussions](https://github.com/ErorNya/ForeverFlip/discussions).

## Licensing contributions

Submit only code you may share under [GPL version 3 only](LICENSE) and the additional
permission in [NOTICE.md](NOTICE.md). Authors retain copyright in their work.
Identify third-party files, their source and their terms in the pull request. Preserve
their notices in both the repository and the installed package.

## Community

**EN**

Questions and beta feedback are welcome in the [Forever Flip Discord](https://discord.gg/4GCQkCXE2S).

**UA**

Запитання та відгуки про бета-версії вітаються в [Discord Forever Flip](https://discord.gg/4GCQkCXE2S).

## Development setup

You need Python 3.12 and, for formatting, [StyLua](https://github.com/JohnnyMorganz/StyLua) 2.6 or newer.

```bash
python -m pip install -r requirements-dev.txt
python tools/devflow.py test          # the whole suite, one process per module
python tools/devflow.py test test_bids  # only a module or a test name
stylua --check ForeverFlip
python -m pyflakes tools tests
```

The Sync helper and the community aggregator live in their own repository,
[Forever Flip Sync](https://github.com/ErorNya/ForeverFlipSync). Clone it beside this one as
`..\sync` (or set `FF_SYNC`, or `git config ff.sync <folder>`): the build checks that its version
matches, and a release tags it together with the addon. Its tests run the addon's Lua from this
checkout.

The suite is one process per module, so it takes about half a minute instead of a minute
(`FF_JOBS` sets how many run at once). `test_simulation` is run last and alone: it measures how long
a frame takes, and on a busy processor that number would be the neighbours', not the addon's. A module
that fails is then run again alone, so its output is whole and not mixed with the others.
`python -m unittest discover -s tests -p "test_*.py"` still runs everything in one process when a
debugger is attached to it.

## Local development flow

Turn on the repository's git hooks once per clone:

```bash
git config core.hooksPath .githooks
git config ff.game "C:/World of Warcraft/_forever_"
```

Then every commit runs the hooks in [.githooks](.githooks) and [`tools/devflow.py`](tools/devflow.py):

| Hook | What it does |
|---|---|
| `pre-commit` | When code changed (`ForeverFlip/`, `tests/`, `tools/`): StyLua check, `pyflakes` and the whole test suite. A failure stops the commit. |
| `post-commit` | Copies the installed addon and its `ForeverFlip*.lua` saved data to `D:\Projects\ForeverFlip Back\auto-install-<time>` (the last five are kept; `FF_BACKUPS` moves them), installs `ForeverFlip/` into the game's `Interface/AddOns` (a `/reload` in game picks it up; a full restart when a file was added or removed), then pushes `main` to GitHub. |

Nothing else is published automatically: a release needs a tag (see [Releasing](#releasing)), which
the hooks never push. `FF_NO_PUSH=1` or `FF_NO_INSTALL=1` skip a step for one commit. A push that
fails (no network) is retried at the next commit, or with `python tools/devflow.py push`.

Assistant and editor settings are local, not tracked repository files. A clean checkout does not
install assistant hooks or publish commits on your behalf.

Read [docs/architecture.md](docs/architecture.md) before larger changes.

## Code style

- Lua 5.1, the dialect of the WoW client. Formatting is enforced by StyLua (`.stylua.toml`: 4 spaces,
  120 columns, double quotes).
- Game API calls belong in `AH.lua`. Calculations belong in `Market.lua` or another module that makes
  no game calls.
- Comments explain *why* something is done or which in-game fact it depends on, not *what* the next
  line does.
- Every visible string goes through `L(...)` and needs a Ukrainian entry in `Locale.lua`.
- Nothing may trade without a click: buying, posting, cancelling, selling and mail actions must
  start in a click handler.
- Keep storage bounded. Anything saved per item or per event needs a cap or an expiry.

## Tests

Every behaviour change needs a test. Tests are Python `unittest` cases that run Lua code in the
simulated client (`tests/mock.lua`). Reuse `runtime()` from `tests/test_addon.py`:

```python
from test_addon import runtime

lua = runtime()
lua.execute("assert(ForeverFlip.Util.money(12345) ~= nil)")
```

If you add a game API call, add a fake for it to `mock.lua`, based on behaviour you have seen in game.

## Pull requests

1. Branch from `main`.
2. Keep the change focused, with tests, and run the test suite and StyLua.
3. Add a line to the `Unreleased` section of [CHANGELOG.md](CHANGELOG.md).
4. Describe what you checked in game, if anything.

## Releasing

### Prepare a local build

**Forever Flip 0x36 + Sync 0xAD** is already tagged `v3.6.0`. Use the next version
approved by the maintainer for both builds. Start with the two repositories side by
side. Write the changes since the last stable release under
`## [Unreleased]` in `CHANGELOG.md`. Put the new version first in
`ForeverFlip/Data/Changes.lua`, translate each line in `ForeverFlip/Locale/Locale.lua` and add
the English and Ukrainian highlights under `## EN` and `## UA` in
`.github/announcements/<version>.md`. The [0x36 announcement](.github/announcements/3.6.0.md)
shows the format.

Use separate Python 3.12 environments because the two `requirements-dev.txt` files pin
different Pillow versions. Start in the addon checkout with its environment active.

```powershell
$version = Read-Host "Approved version without the v prefix"
python tools/devflow.py prepare $version
python tools/preview_release.py --version $version --check
stylua --check ForeverFlip
python -m pyflakes tools tests
python tools/build.py --output dist
```

In the Sync checkout on Windows, activate its environment and check the public build.

```powershell
python -m pip install -r requirements-dev.txt
python -m pyflakes (Get-ChildItem -Name *.py) tests tools
python -m unittest discover -s tests -p "test_*.py"
python tools/build_sync_helper.py --edition public --output dist
```

`prepare` writes the TOC, `Core/Util.lua` and Sync's `VERSION` locally. Keep
`docs/current-work.md` in sync with those numbers. Leave the stable links on the published
tag until release. Preview stamps the changelog in memory. Omit `--check` to inspect the card.
Neither command installs, commits, tags, pushes or sends a message.

### Publish an approved version

1. Complete the [in-game checks](docs/testing.md#in-game-checklist). Check
   [Windows signing](#windows-signing) **before** tagging. Stable tags require
   `SYNC_SIGNING=signpath` or `azure` with that provider configured. The
   [one-time exception for v3.6.0](#unsigned-sync-0xad) has ended.
2. Commit the matching Sync changes first. Push the tested branch and verify CI for both
   repositories. The release command requires a clean Sync checkout.
3. From the addon repository, run the release command with the same approved version.

   ```powershell
   $version = Read-Host "Approved version without the v prefix"
   python tools/devflow.py release $version
   ```

   It says what it will do and asks you to type the version again. Then it commits whatever is
   pending (documentation too) with the `-m "text"` message, writes the version into
   `ForeverFlip/ForeverFlip.toc`, `ForeverFlip/Core/Util.lua`, Sync's `foreverflip_sync.py` and the
   documents that name the current version, turns the `Unreleased` notes into
   a `## [X.Y.Z] - YYYY-MM-DD` section with its compare link, checks that the package builds,
   commits `Release X.Y.Z` (the hooks test, install and push `main`), tags `vX.Y.Z`, commits and
   tags the same version in the Sync repository and pushes it, then pushes the addon tag (the release
   workflow builds the exe from Sync at that tag). It stops before changing anything when the version is older than the current one, the
   tag exists in either repository, the notes are empty, the Sync checkout is missing or has
   uncommitted changes, or GitHub has commits this copy lacks.

For a beta, use `x.y.z-beta.N` for both commands. The workflow publishes a pre-release using the
matching changelog section and links to the checklist at that tag. Only older betas without their own section fall
back to the `x.y.z` notes. Empty or missing notes stop publication. Set the version back to
`x.y.z` for the stable release itself.

The `Release` workflow checks that the tag matches the TOC version, runs the tests, builds
`ForeverFlip-x.y.z.zip` and `ForeverFlipSync.exe` and publishes a GitHub release (GitHub shows the
SHA-256 of each file). The release notes
come from that version's section of the changelog.

To build an archive locally:

```bash
python tools/build.py            # tests, checks and dist/ForeverFlip-x.y.z.zip
python tools/build.py --skip-tests
```

Players see **Forever Flip 0x36 + Sync 0xAD** for version 3.6.0
(`F.Util.brand`, `addon_update.brand` and `sync_brand`). The release title shows both; files, tags
and the TOC keep the numbers.

Versions follow [Semantic Versioning](https://semver.org/): a patch release for fixes, a minor
release for new features, a major release for changes that break saved data or remove features.

### Source for binary releases

The release notes link the Sync source at the exact commit `ForeverFlipSync.exe` was built
from, and GitHub attaches the addon's source to every tag: keep both repositories public and
never rewrite a released tag. Preserve access to the build scripts and dependency sources. Check the tray library version and source link when updating it.
The signing and packaging checks do not establish rights to third-party assets.

### Windows signing

The addon repository publishes `ForeverFlipSync.exe`. Set the repository variable
`SYNC_SIGNING` explicitly. A missing or unknown choice stops the release. A failed
signing request or verification stops publication. The release page shows the SHA-256 of
each file, and Sync checks the downloaded addon against it.

#### SignPath Foundation

The [Foundation](https://signpath.org/apply) offers free signing to approved open source
projects. Check the [terms](https://signpath.org/terms) and obtain approval before enabling
this option. No approval or signature is implied by the presence of the workflow.

1. Protect release tags in both repositories. Configure the
   [GitHub connector](https://docs.signpath.io/trusted-build-systems/github) for the addon
   repository. Restrict signing to this repository, workflow and protected tags. Require
   manual approval and review the matching Sync tag and commit before approving.
2. Set the default artifact configuration to a ZIP with one file at the root,
   `ForeverFlipSync.exe`. Require a trusted SHA-256 Authenticode signature and RFC 3161
   timestamp. The signing job receives the artifact ID from the build in the same run.
3. Create a protected GitHub environment named `sync-signpath` with release tags only and
   a required reviewer. Put the submitter-only token in the environment secret
   `SIGNPATH_API_TOKEN`. Add environment variables `SIGNPATH_ORGANIZATION_ID`,
   `SIGNPATH_PROJECT_SLUG` and `SIGNPATH_SIGNING_POLICY_SLUG` from the approved configuration.
   Keep signing approver credentials out of GitHub.
4. Set `SYNC_SIGNING=signpath` in repository variables when ready. The isolated signing job
   waits up to one hour for approval. A separate Windows job verifies the signed file and
   runs its offline runtime checks before the Linux job compares the digest.

#### Azure Artifact Signing

This separate option requires [a public trust Artifact Signing profile](https://learn.microsoft.com/en-us/azure/artifact-signing/)
with a validated publisher. Select `SYNC_SIGNING=azure` only when this service is authorized.

1. Protect release tags in both repositories. Create the `sync-signing` GitHub environment in the
   addon repository. Restrict its deployment policy to protected release tags and require a reviewer.
2. Configure [Azure federation for GitHub Actions](https://learn.microsoft.com/en-us/azure/developer/github/connect-from-azure-openid-connect).
   Use the environment subject `repo:ErorNya/ForeverFlip:environment:sync-signing` for this repository,
   the issuer `https://token.actions.githubusercontent.com` and audience `api://AzureADTokenExchange`.
   Confirm the subject against GitHub's OIDC settings if the repository uses a custom subject.
   Assign **Artifact Signing Certificate Profile Signer** only on the intended certificate profile.
3. Set these GitHub environment variables. Keep private keys and client secrets out of GitHub.

   | Variable | Value |
   | --- | --- |
   | `AZURE_CLIENT_ID` | Federated application client ID |
   | `AZURE_TENANT_ID` | Directory ID |
   | `AZURE_SUBSCRIPTION_ID` | Subscription containing the signing account |
   | `SYNC_SIGNING_ENDPOINT` | Account region endpoint such as `https://eus.codesigning.azure.net/` |
   | `SYNC_SIGNING_ACCOUNT` | Signing account name |
   | `SYNC_SIGNING_PROFILE` | Public trust certificate profile name |

Only the signing job can request an OIDC token. It receives the built executable and signs it with
SHA-256 and a SHA-256 RFC 3161 timestamp. A separate Windows job checks Authenticode, the timestamp
and the packaged runtime using the same Sync commit as the build. The Linux publisher checks the
verified SHA-256 and makes an identical copy for older clients. Any failed signing or verification
step stops publication. For a local certificate or manual verification, see the
[Sync signing guide](https://github.com/ErorNya/ForeverFlipSync#Windows-signing).

#### Unsigned Sync 0xAD

The maintainer approved an unsigned public Sync for **v3.6.0 only**. The release used
`SYNC_SIGNING=unsigned-v3.6.0`. The repository override was removed after publication.
The policy rejects that value for every other tag. Use a configured signing provider
for the next stable release. See the [release record](docs/release-3.6.0.md) for the
published file hashes and checks.

The workflow compares the executable with the build it tested, repeats the public edition
and runtime checks, then compares the SHA-256 again before upload. The release page warns
that Windows cannot verify the publisher. A failed signing job still stops publication.

#### Unsigned beta

For an explicitly approved unsigned test beta only, the repository variable `SYNC_SIGNING=unsigned-beta`
skips signing on tags matching `vX.Y.Z-beta.N`. The workflow discloses this in the release notes.
Remove the override after the test. Stable tags reject it. A signing failure never selects this mode.
