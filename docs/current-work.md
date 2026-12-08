# Current development status

Updated: 8 December 2026. The latest published stable release is
[ForeverFlip 3.4.0](https://github.com/ErorNya/ForeverFlip/releases/tag/v3.4.0).
The TOC and `Core/Util.lua` both declare `3.4.0`, and so does the Sync helper's `VERSION`
(a release writes all three). Players see 3.4.0 as **0x34**, Sync as **0xAB**. 3.4.0 is on GitHub,
CurseForge, Wago and WoWInterface.

On `main` and not released yet: see [Unreleased](../CHANGELOG.md) (one set of figures on every
page, a login without the freeze, a faster Check all, gear names of other languages left out).

## Current priorities

- Check in game what 3.4.0 was released without checking: the shopping list by name and
  Shift-click, Sniper ignores equipment, the data under "EU Normal"; and, before the next release,
  Ignore item ([in-game checks](testing.md#in-game-checklist)).
- Check the Advisor in game: every page fits in English and Ukrainian; Plan's rows lead to their
  pages; the sniper's catch counts after 10 minutes; Rivals fill after Check prices; Warehouse counts
  a bank tab once; Crafting → Queue; the login report; a group rule on My items. The holidays need
  C_Calendar on WoW Forever: not checked.
- Check in game, before the next release: Full scan, Quick scan, Check all, a paused quick scan on
  Selling, and that login and `/reload` no longer freeze.
- **Language-independent gear keys** (not started beyond the probe). A gear key holds the item's
  translated name, which splits prices by client language. Seen in the saved data: browse item keys
  carry a version number (`itemSuffix`, e.g. 14307), while item links name the ending by a bonus ID
  (12727), so the two must be paired. Next: run `/ff probe` after a full scan, then `/reload`; the
  links land in `ForeverFlipData.probe`. Only then the new key, a migration, a share format and
  Sync/aggregator changes.
- `python tools/check_savedata.py` holds the real saved data to rules and time budgets: run it
  after changes to scans, keys or saved data.
- Official prices: run `python tools/probe_official.py` with a develop.battle.net client, then
  build the converter from what it saves (third parties report hourly Forever auction data).
- Verify Retail 12.x capability-dependent features in a live client before claiming
  comprehensive compatibility.
- Reproduce or resolve the earlier report of `That action is currently restricted`
  while posting outside combat; simulated tests alone do not establish a fix.
- The CAMWOW beta records stay apart from the "EU Normal" history.

## Source of truth

- [CHANGELOG.md](../CHANGELOG.md): shipped behavior and full release history.
- [Architecture](architecture.md): current modules, game API boundaries and runtime flow.
- [How it works](how-it-works.md) and the [sales model](analytics-model.md): formulas and business rules.
- [Testing](testing.md): the in-game checks and the automated tests.

Completed development notes and superseded documents are in Git history.
